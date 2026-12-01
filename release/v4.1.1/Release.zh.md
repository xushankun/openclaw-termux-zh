# OpenClaw v4.1.1 发布说明

版本信息：`versionName 4.1.1`，构建号 `89`，ARM64 APK 实际 `versionCode 2089`（`--split-per-abi` 会为 arm64-v8a 加 2000 偏移）。

**本版是 v4 正式接替 v3 的版本。** 包名回到 `com.junwan666.openclawzh`，与 v3 共用同一数据槽位，装上即接管原有目录，不再与 v3 并存。

## 一、包名回正式包，v4 接管 v3

v4.0.x 一直以共存包形式发布（`com.junwan666.openclawzh.v4`，标签 "OpenClaw v4"，端口 19089），目的是让用户先并排试用。既然 v4 已经稳定，继续并存只会让用户面对两个图标、两套数据、两个端口。

本版起：

| 项目 | v4.0.x（共存包） | v4.1.x（正式包） |
| --- | --- | --- |
| applicationId | `com.junwan666.openclawzh.v4` | `com.junwan666.openclawzh` |
| 桌面标签 | OpenClaw v4 | OpenClaw |
| 网关端口 | 19089 | 18789 |
| 数据目录 | 独立槽位 | 与 v3 相同，直接接管 |

`gradle.properties` 里的 `appIdSuffix` 开关保留但默认注释，需要做并存调试时仍可手动打开。

CI 同步改成「断言 appIdSuffix 必须为空」，避免误发共存包覆盖正式包。

> **签名提示**：本版仍使用 debug 签名（仓库不含 `key.properties`）。如果设备上还装着官方签名的 v3，因签名不同无法覆盖安装，需要先卸载 v3 再装 v4.1.1。

## 二、内置默认配置，装完即用

首次启动会读取安装包内的 `assets/defaults/openclaw-default.json` 并合并进 `~/.openclaw/openclaw.json`，包含：

- 5 个 provider（DeepSeek 官方、小米 MiMo 官方、Token Plan 两个自定义预设、聚合站）
- 主模型 `custom-openai-2/mimo-v2.6-pro`，备用 `mimo-v2.6-flash` / `mimo-v2.6-pro-ultraspeed`
- 节点命令白名单
- QQ 机器人凭据（放在独立的 `bootstrap.qqbot` 段）

仓库里只提交 `openclaw-default.example.json`（密钥全是 `REPLACE_WITH_*` 占位串）；真实密钥的同名文件在 `.gitignore` 里，仅本地构建时打进包。`DefaultConfigService.hasPlaceholders()` 会据此决定是整段覆盖还是只合并结构性字段，避免占位串污染用户已有配置。

### qqbot 凭据为什么放在 `bootstrap` 段

`channels` 与 `openclaw.json` 同形状，任何「整段合并 channels」的流程都会把凭据直接写进配置，绕过「插件未安装不能写通道」的校验。而首次安装时插件确实还没装，此时写 `channels.qqbot` 会让网关以 `unknown channel id: qqbot` 拒绝整份配置（exit 78），初始化就卡在最终健康检查上。

所以分成两步：

1. 初始化只登记 `plugins.entries.openclaw-qqbot.enabled`，并把凭据暂存在 `bootstrap.qqbot`；
2. 用户在「接入消息平台 → QQ 机器人」页面装好插件后，表单自动预填 App ID / Secret，点保存才真正写入 `channels.qqbot`。

实测预填生效，App ID 一进页面就是 `1903853992`。

## 三、修复：初始化卡 94%

这是本版最重要的修复。

现象：首次安装跑到「正在配置本地服务… 94% / 写入配置并启动本地服务」后必定失败：

```
Setup failed: Bad state: Gateway health check failed after restart:
SocketException: Connection refused (OS Error: Connection refused, errno = 111),
address = 127.0.0.1, port 18789
```

日志里的真因在更深一层：

