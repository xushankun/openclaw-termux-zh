# OpenClaw v4.0.1 发布说明

版本信息：`versionName 4.0.1`，构建号 `84`，ARM64 APK 实际 `versionCode 84`。

## 本版定位

v4.0.1 是 v4.0.0 之后的稳定性修复版，重点是让首次安装能真正把网关和消息通道跑起来。

## 只发布共存包

从本版起只产出一个 APK：`OpenClaw-v4.0.1-arm64-v8a-side.apk`，包名 `com.junwan666.openclawzh.v4`。

它可与已安装的 `com.junwan666.openclawzh`（v3.0.1 等）同机共存，不覆盖、不影响旧版的数据和网关。

不再发布同包名的"正式包"，原因有两点：

1. 它会直接覆盖用户的 v3.0.1，属于破坏性升级；
2. 本仓库 fork 构建未配置 release 签名 secrets，会退回 debug 签名，与官方 release 签名冲突，产物根本无法覆盖安装（除非先卸载原版），构建出来没有意义。

## 修复

### 临时根安全检查导致通道全挂

这是本版最重要的一条。

OpenClaw 2026.11 起会遍历临时根的所有祖先目录，只要有一个 group/world 可写且没有 sticky 位，就拒绝启动 sidecar。PRoot 的虚拟根 `/` 恰好是 `drwxrwxrwx`，于是：

- 网关能监听端口，`/health` 返回 `live`，界面显示"运行中"；
- 但 `sidecars failed to start: No safe OpenClaw temp root is available`；
- 所有 channel 起不来（`sidecars.channels` 25ms 一闪而过），QQ 机器人永远不连。

根因不在 OpenClaw，而在本应用：`HostFilesystem.ensureDirectoryReady` 对 rootfs 目录调了 `setWritable(true, false)`，也就是 0777。而 rootfs 目录就是 guest 的 `/`，每次启动都会把 `/` 重新设回全局可写，把启动前的权限修正覆盖掉。

修法：给 `ensureDirectoryReady` 增加 `worldWritable` 参数，rootfs 目录传 `false`（0755），其余 App 私有目录保持原行为。

### qqbot 插件装好了却被判定"未安装"

插件在 OpenClaw 2026.11 里装到 `/root/.openclaw/npm/projects/<hash>/node_modules/@tencent-connect/openclaw-qqbot`，每个插件一个独立 npm project，目录名带内容哈希。

原来的探测只查两个固定路径，永远匹配不上，后果是一串连锁反应：

- 界面一直显示"插件尚未安装"；
- `channels.qqbot` 被当成孤儿配置清理掉；
- 用户点保存也被拒绝。

修法：探测增加 `npm/projects/*/node_modules/...` 通配匹配。

### 界面用 CLI 判插件，PRoot 下必然失败

`MessagePlatformConfigService.isQqbotPluginInstalled()` 原本以 `openclaw plugins list` 为主判据。但 PRoot 的 `/proc` 是隔离的，网关运行时该命令必然抛 `GatewayLockNamespaceError`，于是无论插件装没装，界面都显示未安装。

修法：改为文件系统探测优先，CLI 只在文件系统判定失败时兜底。

### 插件安装器没修临时根权限

qqbot 和微信两个安装器直接执行 `openclaw plugins install`，PRoot 的 `/` 是 0777 时会以 `No safe OpenClaw temp root is available` 退出（code 1），用户只看到"安装失败"。

修法：两个安装器启动前统一调用 `ensureSafeTempRoot()`。

### 版本钉死会被绕过

未显式选择版本时，安装流程会请求 npm registry 的 `/openclaw/latest`。该路径在镜像源上可能直接 404，导致安装中断。

修法：无显式版本时回退到钉死版本 `2026.11.11`，不再跟随 npm latest 装进 2026.11.12（后者在 PRoot 下会把 state 迁移做坏）。

### 网关"僵尸运行中"

进程存活不等于端口可用。PRoot 下网关自我重启期间老进程还在、监听端口已消失，旧逻辑只要曾经启动过就永久保留 `running`，界面长期显示运行中但实际不可用。

修法：改为"探测健康才保留 running"，并新增连续 3 次健康失败自动降级。

### 轻量包启动异常

`hasBundledRuntime=false` 时没有 `assets/runtime/`，读取 manifest 必抛 `The asset does not exist or has empty data.`。

修法：入口处强制降级为 `forceBundledRuntime = false`，并让 `_canRestoreBundledVersion` 先短路。

## 改进

### qqbot 表单自动预填

进入 QQ 机器人配置页时，若没有现成配置，会用内置默认凭据预填 App ID 与 Secret，省去翻 QQ 开放平台。仓库只提交占位模板，真实凭据仅本地构建存在。

### 内置默认配置补全

默认配置补充 `auth.profiles`（`custom-openai-2` 走 `api_key` 模式）与 `meta.migrations` 标记，避免装完后模型不可用或重复迁移。

### 无密钥构建不再写入占位串

当构建环境只能拿到 `openclaw-default.example.json`（真实密钥文件被 `.gitignore` 排除，典型场景是 CI）时，安装阶段不再把模板整段合并进用户配置。

原来会把 `apiKey` 写成 `REPLACE_WITH_YOUR_KEY`：用户装完首页一切正常，一对话就 401，而且因为"key 非空"还被当成已配置，反而更难排查。

现在只写入 `commands` / `skills` 这类与密钥无关的结构段，`models` / `agents` 一律跳过（`agents.model.primary` 指向 `models.providers`，单独写入会留下悬空引用）。模型由用户在"AI 提供商"页面自行配置。

## 已知限制

### 网关锁残留

PRoot 的 `/proc` 隔离导致 CLI 无法自证锁所有权。`holder` 进程死亡后，新网关会一直报 `GatewayLockNamespaceError: holder <pid> at unknown host`。

v4 侧启动前会调 `clearGatewayLocks()` 清理；v3.0.1 没有该逻辑，需手动清三处：`tmp/openclaw-0/*.lock`、`state_leases(scope='gateway-owner')`、`gateway_boot_lifecycle` 未闭合记录。

### 安装耗时

PRoot 下 `openclaw plugins install` 约需 6–13 分钟（npm 慢），插件加载 `loadMs` 可达 47 秒，网关整体启动约 133–223 秒。属正常现象，耐心等待即可。

### 签名

fork 未配置 `KEYSTORE_BASE64` 等 secrets，产物为 debug 签名。若需 release 签名，需在仓库 Secrets 中配置。

## 安装

1. 下载 `OpenClaw-v4.0.1-arm64-v8a-side.apk`；
2. 直接安装，无需卸载已有的 `com.junwan666.openclawzh`；
3. 首次启动需联网，约 1.5 GB 空闲空间；
4. 装完后在"AI 提供商"页填写模型 API Key（本构建不含内置密钥）。

## 校验

| 项 | 值 |
|---|---|
| 包名 | `com.junwan666.openclawzh.v4` |
| versionName | `4.0.1` |
| versionCode | `84` |
| 架构 | ARM64（arm64-v8a） |
| 大小 | 约 33.6 MB |
| 最低系统 | Android 10（API 29） |
| 内置 OpenClaw | `2026.11.11` (a257c0f) |
| 内置 Node.js | `24.22.3` |
