import 'dart:convert';

import 'native_bridge.dart';

/// 一条会话快照：数据源、会话标识，以及事件 JSON 原文。
class ConversationTranscript {
  const ConversationTranscript({
    required this.available,
    required this.reason,
    required this.source,
    required this.sessionId,
    required this.total,
    required this.skipped,
    required this.events,
  });

  factory ConversationTranscript.unavailable(String reason) {
    return ConversationTranscript(
      available: false,
      reason: reason,
      source: null,
      sessionId: null,
      total: 0,
      skipped: 0,
      events: const [],
    );
  }

  /// 是否找到了可读的会话记录。
  final bool available;

  /// [available] 为 false 时的原因。
  final String? reason;

  /// guest 内的数据库路径，例如
  /// `/root/.openclaw/agents/main/agent/openclaw-agent.sqlite`。
  final String? source;

  final String? sessionId;

  /// 该会话的事件总数（可能大于 [events] 的长度）。
  final int total;

  /// 解压失败被跳过的事件条数。
  final int skipped;

  /// 事件 JSON 原文，结构与旧 JSONL 的逐行内容一致。
  final List<String> events;

  /// 顶部提示行文案。
  String describeSource() {
    if (!available) {
      return reason ?? '';
    }
    final path = source ?? '';
    final id = sessionId ?? '';
    if (id.isEmpty) return path;
    final shortId = id.length > 8 ? '${id.substring(0, 8)}…' : id;
    final base = '$path · 会话 $shortId';
    return skipped > 0 ? '$base · $skipped 条未能解压' : base;
  }
}

/// 读取 OpenClaw 的对话日志。
///
/// 2026.x 起 OpenClaw 不再往 `/root/.openclaw/agents/<agent>/sessions/` 写
/// `.jsonl`，会话改存进 `<agent>/agent/openclaw-agent.sqlite`：
///
///   session_windows     会话窗口：session_id / created_at / updated_at
///   transcript_events   事件流：event_json（明文）或 event_zstd（压缩）
///   session_transcript_archives  会话被 reset/deleted 后压进来的旧记录
///
/// 所以这里不再扫文件，而是查库。必须走 PRoot 里的 Python：Android 自带的
/// SQLite（API 31 上是 3.32）不认识 OpenClaw 建表用的 `STRICT` 关键字，
/// 直接用 `SQLiteDatabase` 打开会报 `malformed database schema`。
/// PRoot 里的 Ubuntu 自带 SQLite 版本足够新，且这台机器上已有代码在用
/// 同一套 `python3 - <<'PY'` 的方式操作 sqlite。
///
/// zstd 用 ctypes 调 `libzstd.so.1`（Ubuntu 上 apt/dpkg 依赖它，必然存在），
/// 避免要求装 python 的 zstandard 包。解不开的事件计入 [skipped]，不会让
/// 整页失败。
class ConversationTranscriptService {
  static const String _agentsDir = '/root/.openclaw/agents';

  /// UI 一次只展示最近若干条；取太多会让 PRoot 输出和首屏都变慢。
  static const int _defaultMaxEvents = 200;

  static Future<ConversationTranscript> readLatest({
    int maxEvents = _defaultMaxEvents,
  }) async {
    final script = _buildScript(maxEvents);

    String output;
    try {
      output = await NativeBridge.runInProot(script, timeout: 90);
    } catch (e) {
      return ConversationTranscript.unavailable(_cleanError(e));
    }

    final payload = _extractPayload(output);
    if (payload == null) {
      return ConversationTranscript.unavailable(
        output.trim().isEmpty ? '读取会话失败：运行环境没有返回内容' : '读取会话失败：$output',
      );
    }

    if (payload['ok'] != true) {
      return ConversationTranscript.unavailable(
        payload['reason']?.toString() ?? '没有可读取的会话记录',
      );
    }

    final events = (payload['events'] as List?)
            ?.map((event) => event?.toString() ?? '')
            .where((line) => line.trim().isNotEmpty)
            .toList(growable: false) ??
        const <String>[];

    return ConversationTranscript(
      available: true,
      reason: null,
      source: payload['source']?.toString(),
      sessionId: payload['sessionId']?.toString(),
      total: (payload['total'] as num?)?.toInt() ?? events.length,
      skipped: (payload['skipped'] as num?)?.toInt() ?? 0,
      events: events,
    );
  }

  /// PRoot 可能在 JSON 前面打印别的行，从后往前找第一行能解析成 JSON 对象的。
  static Map<String, dynamic>? _extractPayload(String output) {
    final lines = const LineSplitter().convert(output);
    for (var i = lines.length - 1; i >= 0; i--) {
      final line = lines[i].trim();
      if (!line.startsWith('{')) continue;
      try {
        final decoded = jsonDecode(line);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // 不是我们要的那一行，继续往前找。
      }
    }
    return null;
  }

