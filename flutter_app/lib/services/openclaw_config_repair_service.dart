import 'dart:convert';

import '../constants.dart';
import 'native_bridge.dart';

/// 集中修复 PRoot 环境下 OpenClaw 2026.11.x 的配置与锁问题。
///
/// 这个类只做「把已知会炸的东西改对」，不含任何 UI 逻辑，因此网关启动、
/// 安装收尾、CLI 调用前都可以安全复用。
class OpenClawConfigRepairService {
  const OpenClawConfigRepairService._();

  static const String configPath = 'root/.openclaw/openclaw.json';

  static const String _stateDb = '/root/.openclaw/state/openclaw.sqlite';
  static const String _tmpLockDir = '/root/.openclaw/tmp';

  // ---------------------------------------------------------------------------
  // 配置层修复
  // ---------------------------------------------------------------------------

  /// 把 App 反写的旧键迁移到 2026.11 认识的 `gateway.nodes.commands`。
  ///
  /// 返回是否发生了改动，便于调用方决定要不要落盘。
  static bool normalizeNodeCommandKeys(Map<String, dynamic> config) {
    final gateway = config['gateway'];
    if (gateway is! Map) return false;
    final nodesRaw = gateway['nodes'];
    if (nodesRaw is! Map) return false;
    final nodes = Map<String, dynamic>.from(nodesRaw);

    final allow = <String>{};
    final deny = <String>{};

    final existing = nodes['commands'];
    if (existing is Map) {
      _collectStrings(existing['allow'], allow);
      _collectStrings(existing['deny'], deny);
    }

    var changed = false;
    // 旧键在 App 每次 start()/重连时都会被写回来，这里做双向合并后删除。
    for (final legacy in [
      ('allowCommands', allow),
      ('denyCommands', deny),
    ]) {
      final value = nodes.remove(legacy.$1);
      if (value == null) continue;
      changed = true;
      _collectStrings(value, legacy.$2);
    }

    final commands = <String, dynamic>{
      'allow': allow.toList()..sort(),
      'deny': deny.toList()..sort(),
    };
    if (jsonEncode(nodes['commands']) != jsonEncode(commands)) {
      changed = true;
    }
    nodes['commands'] = commands;
    gateway['nodes'] = nodes;
    config['gateway'] = gateway;
    return changed;
  }

  /// 版本守卫：2026.11 系列在发现 `meta.lastTouchedVersion` 高于当前运行
  /// 版本时，会拒绝执行降级类破坏性操作。统一钉到目标版本。
  static bool pinLastTouchedVersion(
    Map<String, dynamic> config, {
    String version = AppConstants.pinnedOpenClawVersion,
  }) {
    final metaRaw = config['meta'];
    final meta = metaRaw is Map
        ? Map<String, dynamic>.from(metaRaw)
        : <String, dynamic>{};
    if (meta['lastTouchedVersion'] == version) return false;
    meta['lastTouchedVersion'] = version;
    config['meta'] = meta;
    return true;
  }

  /// 判断 qqbot 插件是否已经真正装进 rootfs。
  ///
  /// 安装阶段（首次装 OpenClaw 时）插件还不存在，此时不能写
  /// `channels.qqbot`，否则网关会因 `unknown channel id` 拒绝启动。
  ///
  /// 探测路径必须覆盖 OpenClaw 2026.11 的三种落地方式，早期只查了前两种，
  /// 导致插件明明装好（`openclaw plugins install` 返回 EXIT=0、
  /// 日志打印 `Installed plugin: openclaw-qqbot`）却被判定为「未安装」，
  /// `channels.qqbot` 永远不写、界面一直提示去装插件：
  ///
  /// 1. `/usr/local/lib/node_modules/...`  —— 全局 npm 安装
  /// 2. `/root/.openclaw/plugins/...`       —— 旧版按目录摊平
  /// 3. `/root/.openclaw/npm/projects/*/node_modules/...`
  ///    —— 2026.11 起的实际位置：每个插件一个独立 npm project，
  ///       目录名带内容哈希，所以只能用通配符匹配。
  static Future<bool> isQqbotPluginInstalled() async {
    const packageDir = '@tencent-connect/openclaw-qqbot';
    const probe = 'test -d /usr/local/lib/node_modules/$packageDir'
        ' || test -d /root/.openclaw/plugins/openclaw-qqbot'
        ' || ls -d /root/.openclaw/npm/projects/*/node_modules/$packageDir'
        ' >/dev/null 2>&1';
    try {
      final out = await NativeBridge.runInProot(
        '$probe && echo __installed__ || echo __missing__',
        timeout: 30,
      );
      return out.contains('__installed__');
    } catch (_) {
      return false;
    }
  }

