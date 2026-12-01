<div align="center">
  <img src="assets/ic_launcher.png" alt="OpenClaw" width="160" />
  <h1>OpenClaw 中文整合版</h1>
  <p>
    <a href="README.md">简体中文</a> | <a href="docs/README_en.md">English</a>
  </p>
  <p>面向中文用户维护与分发的 OpenClaw Android 独立整合版本</p>
  <p>按需部署 Ubuntu RootFS、Node.js 与 OpenClaw 运行环境，重点优化中文文档、移动端配置体验与 Android 原生集成。</p>
  <p>
    <img src="https://img.shields.io/badge/Release-v4.0.1-2563EB?style=for-the-badge" alt="Release v4.0.0" />
    <img src="https://img.shields.io/github/stars/JunWan666/openclaw-termux-zh?style=for-the-badge&logo=github" alt="GitHub stars" />
    <img src="https://img.shields.io/badge/Android-10%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android" />
    <img src="https://img.shields.io/badge/License-MIT-111827?style=for-the-badge" alt="License" />
  </p>
  <p>
    <img src="https://img.shields.io/badge/Flutter-App_Shell-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Dart-UI_Logic-0175C2?style=flat-square&logo=dart&logoColor=white" alt="Dart" />
    <img src="https://img.shields.io/badge/Kotlin-Android_Service-7F52FF?style=flat-square&logo=kotlin&logoColor=white" alt="Kotlin" />
    <img src="https://img.shields.io/badge/Ubuntu-RootFS-E95420?style=flat-square&logo=ubuntu&logoColor=white" alt="Ubuntu" />
    <img src="https://img.shields.io/badge/Node.js-Runtime-339933?style=flat-square&logo=nodedotjs&logoColor=white" alt="Node.js" />
    <img src="https://img.shields.io/badge/OpenClaw-Gateway-0F172A?style=flat-square" alt="OpenClaw" />
  </p>
</div>

