# OpenClaw v4.0.2 发布说明

版本信息：`versionName 4.0.2`，构建号 `85`，ARM64 APK 实际 `versionCode 2085`。

## 本版定位

v4.0.2 把运行环境重新打进 APK（回到「开箱即用」），并给网关启动加上配置硬拦截。

## 两种构建形态

| 形态 | 产物大小 | 首次初始化 | 来源 |
|---|---:|---|---|
| 离线包 | 约 400 MB | 无需联网，就地解压 | 本地构建（需放入运行时归档） |
| 轻量包 | 约 34 MB | 联网下载运行时 | CI 自动构建 |

两者功能完全一致，`BundledRuntimeService` 会探测 `assets/runtime/runtime-manifest.json` 是否存在并自动选择路径，不需要手工切换开关。

运行时归档（352 MB）被 `.gitignore` 排除（GitHub 单文件上限 100 MB），因此 CI 只能产出轻量包。需要离线包请在本地构建。

## 内置运行时清单

与真机实测环境逐项一致，非 Docker 交叉构建：

| 组件 | 版本 |
|---|---|
| Ubuntu | 24.04.3 base |
| Node.js | 24.22.3 |
| npm | 11.19.1 |
| OpenClaw | 2026.11.11 (a257c0f) |
| 基础包 | ca-certificates、curl 8.5.0、git 2.43.0、python3 3.12.3、tar、wget、zlib1g、make、g++ |

归档压缩后 352 MB，解压后约 1.2 GB，首次初始化需约 1.6 GB 空闲空间。

### 归档里没有的东西

打包阶段显式排除，且已用 `tar -tf | grep -c` 校验条目数为 0：

- `/root/.openclaw` —— 用户配置、模型 API Key、qqbot clientSecret、agents、workspace、state
- `/root/.ssh` —— SSH 私钥
- `/root/.cache`、`/root/.npm` —— npm 缓存
- `/proc`、`/sys`、`/dev`、`/run`、`/tmp` —— 伪文件系统
- `var/lib/apt/lists`（291 MB）、`var/cache/apt`（115 MB）、`usr/share/doc|man`、`usr/local/include` —— 可重建的缓存与文档

所以拿到 APK 的人无法从归档里提取任何密钥。模型与 QQ 机器人凭据需在首次启动后自行填写。

## 启动网关前置校验

点「启动网关」时先校验配置，不通过直接拦下，弹窗列明每一项问题，并提供「去配置模型」「去配置 QQ 机器人」直达入口。

校验项：

**模型**
- `agents.defaults.model.primary` 非空
- provider 前缀能在 `models.providers` 里找到
- `apiKey` 非空，且不是 `REPLACE_WITH_*` 占位串

**QQ 机器人**
- `channels.qqbot` 存在且 `enabled`
- `appId`、`clientSecret` 非空且非占位串
- 插件目录真实存在（覆盖 `/usr/local/lib/node_modules/`、`/root/.openclaw/plugins/`、`/root/.openclaw/npm/projects/*/node_modules/` 三种落地方式）

不校验的后果很隐蔽：网关能起、`/health` 返回 live，但模型调用全 401、QQ 消息全收不到，用户只看到「运行中」却什么都不工作。

## App 更新检查

- 数据源改指本 fork `xushankun/openclaw-termux-zh`。原先指向上游，版本号不同步且签名冲突，下载了也装不上。
- 顶部版本号本身可点击。此前它是纯展示标签，旁边另有按钮，用户习惯性点版本号却没反应。
- 无新版本时弹窗提示（标题「暂无新版本」+ 当前版本 + 关闭按钮），替代原先会自动消失的 SnackBar。
- 点击时强制重新请求 Release，不再命中「有更新」的旧缓存。

## 修复

### 运行时探测改为自适应

`BundledRuntimeService.hasBundledRuntime` 从 `const bool` 改为探测 manifest 是否真的存在。

原先「改开关」和「放文件」必须严格同步，任何一边漏了都会在启动时抛 `assets/runtime/runtime-manifest.json` 读取失败。改成探测后，两条路径永远自洽。

### 首装不必再等下载

内置运行时直接就地解压，不再经历「下载 Ubuntu rootfs → apt 装基础包 → npm 装 OpenClaw」三段网络流程，首装从 5–10 分钟（取决于网速）降到约 1 分钟。

## 安装

1. 下载 `OpenClaw-v4.0.2-arm64-v8a-side.apk`；
2. 直接安装，无需卸载已有的 `com.junwan666.openclawzh`；
3. 首次启动约 1.6 GB 空闲空间，无需联网；
4. 装完后在「AI 提供商」填写模型 API Key，在「接入消息平台 → QQ 机器人」配置凭据；
5. 点「启动网关」，若配置有缺失会直接拦下并说明原因。

## 校验

| 项 | 值 |
|---|---|
| 包名 | `com.junwan666.openclawzh.v4` |
| versionName | `4.0.2` |
| versionCode | `2085` |
| 架构 | ARM64（arm64-v8a） |
| 大小 | 离线包约 400 MB / 轻量包约 34 MB |
| 最低系统 | Android 10（API 29） |
| 内置 OpenClaw | `2026.11.11` (a257c0f) |
| 内置 Node.js | `24.22.3` |

## 已知限制

- PRoot 下 `openclaw plugins install` 约需 6–13 分钟（npm 慢），属正常。
- 网关锁残留为 PRoot `/proc` 隔离的固有限制，v4 侧启动前会自动清理。
- fork 未配置 `KEYSTORE_BASE64` 等 secrets，产物为 debug 签名。
