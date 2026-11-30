# OpenClaw v4.0.0 发布说明

版本信息：`versionName 4.0.0`，基础构建号 `83`，ARM64 APK 实际 `versionCode 2083`。

## 重点变化

### 轻量包

- APK 不再内置 Ubuntu RootFS、Node.js 与 OpenClaw，三者改为首次初始化时下载。
- 安装包体积从 v3.0.1 的 331.91 MiB 降到 **13.4 MB**（实测）。
- 首次初始化需要联网，约 1.5 GB 空闲空间，Wi-Fi 下 5–10 分钟。

### 包体优化

- 开启 R8 代码压缩与混淆（`minifyEnabled` + `shrinkResources`），字节码从 11 MB 降到约 3.3 MB。
- 新增 `android/app/proguard-rules.pro`，为 `zstd-jni`（JNI）、Apache Commons Compress（ServiceLoader）与 `usb_serial`（反射）保留必要符号。
- 关闭 Jetifier（依赖已全量 AndroidX），开启 Gradle 构建缓存。

### 网关

- 新增「设置 → 网关 → 网关端口」：可修改本地网关监听端口（默认 `18789`，范围 1024–65535），重启网关后生效。
- 启动参数改为 `openclaw gateway --verbose --port <port>`；健康检查、看板地址、WebView、看门狗与前台通知全部跟随该端口，不再写死。
- 同一台设备运行多个实例时，端口建议相差 ≥120，避免派生端口（浏览器控制 base+2、canvas base+4）冲突。

### 构建链

- Gradle `8.11.1` → **`8.14`**，Android Gradle Plugin `8.9.1` → **`8.11.1`**，Kotlin `2.1.20` → **`2.2.20`**。
- 消除 Flutter 3.44.7 的三条"即将不再支持"告警。

### 运行环境

- OpenClaw 内置版 `2026.3.23` → **`2026.11.12`**（npm 最新稳定版；v3.0.1 可在应用内升级到的上限是 `2026.7.1`）。
- Node.js `24.18.1` → **`24.22.3`**（LTS Krypton），npm `11.19.1`。
- 网关协议仍为 v4，`minProtocol 4 / maxProtocol 4`，与本项目的 3–4 兼容区间一致。

### 升级链路

- npm 安装优先使用 `registry.npmmirror.com`，失败时自动回退官方 `registry.npmjs.org`；版本元数据查询同样改为国内优先。
- 安装前检查可用空间：全新安装 1.0 GB、版本切换 1.4 GB，不足时直接提示所需与剩余容量。
- Node engines 不满足时，提示中直接给出该版本要求的范围，并在版本列表渲染阶段就标红，点击前即可判断。

### 功能取舍

- **移除本地模型**：不再包含 llama.cpp 安装、GGUF 模型管理与本地对话页。
- **语言收敛**：仅保留简体中文与英文，默认简体中文。
- **AI 提供商收敛**：新建入口只保留 DeepSeek、小米 MiMo 与自定义兼容端点；历史配置仍可读取。
- **移除遗留 Node CLI**：不再发布 `openclawx` npm 包。

### 修复

- 版本策略中 `knownLatestVersion` 长期停在 `2026.7.1`，导致最新版被标记为"历史版本"。
- 环境恢复页不再硬编码内置版本号；无内置运行时则隐藏该入口。
- 移除 `google_fonts` 运行时下载字体，改用系统字体。
- 修正 3 处 GBK/UTF-8 转换损坏的注释与正则。

## 两个安装包怎么选

本版同时提供正式包与共存包，请按需求二选一：

| 文件 | 包名 | 行为 |
| --- | --- | --- |
| `OpenClaw-v4.0.0-arm64-v8a.apk` | `com.junwan666.openclawzh` | 正式包。与 v3.0.1 同包名、同签名且 `versionCode` 更高，**安装会覆盖 v3.0.1**。 |
| `OpenClaw-v4.0.0-arm64-v8a-side.apk` | `com.junwan666.openclawzh.v4` | 共存包。独立应用，桌面显示为 `OpenClaw v4`，**不覆盖 v3.0.1**，两者可同时安装。 |

**想保留 v3.0.1 同时试用 v4.0.0，请装 `-side.apk`。**

共存包的三点注意：

1. 数据完全隔离。side 版首次打开需要重新下载运行时（约 150–250 MB）并重新配置 AI 提供商；如需复用旧数据，请在 v3.0.1 的备份中心导出后再于 side 版导入。
2. 两个应用默认都监听 `18789`，同一时间只能启动一个网关。要并行使用，请把 side 版的端口改为 `19089`（设置 → 网关 → 网关端口）。
3. side 版不会被正式包覆盖，也不会自动更新；后续版本需要手动安装新的 `-side.apk`。

## 安装说明

覆盖升级：先通过备份中心导出数据，再安装 `OpenClaw-v4.0.0-arm64-v8a.apk`（`versionCode 2083` 可直接覆盖 v3.0.1 的 `2082`，前提是使用正式签名）。

共存安装：直接安装 `OpenClaw-v4.0.0-arm64-v8a-side.apk`，无需卸载 v3.0.1。

## 验证记录

- `flutter analyze`：0 error / 0 warning。
- `flutter test`：133 项全部通过。
- 构建环境与 CI 一致：Flutter `3.44.7`、Java 17、Gradle `8.14`、AGP `8.11.1`、Kotlin `2.2.20`。
- 归档包 SHA-256 前 16 位：`2c8d0dcd74076391`（本地构建，调试签名）。

## 签名说明（重要）

- 本仓库由 fork 自行构建，未配置 `KEYSTORE_BASE64` / `KEYSTORE_PASSWORD` / `KEY_ALIAS` / `KEY_PASSWORD` 四项 secrets，因此 CI 日志中 `Setup signing` 会被跳过，产物为**调试签名**。
- 调试签名的正式包（`com.junwan666.openclawzh`）与 v3.0.1 的签名不一致，**无法覆盖安装**，会提示「应用未安装 / 签名不一致」。想与 v3.0.1 共存请直接装 `-side.apk`；想替换 v3.0.1 需先卸载，或自备 keystore 配置上述 secrets 后重新构建。
- `-side.apk` 使用独立包名，签名差异不影响安装。