> 本仓库为社区维护的中文整合版，主要用于中文用户维护、测试与分发。
>
> 整合来源：
> - Android 集成上游：[`mithun50/openclaw-termux`](https://github.com/mithun50/openclaw-termux)
> - 汉化基础分支：[`TIANLI0/openclaw-termux` 的 `feature/translation` 分支](https://github.com/TIANLI0/openclaw-termux/tree/feature/translation)
> - OpenClaw 核心项目：[`openclaw/openclaw`](https://github.com/openclaw/openclaw)

## 项目定位

这个仓库的目标不是简单把 OpenClaw 打成 APK，而是让中文 Android 用户更容易完成以下事情：

- 在手机上直接安装 Ubuntu RootFS、Node.js 与 OpenClaw，不依赖 Termux。
- 用中文界面完成初始化、配置、日志查看、版本切换和备份恢复。
- 在 Android 上管理 AI 提供商、消息平台、网关和节点能力。
- 更直观地编辑 `openclaw.json`、查看对话日志和恢复记忆/会话数据。

## 重要警告

> [!IMPORTANT]
> - **本仓库不是 OpenClaw 官方 Android 发布渠道，升级前请自行评估兼容性与风险**。
> - **本版本不内置运行环境**：APK 只包含应用本体，Ubuntu RootFS、Node.js 与 OpenClaw 在首次初始化时联网获取。首次安装需要可用的网络与约 1.5 GB 空闲空间。
> - v3.0.0 启用新的长期正式签名，不能覆盖安装 2.x。旧用户必须先导出备份，再卸载旧版、安装新版本并导入备份。
> - 导入配置或工作目录备份时，会覆盖当前 `/root/.openclaw` 下的核心数据；恢复前请先确认自己是否需要另做备份。
> - 节点能力中的 `Canvas` 目前仍是未实现状态，README 会展示能力规划，但这项功能现在不能当成已可用能力使用。
> - 如果要长时间运行 Gateway、做局域网访问或后台保持会话，建议**关闭系统电池优化**，并正确授予存储等必要权限。

## v4.0.1 变更

- **移除本地模型**：不再包含 llama.cpp 安装、GGUF 模型管理、本地对话页与相关原生服务。
- **语言收敛为中英双语**，默认简体中文；日语与繁体中文因翻译完整度不足已移除，相关区域回退到简体中文。
- **轻量化打包**：不再把 300 MB 级运行环境塞进 APK，仓库与安装包体积大幅下降。
- **运行环境升级**：Node.js `24.22.3`、npm `11.19.1`、OpenClaw `2026.11.11`。
- **移除遗留 Node CLI**：仓库不再提供 `openclawx` npm 命令，仅保留 Android 应用。
- **AI 提供商收敛**：新建入口只保留 DeepSeek、小米 MiMo 与自定义 OpenAI 兼容端点；其余预设不再展示，已有配置仍可正常读取。
- **插件版本固定**：QQ Bot 插件固定 `@tencent-connect/openclaw-qqbot@2.0.4`，微信安装器固定 `@2.1.4`，避免 `@latest` 引入不兼容。

## 功能亮点

- 一键安装 Android 独立运行环境：Ubuntu RootFS、Node.js、OpenClaw 按需下载与部署，APK 保持精简。
- 中文首页与安装向导，可直接选择 OpenClaw 版本并完成初始化。
- 独立的“预构建资源配置”页，可分别填写预构建 RootFS、Ubuntu base RootFS、Node.js 三个资源链接，或分别选择本地压缩包。
- AI 提供商管理（DeepSeek / 小米 MiMo / 自定义兼容端点）、消息平台接入、可选组件安装、节点能力配置。
- 网关端口可配置（设置 → 网关），默认 `18789`；同机运行多个实例时各用各的端口。
- 支持配置文件编辑、对话日志查看、备份导出、备份库切换与工作目录恢复。
- 支持局域网访问说明、节点日志复制、结构化对话日志展示等移动端优化。
- 支持 ARM64 APK 打包，便于真机测试。

## OpenClaw 版本通道与兼容性

安装向导和首页版本卡片使用显式通道，不会用 npm 最新版静默替换稳定版：

| 通道 | OpenClaw 版本 | 默认行为 | Gateway 协议 | Node.js |
| --- | --- | --- | --- | --- |
| 推荐稳定版 | `2026.11.12` | 标记“推荐”；通过 npm 安装 | 兼容 v4 | ARM64 使用 `24.22.3` |
| 历史版本 | npm 中 `2026.3.13` 及之后的其他版本 | 允许手动选择，不标记 Stable/Experimental；更早版本不再显示 | 依据服务端能力协商 | 安装前按完整 `engines.node` 范围校验 |

版本和运行时兼容层还包含以下保护：

- v3/v4 握手、Token、deviceToken、scope 和服务端重试建议由独立协议层处理；鉴权错误不会触发协议降级，deviceToken 最多重试一次。
- 启动时区分 `fresh / complete / repairable / upgradeInterrupted / manualRecoveryRequired`；自动修复只重建 wrapper、Bionic Bypass、PRoot compatibility 和 DNS 等运行文件，不删除 RootFS、配置或用户数据。
- 升级或降级前会显示来源、目标和通道，并创建保护性快照；失败时回滚 package、command 和配置。降级保留 7.x 新增状态，但旧版可能忽略新字段。
- 自定义 Provider Base URL 只去除首尾空白，不会自动追加 `/v1`；探测请求需要的 endpoint 仅在发起请求时拼接。

详细设计和验证记录见 [兼容性分析](docs/openclaw-2026.7-compatibility-analysis.zh.md)、[实施计划](docs/openclaw-2026.7-implementation-plan.zh.md) 与 [回归记录](docs/openclaw-2026.7-regression-record.zh.md)。

## 界面截图

<table>
  <tr>
    <td align="center"><img src="assets/home-dashboard.jpg" alt="首页" width="220" /><br />首页</td>
    <td align="center"><img src="assets/ai-providers.jpg" alt="AI 提供商" width="220" /><br />AI 提供商</td>
    <td align="center"><img src="assets/messaging-platforms.jpg" alt="消息平台" width="220" /><br />消息平台</td>
    <td align="center"><img src="assets/optional-packages.jpg" alt="可选组件" width="220" /><br />可选组件</td>
  </tr>
  <tr>
    <td align="center"><img src="assets/node-capabilities.jpg" alt="节点能力" width="220" /><br />节点能力</td>
    <td align="center"><img src="assets/config-editor.jpg" alt="配置文件编辑" width="220" /><br />配置文件编辑</td>
    <td align="center"><img src="assets/backup-export.jpg" alt="导出备份" width="220" /><br />导出备份</td>
    <td align="center"><img src="assets/webui-chat.jpg" alt="WebUI 对话界面" width="220" /><br />WebUI 对话界面</td>
  </tr>
</table>

## 节点能力

当前 Android 端已经围绕“设备能力接入 Gateway”做了基础支持，能力状态如下：

| 能力 | 状态 | 说明 |
| --- | --- | --- |
| Camera | ✅ 已接入 | 拍照和视频片段采集 |
| Location | ✅ 已接入 | 获取设备 GPS 坐标 |
| Screen Recording | ✅ 已接入 | 录制设备屏幕，每次都需要授权 |
| Flashlight | ✅ 已接入 | 控制手电筒开关 |
| Vibration | ✅ 已接入 | 触发振动和触觉反馈 |
| Sensors | ✅ 已接入 | 读取加速度计、陀螺仪、磁力计、气压计等 |
| Serial | ✅ 已接入 | 蓝牙和 USB 串口通信 |
| Canvas | ⏳ 暂未启用 | 当前 Android 端 WebView Canvas capability 仍未实现 |

补充说明：

- 节点页支持本地网关和远程网关两种连接方式。
- 已加入节点日志查看与复制，方便排查连接和配对问题。
- `Canvas` 在代码里是明确返回 `NOT_IMPLEMENTED` 的占位实现，不是隐藏入口。

## 架构图

下面是这个整合版的大致结构：

<div align="center">
  <img src="assets/architecture.webp" alt="OpenClaw 中文整合版架构图" width="100%" />
</div>

可以简单理解为：

- `flutter_app/` 负责 Android 端 UI、权限、安装流程和原生能力桥接。
- PRoot 里的 Ubuntu 负责承载 Node.js 与 OpenClaw CLI / Gateway 运行环境。
- `/root/.openclaw` 负责保存配置、记忆、技能、扩展和会话等核心数据。
- 节点能力是 Android 设备侧的补充能力层，通过配对后向 Gateway 暴露设备能力。

## 当前正式发布版本

- 当前版本：`v4.1.2`（修复发布包签名不稳定，覆盖安装可保留全部配置；`versionCode 2090`）
- 上一个正式版本：`v4.1.1`（内置离线运行时 + 内置默认配置；`versionCode 2089`）
- 发布说明：[release/v4.1.2/Release.zh.md](release/v4.1.2/Release.zh.md)
- 改动日志：[CHANGELOG.md](CHANGELOG.md)

> **v4.1.2 起发布包签名固定**：此前 CI 每次构建都用 runner 现场生成的临时 debug
> keystore 签名，导致每个包证书都不同，无法覆盖安装已有版本。现在必须配置
> `KEYSTORE_BASE64` 等签名密钥，构建后还会校验证书指纹，不一致直接失败。
> 从本版起可以直接覆盖安装，配置、会话、模型、qqbot 绑定全部保留。

> **v4.1.1 起 v4 正式接替 v3**：包名回到 `com.junwan666.openclawzh`，与 v3 共用同一数据槽位，装完直接接管原有目录，不再并存发布。桌面标签 `OpenClaw`、网关端口回 `18789`。
>
> v4.0.2 起把运行环境打进 APK：Ubuntu 24.04.3 + Node.js `24.22.3` + npm `11.19.1` + OpenClaw `2026.11.11`，安装后无需联网即可初始化。APK 因此从 33.6 MB 增至约 380 MB。
>
> 运行时归档本身**不含任何用户配置与密钥**（`/root/.openclaw`、`/root/.ssh` 在打包阶段被排除）。模型与 QQ 机器人凭据来自包内 `assets/defaults/openclaw-default.json`（仅本地构建带真实值；仓库里的 `.example` 是占位串）。

## v3.0.1 历史亮点

- ARM64 APK 内置 Ubuntu 24.04.3、Node.js 24.18.1、npm 11.16.0 和 OpenClaw 2026.3.23，首次初始化不再下载或执行完整 npm install。
- 首次初始化默认引导配置 DeepSeek 官方 API，不再内置可直接使用的第三方 API Key。
- `7749API（ywd 公益）` 切换到 `open7749` 新端点和模型，并自动迁移旧配置与用户已有 Key。
- QQ 与微信插件改为手动检测和显式安装；QQ 新增独立终端安装页。

## 下载指南

> APK 仅支持 ARM64。v4.0.2 起内置运行时，首次初始化无需联网。

| 文件 | 适用设备 | 大小 | 下载 |
| --- | --- | ---: | --- |
| `OpenClaw-v4.1.1-arm64-v8a.apk` | Android 10+ ARM64 手机和平板 | 约 380 MB | 见 Releases 页面 |

> v4.1.1 起**只发布正式包**（包名 `com.junwan666.openclawzh`）。它会接管 v3 的数据槽位，因此**无法与 v3 并存**。
>
> **签名限制**：本仓库 fork 构建未配置 release 签名，APK 用 debug 签名。若设备上装着官方签名的 v3，因签名不同无法覆盖安装，需先卸载 v3（会清掉应用数据，务必先在 v3 里用备份中心导出），再装 v4.1.1。
>
> 需要与旧版并排调试时，可手动打开 `flutter_app/android/gradle.properties` 里的 `appIdSuffix=.v4` 自行构建共存包；CI 默认断言该开关为空。

## 快速开始

### 方式一：Android APK（推荐）

1. 旧用户先通过备份中心导出重要数据，再卸载旧签名版本。
2. 安装 ARM64 版本，打开应用并完成初始化（**需要联网**，约 1.5 GB 空闲空间）。
3. 在完成页点击“进入 OpenClaw”，按需导入旧版备份。
4. 启动 Gateway，点击首页地址打开 Web 控制台。

### 方式二：源码构建

构建链要求：Flutter `3.44.7`、JDK 17+、Gradle `8.14`、AGP `8.11.1`、Kotlin `2.2.20`。
（Flutter 3.50+ 要求 Gradle ≥ 9.3.1，本项目尚未迁移，请勿直接升级 Flutter。）

```bash
git clone https://github.com/JunWan666/openclaw-termux-zh.git
cd openclaw-termux-zh
bash scripts/fetch-proot-binaries.sh
python scripts/build_release.py --version 4.0.0 --build-number 83 --non-interactive
```

发布脚本只生成 ARM64 APK；运行环境不在安装包内，由应用首次初始化时下载。
Release 构建开启 R8 混淆与资源压缩，混淆规则位于 `flutter_app/android/app/proguard-rules.pro`。

#### 与已安装版本共存（测试用）

想在同一台设备上保留正式版、同时试用新构建，可让产物使用独立的应用标识：

```bash
# 1. 取消 android/gradle.properties 里这一行的注释
#    appIdSuffix=.v4

# 2. 正常构建
cd flutter_app
flutter build apk --release --split-per-abi --target-platform android-arm64

# 3. 构建完成后重新注释掉该行，恢复正常包名
```

产物包名为 `com.junwan666.openclawzh.v4`，桌面显示为 `OpenClaw v4`；数据目录、FileProvider authority、通知渠道都随 applicationId 隔离，**不会覆盖、也不会读取已安装的正式版**。

两点注意：

- 新包是**全新空数据**，首次初始化仍要下载运行时。要复用旧配置，请先在正式版里导出备份，再到新版里导入。
- 两个应用默认都用 `18789`。要同时运行，在新版的「设置 → 网关 → 网关端口」改成别的端口（建议与另一个实例相差 **≥120**，避免浏览器控制端口 base+2、canvas 端口 base+4 撞上），然后重启网关。

## 交流反馈

如需交流使用经验、排查问题或反馈建议，欢迎加入 `OpenClaw-zh` 开源项目交流群。

<div align="center">
  <img src="https://img.774966.xyz/wechat/openclaw-zh.png" alt="OpenClaw-zh 开源项目交流群 微信群二维码" width="320" />
  <p>微信扫码加入交流群</p>
</div>

## 更多文档

- [CHANGELOG.md](CHANGELOG.md)
- [docs/jsonl_format_guide.md](docs/jsonl_format_guide.md)
- [docs/README_en.md](docs/README_en.md)
- [release/v3.0.1/Release.zh.md](release/v3.0.1/Release.zh.md)

## Star History

<a href="https://www.star-history.com/?repos=JunWan666%2Fopenclaw-termux-zh&type=date&legend=top-left">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=JunWan666/openclaw-termux-zh&type=date&theme=dark&legend=top-left&sealed_token=3fhNBkM05BEaiplfXAQqss3WKDVm07YucoWP4Jj7xAMYeoamPxoKKWjHWe1351GtIRlOHuOr_niq9R27sAR5kVqT10ie6fhRs4emcBTEDc3P4U9dDCd79ENAY5xqlB_Svvt8zUy-cNKKHOYn4sDEO0dgvKhyJkEFGonI31o771eyrAHj76hXSl03YvTV" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=JunWan666/openclaw-termux-zh&type=date&legend=top-left&sealed_token=3fhNBkM05BEaiplfXAQqss3WKDVm07YucoWP4Jj7xAMYeoamPxoKKWjHWe1351GtIRlOHuOr_niq9R27sAR5kVqT10ie6fhRs4emcBTEDc3P4U9dDCd79ENAY5xqlB_Svvt8zUy-cNKKHOYn4sDEO0dgvKhyJkEFGonI31o771eyrAHj76hXSl03YvTV" />
   <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=JunWan666/openclaw-termux-zh&type=date&legend=top-left&sealed_token=3fhNBkM05BEaiplfXAQqss3WKDVm07YucoWP4Jj7xAMYeoamPxoKKWjHWe1351GtIRlOHuOr_niq9R27sAR5kVqT10ie6fhRs4emcBTEDc3P4U9dDCd79ENAY5xqlB_Svvt8zUy-cNKKHOYn4sDEO0dgvKhyJkEFGonI31o771eyrAHj76hXSl03YvTV" />
 </picture>
</a>

## 免责声明

本仓库为社区维护的中文整合版本，不代表 OpenClaw 官方发布。若用于生产环境，请自行评估兼容性、升级风险与数据安全策略。

## 许可证

MIT，详见 [LICENSE](LICENSE)。

## 构建说明

本地构建**必须**与 CI 使用相同的参数，否则产物 `versionCode` 会对不上：

```bash
cd flutter_app
flutter build apk --release --split-per-abi --target-platform android-arm64
```

`--split-per-abi` 会让 AGP 给 arm64-v8a 包加 2000 的 ABI 偏移（`4.1.1+89` → `versionCode 2089`）。
不加这个参数直接 `flutter build apk --release` 得到的是 `versionCode 89`，与 Release 包差 2000，
安装时会被判定为降级而拒绝覆盖。
