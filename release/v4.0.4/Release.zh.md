# OpenClaw v4.0.4 发布说明

版本信息：`versionName 4.0.4`，构建号 `87`，ARM64 APK 实际 `versionCode 2087`（`--split-per-abi` 会为 arm64-v8a 加 2000 偏移）。

本版只有一个目的：**让 qqbot 插件真的能装上**。

## 修复：装插件前清网关锁

真机实测发现，按界面提示去装 QQ 机器人插件，必定失败：

```
cannot verify Gateway ownership from this process at
/root/.openclaw/tmp/openclaw-0/state.cd75c089a476776d.lock.
holder 8200 at unknown host, last renewed 485 s ago.
```

根因是双重的：

1. 初始化收尾的 `_verifyGatewayHealth()` 会启动一次网关做健康检查，留下 `tmp/openclaw-0/*.lock` 与 state 库里的 `state_leases` 租约。
2. PRoot 的 `/proc` 是隔离的，CLI 永远无法证明「这个锁是我持有的」，于是在网关已停的情况下仍持续报 `GatewayLockNamespaceError`。

`QqbotInstallerScreen` 原先只调了 `ensureSafeTempRoot()`（修临时根权限），没有处理锁。用户点「在终端中安装」，看到的就是一句 `exit code 1`，且不知道为什么。

现在安装前会先 `stopGateway()` 再 `clearGatewayLocks()`。该函数本就存在（清 lock 文件 + `state_leases` + `gateway_boot_lifecycle`），原先只在启动网关时调用。

清锁后 `openclaw plugins list` 恢复正常：

```
Plugins (48/79 enabled)
Source roots:
  stock: /usr/local/lib/node_modules/openclaw/dist/extensions
```

## 顺带修正 versionCode 文档

`--split-per-abi` 会让 AGP 为 arm64-v8a 加 2000 偏移，所以 CI 产物实际是 `2083 / 2085 / 2086 / 2087`，而不是 `83 / 85 / 86 / 87`。

此前把 README 里的 `versionCode 2084` 改成 `84` 是错的，现在改回真实值。

同时补充：**本地构建必须带 `--split-per-abi`**，否则产物 versionCode 比 Release 小 2000，安装时会被判定为降级而拒绝覆盖。

```bash
cd flutter_app
flutter build apk --release --split-per-abi --target-platform android-arm64
```

## 完整用户旅程（已实测）

从零到可用，实测耗时与结果：

| 步骤 | 耗时 | 结果 |
|---|---|---|
| 从 GitHub 下载 Release APK | 几秒 | 13.6 MB |
| 安装 | 约 12 秒 | ✅ |
| 首次初始化（联网下载运行时） | **约 19 分钟** | ✅ 下载 105.8 MB + npm 装依赖 |
| 配置模型（DeepSeek） | 1 分钟 | ✅ 填 Key → 保存并激活 → `deepseek/deepseek-v4-pro` |
| 配置 QQ 机器人 | 6–13 分钟 | 需装插件（本版已修好前置条件） |

初始化完成后网关保持**已停止**状态，点「启动网关」会先校验配置，缺项直接拦下并给出直达入口。

## 已知体验问题（未在本版处理）

- **进度条在解压阶段卡在 76% 不动**：下载完成后进入 `Installing OpenClaw dependencies...`，界面进度不再更新，但实际仍在解压（进程 RSS 会涨到 700 MB+）。容易被误判为卡死。
- **「测试连接」无可见反馈**：点击后没有 loading 或结果提示。
- **初始化耗时偏长**（19 分钟）：主要是 PRoot 下 npm 装依赖与解压 105 MB tarball 的固有成本。

## 安装

1. 下载 `OpenClaw-v4.0.4-arm64-v8a-side.apk`（13.6 MB）；
2. 直接安装，无需卸载已有的 `com.junwan666.openclawzh`；
3. 首次启动需联网，约 1.6 GB 空闲空间，Wi-Fi 下约 19 分钟；
4. 在「AI 提供商」填写模型 API Key；
5. 在「接入消息平台 → QQ 机器人」安装插件（本版会先自动清锁）并填写凭据；
6. 点「启动网关」。

## 校验

| 项 | 值 |
|---|---|
| 包名 | `com.junwan666.openclawzh.v4` |
| versionName | `4.0.4` |
| versionCode | `2087` |
| 架构 | ARM64（arm64-v8a） |
| 大小 | 约 13.6 MB（轻量包，运行时联网下载） |
| 最低系统 | Android 10（API 29） |
| 内置 OpenClaw | `2026.11.11` (a257c0f)（初始化时安装） |