  /// 写入 qqbot 通道。
  ///
  /// 不复用 `openclaw channels add`：PRoot 下该命令会卡在 service state
  /// 校验上（`service state and config paths could not be verified`），
  /// 而 schema 本身要求 `allowFrom` 非空，唯一免审批值是固定哨兵串。
  ///
  /// [pluginInstalled] 为 false 时**只写 `plugins.entries`，不写
  /// `channels.qqbot`**。原因是 OpenClaw 的配置校验会拒绝未注册的通道：
  /// 插件还没装就先写 `channels.qqbot`，网关启动直接报
  /// `channels.qqbot: unknown channel id: qqbot` 并以 code 78 退出，
  /// 首次安装的网关健康检查会因此反复超时而卡在 90%。
  /// 通道配置等插件装完再补写。
  static bool ensureQqbotChannel(
    Map<String, dynamic> config, {
    required String appId,
    required String appSecret,
    bool pluginInstalled = true,
  }) {
    final normalizedAppId = appId.trim();
    final normalizedSecret = appSecret.trim();
    if (normalizedAppId.isEmpty || normalizedSecret.isEmpty) return false;

    var changed = false;

    if (pluginInstalled) {
      final channelsRaw = config['channels'];
      final channels = channelsRaw is Map
          ? Map<String, dynamic>.from(channelsRaw)
          : <String, dynamic>{};
      final previous = channels['qqbot'];
      final next = <String, dynamic>{
        ...(previous is Map ? Map<String, dynamic>.from(previous) : const {}),
        'enabled': true,
        'appId': normalizedAppId,
        'clientSecret': normalizedSecret,
        'dmPolicy': 'open',
        'allowFrom': const [AppConstants.qqbotApprovalDisabledSentinel],
      };
      // channels add 会写 appSecret，老版本配置里可能残留同名键，去掉避免歧义。
      next.remove('appSecret');
      if (jsonEncode(previous) != jsonEncode(next)) {
        channels['qqbot'] = next;
        config['channels'] = channels;
        changed = true;
      }
    }

    // 插件必须在 plugins.entries 里显式 enabled，否则装完不会加载。
    final pluginsRaw = config['plugins'];
    final plugins = pluginsRaw is Map
        ? Map<String, dynamic>.from(pluginsRaw)
        : <String, dynamic>{};
    final entriesRaw = plugins['entries'];
    final entries = entriesRaw is Map
        ? Map<String, dynamic>.from(entriesRaw)
        : <String, dynamic>{};
    final entry = entries[AppConstants.qqbotPluginEntryId];
    if (entry is! Map || entry['enabled'] != true) {
      entries[AppConstants.qqbotPluginEntryId] = {
        ...(entry is Map ? Map<String, dynamic>.from(entry) : const {}),
        'enabled': true,
      };
      plugins['entries'] = entries;
      config['plugins'] = plugins;
      changed = true;
    }

    return changed;
  }

  /// 把内置默认配置合入现有配置，只填空缺、不覆盖用户已填的值。
  static bool mergeDefaults(
    Map<String, dynamic> config,
    Map<String, dynamic> defaults,
  ) {
    var changed = false;

    void mergeSection(String key) {
      final incoming = defaults[key];
      if (incoming is! Map) return;
      final current = config[key];
      if (current is Map) {
        final merged = _deepMerge(
          Map<String, dynamic>.from(incoming),
          Map<String, dynamic>.from(current),
        );
        if (jsonEncode(merged) != jsonEncode(current)) {
          config[key] = merged;
          changed = true;
        }
      } else {
        config[key] = Map<String, dynamic>.from(incoming);
        changed = true;
      }
    }

    for (final key in const ['models', 'agents', 'commands', 'skills']) {
      mergeSection(key);
    }
    return changed;
  }

