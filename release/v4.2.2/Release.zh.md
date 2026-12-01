# OpenClaw v4.2.2 发布说明

版本信息：`versionName 4.2.2`，构建号 `93`，ARM64 APK 实际 `versionCode 2093`。

**本版修复「对话日志」永远为空的问题。**

## 一、问题原因

OpenClaw 2026.x 起不再往 `/root/.openclaw/agents/<agent>/sessions/` 写
`.jsonl` 文件，会话改为存进 `<agent>/agent/openclaw-agent.sqlite`：

| 表 | 内容 |
| --- | --- |
| `session_windows` | 会话窗口：`session_id` / `created_at` / `updated_at` |
| `transcript_events` | 事件流：`event_json`（明文）或 `event_zstd`（压缩） |
| `session_transcript_archives` | 会话被 reset/deleted 后压进来的历史记录 |

而 App 侧的日志页一直在扫那个 `.jsonl` 目录。该目录已经**永远不会产生文件**，
所以「对话日志」必然显示为空 —— 日志页那句提示里的 `/root/.openclaw/session`
（少了个 s）也是同一个误判留下的。

仓库内 `docs/jsonl_format_guide.md` 写于 2026-04，基于更早的会话格式，同样已过期。

## 二、改法

数据源改为直接查库，事件 JSON 的字段结构（`type` / `message.role` /
`content[]` / `provider` / `model` / `usage.totalTokens` / `timestamp`）与旧
JSONL 逐行内容完全一致，因此 UI 侧的解析与渲染逻辑原样复用。

**为什么走 PRoot 里的 Python**：Android 自带的 SQLite（API 31 上是 3.32）
不认识 OpenClaw 建表用的 `STRICT` 关键字，用 `SQLiteDatabase` 打开会直接报
`malformed database schema ... near "STRICT"`。PRoot 里的 Ubuntu 自带 SQLite
版本足够新，且本项目已有代码在用同一套 `python3 - <<'PY'` 方式操作 sqlite。

zstd 用 ctypes 调 `libzstd.so.1`（Ubuntu 上 apt/dpkg 依赖它，必然存在），
不要求额外安装 python 的 zstandard 包；个别事件解不开会计入「未能解压」
而不是让整页失败。

**会话选择策略**（按优先级）：

1. 跨所有 agent 库，取「最近有消息的会话」，避免网关重启产生的、只有一条
   `reset` 的空会话把真正的对话挤掉
2. 消息判定同时看 `message_role`、`navigation_type` 和 `event_json` 内容，
   兼容不同版本填列不一致
3. 事件表里有、会话窗口表里没有的「孤儿会话」也会被找到
4. 当前会话没有消息时，回退读 `session_transcript_archives` 里最近的归档
5. 都没有，才退到最新会话（至少能看到 reset 之类的真实事件）

## 三、顺手修掉的一处乱码

日志页「自动刷新失败」的中文文案此前是 GBK 误解码的残留，会显示成
`鑷姩鍒锋柊澶辫触...`。已改回正常中文。

## 四、升级方式

可直接覆盖安装，配置与会话保持不变 —— 签名与 v4.2.0 / v4.2.1 一致。

`versionCode 2093`，高于 v4.2.1 的 `2092`，能正常覆盖。

## 五、如果你看到「还没有对话记录」

那说明当前 OpenClaw 库里确实没有消息事件。在 QQ 等渠道给机器人发一条消息，
回到日志页点右上角刷新即可看到。本版只是把数据源指对了，不会凭空恢复已经
不存在的历史数据。