  static String _cleanError(Object error) {
    final text = error.toString();
    // PlatformException 的 toString 带一大串前缀，只留可读部分。
    final match = RegExp(r'(?:message|details):\s*(.+)$').firstMatch(text);
    return '读取会话失败：${match?.group(1) ?? text}';
  }

  static String _buildScript(int maxEvents) {
    return '''
if [ ! -d $_agentsDir ]; then
  echo '{"ok": false, "reason": "$_agentsDir 不存在"}'
  exit 0
fi
python3 - <<'PY'
import glob, json, os, sqlite3, sys

AGENTS = "$_agentsDir"
MAX_EVENTS = $maxEvents

# 判断「这一行是消息」的三个信号，任一成立即可。不同版本的 OpenClaw
# 填的列不一样：新版写 message_role，老版靠 navigation_type，
# 再兜一层直接看 event_json 里有没有 role 字段。
MSG_PREDICATE = (
    "message_role is not null or navigation_type = 'message' "
    "or event_json like ? or event_json like ?"
)
MSG_PARAMS = ('%"role":"user"%', '%"role":"assistant"%')

SQL_WITH_MESSAGES = (
    "select session_id, coalesce(updated_at, created_at, 0) as ts "
    "from session_windows where session_id in ("
    "select distinct session_id from transcript_events where " + MSG_PREDICATE +
    ") order by ts desc"
)

# 事件表里有、但 session_windows 里没有对应行的「孤儿会话」。
# 只按窗口表找会漏掉这类数据。
SQL_ORPHAN_SESSIONS = (
    "select session_id, max(created_at) as ts from transcript_events "
    "where " + MSG_PREDICATE +
    " group by session_id order by ts desc"
)

# 连消息信号都没有、但确实发生过事的会话（比如消息体全被 zstd 压过，
# like 匹配不到 role）。按事件条数兜一层。
SQL_BUSY_SESSIONS = (
    "select session_id, max(created_at) as ts from transcript_events "
    "group by session_id having count(*) > 1 order by ts desc"
)

SQL_ANY_SESSION = (
    "select session_id, coalesce(updated_at, created_at, 0) as ts "
    "from session_windows order by ts desc"
)


def emit(payload):
    print(json.dumps(payload, ensure_ascii=False))
    sys.exit(0)


def open_ro(path):
    return sqlite3.connect("file:%s?mode=ro" % path, uri=True)


def unzstd(blob):
    """解 zstd。用 ctypes 调 libzstd，不依赖 python 的 zstandard 包。"""
    if not blob:
        return None
    try:
        import ctypes

        lib = None
        for name in ("libzstd.so.1", "libzstd.so"):
            try:
                lib = ctypes.CDLL(name)
                break
            except OSError:
                lib = None
        if lib is None:
            return None

        lib.ZSTD_getFrameContentSize.restype = ctypes.c_ulonglong
        lib.ZSTD_getFrameContentSize.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
        size = lib.ZSTD_getFrameContentSize(blob, len(blob))
        # 2**64-1 = UNKNOWN，2**64-2 = ERROR
        if size >= 2**64 - 2 or size <= 0 or size > 16 * 1024 * 1024:
            return None

        out = ctypes.create_string_buffer(size)
        lib.ZSTD_decompress.restype = ctypes.c_size_t
        lib.ZSTD_decompress.argtypes = [
            ctypes.c_void_p,
            ctypes.c_size_t,
            ctypes.c_void_p,
            ctypes.c_size_t,
        ]
        written = lib.ZSTD_decompress(out, size, blob, len(blob))
        lib.ZSTD_isError.restype = ctypes.c_uint
        lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
        if lib.ZSTD_isError(written):
            return None
        return out.raw[:written].decode("utf-8", "replace")
    except Exception:
        return None


def decode_archive(conn):
    """会话被 reset / deleted 时，旧记录会压进 session_transcript_archives。

    encoding 为 identity 时是明文，zstd 时是压缩过的，内容都是 JSONL。
    解出来先校验首行确实是一个事件对象，不然宁可当没有。
    """
    try:
        rows = conn.execute(
            "select session_id, encoding, archive_blob "
            "from session_transcript_archives order by created_at desc limit 10"
        ).fetchall()
    except Exception:
        return None
    if not rows:
        return None

    for candidate in rows:
        decoded = _decode_one_archive(candidate)
        if decoded is not None:
            return decoded
    return None


def _decode_one_archive(row):
    session_id, encoding, blob = row[0], row[1], row[2]
    if encoding == "identity":
        try:
            if isinstance(blob, (bytes, bytearray)):
                text = blob.decode("utf-8", "replace")
            else:
                text = str(blob)
        except Exception:
            return None
    else:
        text = unzstd(blob)
    if not text:
        return None

    lines = [line for line in text.splitlines() if line.strip()]
    if not lines:
        return None
    try:
        head = json.loads(lines[0])
    except Exception:
        return None
    if not isinstance(head, dict) or "type" not in head:
        return None
    return session_id, lines


def read_events(db_path, session_id):
    conn = open_ro(db_path)
    try:
        total = conn.execute(
            "select count(*) from transcript_events where session_id = ?",
            (session_id,),
        ).fetchone()[0]
        events = []
        skipped = 0
        # 按 seq 倒序取最近 N 条再翻回正序，避免老会话一次性全读进内存。
        for event_json, event_zstd in conn.execute(
            "select event_json, event_zstd from transcript_events "
            "where session_id = ? order by seq desc limit ?",
            (session_id, MAX_EVENTS),
        ):
            text = event_json if event_json is not None else unzstd(event_zstd)
            if text is None:
                skipped += 1
            else:
                events.append(text)
        events.reverse()
        return total, skipped, events
    finally:
        conn.close()


candidates = []
# 不同版本/不同 agent 的库文件名不完全一致，扫目录下所有 .sqlite，
# 谁能读出会话就用谁。
for path in glob.glob(os.path.join(AGENTS, "*", "agent", "*.sqlite")):
    try:
        candidates.append((os.path.getmtime(path), path))
    except OSError:
        pass

if not candidates:
    emit({"ok": False, "reason": "未找到 agent 数据库"})

candidates.sort(reverse=True)

# 跨所有 agent 库挑「最近有消息的会话」。只看单个库会踩到一个坑：
# 网关重启可能新建一个只有 reset 事件的空会话，直接按 updated_at 取最新，
# 就会拿到这个空会话，看起来像没有对话记录。
best = None
busy = None
any_session = None
last_reason = None

for _, db_path in candidates:
    conn = None
    try:
        conn = open_ro(db_path)
        for session_id, ts in conn.execute(SQL_WITH_MESSAGES, MSG_PARAMS).fetchall():
            if best is None or (ts or 0) > best[0]:
                best = (ts or 0, db_path, session_id)
        for session_id, ts in conn.execute(SQL_ORPHAN_SESSIONS, MSG_PARAMS).fetchall():
            if best is None or (ts or 0) > best[0]:
                best = (ts or 0, db_path, session_id)
        for session_id, ts in conn.execute(SQL_BUSY_SESSIONS).fetchall():
            if busy is None or (ts or 0) > busy[0]:
                busy = (ts or 0, db_path, session_id)
        for session_id, ts in conn.execute(SQL_ANY_SESSION).fetchall():
            if any_session is None or (ts or 0) > any_session[0]:
                any_session = (ts or 0, db_path, session_id)
    except Exception as exc:  # noqa: BLE001 - 换个库继续试
        last_reason = str(exc)
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass

for tier in (best, busy):
    if tier is None:
        continue
    _, db_path, session_id = tier
    try:
        total, skipped, events = read_events(db_path, session_id)
        emit(
            {
                "ok": True,
                "archived": False,
                "source": db_path,
                "sessionId": session_id,
                "total": total,
                "skipped": skipped,
                "events": events,
            }
        )
    except Exception as exc:  # noqa: BLE001
        last_reason = str(exc)

# 当前会话里没有消息，但被 reset 掉的旧对话可能还在归档表里 —— 对用户来说
# 那才是他想看的「对话日志」。
for _, db_path in candidates:
    conn = None
    try:
        conn = open_ro(db_path)
        archive = decode_archive(conn)
        if archive is not None:
            session_id, lines = archive
            emit(
                {
                    "ok": True,
                    "archived": True,
                    "source": db_path + "（已归档）",
                    "sessionId": session_id,
                    "total": len(lines),
                    "skipped": 0,
                    "events": lines[-MAX_EVENTS:],
                }
            )
    except Exception as exc:  # noqa: BLE001
        last_reason = str(exc)
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass

if any_session is not None:
    _, db_path, session_id = any_session
    try:
        total, skipped, events = read_events(db_path, session_id)
        emit(
            {
                "ok": True,
                "archived": False,
                "source": db_path,
                "sessionId": session_id,
                "total": total,
                "skipped": skipped,
                "events": events,
            }
        )
    except Exception as exc:  # noqa: BLE001
        last_reason = str(exc)

emit({"ok": False, "reason": last_reason or "没有可读取的会话记录"})
PY''';
  }
}