```
[gateway] startup phase: cli.bootstrap.gateway-lock
cannot verify Gateway ownership from this process at
/root/.openclaw/tmp/openclaw-0/state.cd75c089a476776d.lock.
holder 10973 at unknown host, last renewed 109 s ago.
```

机理：

1. `_verifyGatewayHealth()` 第 1 次 `startGateway()` 后，健康检查超时被打断，进程虽然停了，但 `tmp/openclaw-0/*.lock` 和 state 库里的 `state_leases` 租约残留；
2. 第 2 次启动走进 `cli.bootstrap.gateway-lock`，PRoot 的 `/proc` 是隔离的，新进程无法证明锁归自己所有，于是「网关明明已停」也被判定为被别的 host 占用，直接抛错。

v4.0.4 修过同一类锁问题，但只修了「装 qqbot 插件」那条路径，没覆盖初始化这条。

现在 `_verifyGatewayHealth()` 每轮启动前都先 `stopGateway()` + `clearGatewayLocks()`，成功后再清一次，避免把僵尸锁留给用户第一次手动启动网关。

### 顺带把健康检查超时从 3 分钟提到 5 分钟

真机实测（黑鲨 PRS-A0 / Android 12）首次冷启动的网关各阶段耗时：

```
cli.bootstrap.gateway-lock         ...
gateway.server-start-import     18.5s
process.bootstrap              154.6s   ← 到这一步已用掉 154 秒
state.schema-preflight           ...
```

79 个插件走一遍 ESM 解析还要再花十几秒。原来 3 分钟只剩 26 秒余量，机器稍忙就判超时。而超时代价极高——`forceBundledRuntime: true` 会让每次重试都重新解压 1.1GB rootfs。加到 5 分钟，重试才真的有意义。

修复后真机验收：

```
[gateway] listening on 127.0.0.1:18789
curl /health → {"ok":true,"status":"live"}
gateway READY
```

界面顺利走到「初始化完成 100%」。

## 四、真机验证记录

环境：黑鲨 PRS-A0，Android 12，ARM64。

| 验证项 | 结果 |
| --- | --- |
| 包名 | `com.junwan666.openclawzh`，数据目录 `/data/user/0/com.junwan666.openclawzh` |
| 版本 | 界面显示 `v4.1.1` |
| 初始化 | 100% 完成，不再卡 94% |
| 网关端口 | `http://127.0.0.1:18789/#token=...` |
| 健康检查 | `{"ok":true,"status":"live"}` |
| 当前模型 | `mimo-v2.6-pro`（来自内置配置） |
| provider | DeepSeek、小米 MiMo、2 个自定义预设均显示「已配置」 |
| QQ 机器人插件 | 安装成功，「插件已就绪」 |
| QQ 机器人凭据 | App ID `1903853992` 自动预填 |
| QQ 机器人连接 | `WebSocket connected` → `Dispatch event: t=READY`，bot `PlanB-Bot` |
| 与 v3 并存 | 已卸载 `.v4` 共存包，设备上只剩正式包 |

## 五、升级须知

**从 v4.0.x 共存包迁移**：共存包与正式包数据槽位不同，直接装正式包不会带过来任何东西。请在共存包里用「备份中心」导出，装好 v4.1.1 后在「备份中心」导入。

**从 v3 迁移**：v4.1.1 与 v3 共用 `com.junwan666.openclawzh` 数据槽位，但签名不同。官方 v3 → v4.1.1 需要先卸载再安装，卸载会清掉应用数据，务必先在 v3 里导出备份。

**降级**：`versionCode 2089` 高于此前所有版本，安装后无法直接降级覆盖，需要先卸载。

## 六、已知限制

- 网关冷启动在 PRoot 下需要 2 分钟以上，属正常现象，不是卡死。
- 首次安装必须解压约 1.1GB rootfs，低端机可能耗时数分钟。
- 无 `key.properties` 时使用 debug 签名，与官方 v3 不兼容。
- `openclaw-default.json` 含真实密钥，仅存在于本地构建；从仓库 clone 后自行构建得到的是占位配置，需要手动填 Key。