  /// 插件不在了却还留着 `channels.qqbot`（或 `plugins.entries` 条目）时，
  /// 把通道段剔除。
  ///
  /// 典型场景：旧版 App 先写了通道、插件后来被卸载或被 `--force` 重装到
  /// 一半；也可能是 `channels.qqbot` 由早期版本写过而插件从未装上。
  /// 这种配置会让网关在启动校验阶段直接以 exit 78 退出，且错误只出现在
  /// 日志里，用户在界面上只能看到「网关反复重启」。启动前主动清掉。
  static bool pruneOrphanQqbotChannel(Map<String, dynamic> config) {
    final channelsRaw = config['channels'];
    if (channelsRaw is! Map) return false;
    if (!channelsRaw.containsKey('qqbot')) return false;

    final channels = Map<String, dynamic>.from(channelsRaw);
    channels.remove('qqbot');
    if (channels.isEmpty) {
      config.remove('channels');
    } else {
      config['channels'] = channels;
    }
    return true;
  }

  /// 完整修复流水线。返回 true 表示配置文件被改写。
  static Future<bool> repair({
    bool applyDefaults = true,
    String? qqbotAppId,
    String? qqbotAppSecret,
    String version = AppConstants.pinnedOpenClawVersion,
  }) async {
    Map<String, dynamic> config;
    try {
      final raw = await NativeBridge.readRootfsFile(configPath);
      if (raw == null || raw.trim().isEmpty) return false;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      config = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return false;
    }

    var changed = false;
    changed = normalizeNodeCommandKeys(config) || changed;
    changed = pinLastTouchedVersion(config, version: version) || changed;

    // 插件是否在位决定 channels.qqbot 该写还是该删，所以只探测一次。
    final pluginInstalled = await isQqbotPluginInstalled();

    if (qqbotAppId != null && qqbotAppSecret != null) {
      // 与 _applyBuiltInDefaults 同理：插件没装时不要写 channel，
      // 否则网关会因 unknown channel id 拒绝启动。
      changed = ensureQqbotChannel(
            config,
            appId: qqbotAppId,
            appSecret: qqbotAppSecret,
            pluginInstalled: pluginInstalled,
          ) ||
          changed;
    } else if (!pluginInstalled) {
      // 没有凭据可写，但配置里可能残留着旧版本写的通道。
      changed = pruneOrphanQqbotChannel(config) || changed;
    }

    if (changed) {
      await NativeBridge.writeRootfsFile(
        configPath,
        const JsonEncoder.withIndent('  ').convert(config),
      );
    }
    return changed;
  }

  // ---------------------------------------------------------------------------
  // PRoot 网关锁清理
  // ---------------------------------------------------------------------------

  /// 修正 rootfs 根目录与临时目录权限，避免网关拒绝启动。
  ///
  /// OpenClaw 2026.11 起会校验临时根目录及其所有祖先：只要某个祖先目录是
  /// group/world 可写且没有 sticky 位，就判定「不安全」，直接拒绝启动并抛出
  ///
  ///   Gateway failed to start: No safe OpenClaw temp root is available.
  ///   Default root: Error: Temp workspace ancestor "/" is group/world
  ///   writable without sticky protection
  ///
  /// PRoot 下虚拟根 `/` 恰好是 0777 且没有 sticky，于是网关启动 10 秒左右
  /// 就自行退出，表现为「运行时好时坏、端口时有时无」。修法按官方建议：
  /// 给根目录去掉 group/other 写权限，给 /tmp 补 sticky（1777）。
  static Future<void> ensureSafeTempRoot() async {
    final script = StringBuffer()
      // `/` 是临时根的最后一级祖先，必须去掉 g+w o+w，否则任何临时目录
      // 祖先校验都会失败。
      ..writeln('chmod go-w / 2>/dev/null')
      // /tmp 需要可写，用 sticky 位保证安全（等价 chmod +t）。
      ..writeln('mkdir -p /tmp 2>/dev/null')
      ..writeln('chmod 1777 /tmp 2>/dev/null')
      // 网关自建的私有临时目录，权限收紧到 700。
      ..writeln('chmod 700 /tmp/openclaw* 2>/dev/null')
      ..writeln('echo temp_root_ready');

    try {
      await NativeBridge.runInProot(script.toString(), timeout: 60);
    } catch (_) {
      // 权限修正失败不阻断启动；网关若仍拒绝会在日志里说明原因。
    }
  }

  /// 清理 PRoot 下无法自愈的三处网关锁残留。
  ///
  /// PRoot 的 `/proc` 是隔离的，CLI 永远无法证明「这个锁是我持有的」，
  /// 于是 `GatewayLockNamespaceError: holder <pid> at unknown host` 会一直
  /// 阻塞 validate / install / channels add。必须在网关停止后手动清。
  static Future<void> clearGatewayLocks() async {
    final script = StringBuffer()
      // [1] tmp 目录下的 lock 文件
      ..writeln('rm -f $_tmpLockDir/openclaw-0/*.lock 2>/dev/null')
      ..writeln('rm -rf $_tmpLockDir/openclaw-0 2>/dev/null')
      // [2] sqlite 里的租约表
      //
      // state_leases 没有 kind 列，只能按 scope 过滤；
      // gateway_boot_lifecycle 没有 stopped_at_ms，闭合列是 completed_at_ms。
      ..writeln('if [ -f $_stateDb ]; then')
      ..writeln('  python3 - <<\'PY\' 2>/dev/null')
      ..writeln('import sqlite3')
      ..writeln('c = sqlite3.connect("$_stateDb")')
      ..writeln('try:')
      ..writeln(
        "    c.execute(\"delete from state_leases where scope='gateway-owner'\")",
      )
      ..writeln('except Exception:')
      ..writeln('    pass')
      ..writeln('try:')
      ..writeln('    c.execute("delete from agent_database_leases")')
      ..writeln('except Exception:')
      ..writeln('    pass')
      ..writeln('try:')
      ..writeln(
        '    c.execute("update gateway_boot_lifecycle set '
        "completed_at_ms = strftime('%s','now')*1000, "
        "outcome = 'cleared', reason = 'proot-lock-repair' "
        'where completed_at_ms is null")',
      )
      ..writeln('except Exception:')
      ..writeln('    pass')
      ..writeln('c.commit()')
      ..writeln('c.close()')
      ..writeln('PY')
      ..writeln('fi')
      ..writeln('echo lock_cleared');

    try {
      await NativeBridge.runInProot(script.toString(), timeout: 60);
    } catch (_) {
      // 锁清理失败不应阻断启动流程，后续 CLI 会再报同样错误，用户可见。
    }
  }

  // ---------------------------------------------------------------------------
  // 工具
  // ---------------------------------------------------------------------------

  static void _collectStrings(dynamic value, Set<String> target) {
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) target.add(trimmed);
      return;
    }
    if (value is List) {
      for (final item in value) {
        _collectStrings(item, target);
      }
    }
  }

  /// `defaults` 打底、`current` 优先，递归合并 Map，其余类型一律取 current。
  static Map<String, dynamic> _deepMerge(
    Map<String, dynamic> defaults,
    Map<String, dynamic> current,
  ) {
    final result = <String, dynamic>{};
    final keys = {...defaults.keys, ...current.keys};
    for (final key in keys) {
      final base = defaults[key];
      final value = current[key];
      if (!current.containsKey(key)) {
        result[key] = base;
      } else if (!defaults.containsKey(key)) {
        result[key] = value;
      } else if (base is Map && value is Map) {
        result[key] = _deepMerge(
          Map<String, dynamic>.from(base),
          Map<String, dynamic>.from(value),
        );
      } else {
        result[key] = value;
      }
    }
    return result;
  }
}
