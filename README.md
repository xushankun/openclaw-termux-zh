<div align="center">
  <img src="assets/ic_launcher.png" alt="OpenClaw" width="160" />
  <h1>OpenClaw 中文整合版</h1>
  <p>
    <a href="README.md">简体中文</a> | <a href="docs/README_en.md">English</a>
  </p>
  <p>面向中文用户维护与分发的 OpenClaw Android 独立整合版本</p>
  <p>按需部署 Ubuntu RootFS、Node.js 与 OpenClaw 运行环境，重点优化中文文档、移动端配置体验与 Android 原生集成。</p>
  <p>
    <img src="https://img.shields.io/badge/Release-v4.1.2-2563EB?style=for-the-badge" alt="Release v4.1.2" />
    <img src="https://img.shields.io/github/stars/xushankun/openclaw-termux-zh?style=for-the-badge&logo=github" alt="GitHub stars" />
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
> 本 fork：`xushankun/openclaw-termux-zh`（已脱离 upstream fork，独立发布）。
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
> - **本仓库的 CI 产物是轻量包**：APK 只包含应用本体（约 14 MB），Ubuntu RootFS、Node.js 与 OpenClaw 在首次初始化时联网获取，需要约 1.5 GB 空闲空间。需要在无网环境安装时，按「内置运行时与轻量包」一节自行构建离线包。
> - v4.1.2 起发布包签名固定，可在 App 内或 `adb install -r` 直接覆盖安装并保留全部数据。
> - **v4.1.1 及更早的所有 CI 包签名各不相同**（v1.8.5 起 workflow 就带着签名判断恒假的 bug，从未真正用稳定密钥签过），它们之间以及与官方 v3 之间都无法互相覆盖。从这些版本升级是最后一次需要手动处理：先导出备份，再卸载重装。
> - 导入配置或工作目录备份会**替换**而非合并现有数据，详见「数据保留边界」。
> - 节点能力中的 `Canvas` 目前仍是未实现状态，README 会展示能力规划，但这项功能现在不能当成已可用能力使用。
> - 如果要长时间运行 Gateway、做局域网访问或后台保持会话，建议**关闭系统电池优化**，并正确授予存储等必要权限。

## 数据保留边界

「更新」有四种，保留范围**完全不同**，不要互相套用：

| 操作 | `/root/.openclaw` 内数据 | 其余 rootfs |
|---|---|---|
| **覆盖安装 APK**（同签名，含 App 内更新） | 全部保留 | 全部保留 |
| **切换 OpenClaw 版本**（升/降级） | 保留下方 15 项 | 不动 |
| **重新运行安装**（设置页入口，重建 rootfs） | 保留下方 15 项 | **丢失**，全部来自新归档 |
| **导入工作目录备份** | **先清空这 15 项，再解压** | 不动 |

三点容易误判的：

- **重装不会清空你的配置**。`preserveExistingWorkspace()` 会把 `.openclaw` 的 15 项复制进新 rootfs，因此「重新运行安装」可以安全地用来修环境。但 `.openclaw` 之外的东西会回到出厂状态——`/root/.ssh`、apt 额外装的包、改过的 `/etc` 都不会留下。
- **导入备份是替换，不是合并**。解压前会先删掉这 15 项，所以备份里没有的目录，恢复后也不存在；导入前建议先导出一份当前备份。安全性方面有一道保障：压缩包会先通过结构与路径校验，校验不通过则不会删除任何东西。
- **切换版本是全程有回滚的**。事务清单在第一次破坏性移动之前就落盘，App 或设备中断后会在下次启动自动回滚，不会停在半安装状态。

<details>
<summary>受保护的 15 项清单（四处逻辑共用同一份定义）</summary>

`.env`、`openclaw.json`、`data`、`memory`、`skills`、`config`、`extensions`、`agents`、`state`、`devices`、`nodes`、`identity`、`workspace`、`canvas`、`skill-workshop`

</details>

代码真源：`BootstrapManager.kt` 的 `workspaceBackupRelativePaths`。

## v4.1.2 变更

- **发布包签名固定**：CI 使用稳定的发布签名密钥，并在构建后校验证书指纹。产物签名一致，可直接覆盖安装已有版本，配置、会话、模型、qqbot 绑定全部保留。
- **自启网关增加前置条件**：「自动启动网关」开关仍默认关闭；打开后还需确有可用配置（存在带非空 API Key 的提供商，或已配置一个消息通道）才会自动启动。
- **CI 校验强化**：tag 版本号、`pubspec.yaml`、`AppConstants.version` 三者必须一致；构建号必须 ≥ 90；证书指纹不符立即失败。

## v4.1.1 变更

- **包名回到正式包**：`com.junwan666.openclawzh`，与 v3 共用数据槽位，不再发布共存包；网关端口回到 `18789`。
- **内置默认配置**：首次启动合并包内 `assets/defaults/openclaw-default.json`（5 个 provider、主模型 `mimo-v2.6-pro`、节点命令白名单、QQ 机器人凭据）。
- **修复初始化卡 94%**：网关锁残留导致第二次启动自证归属失败，现每轮启动前先清锁。
- **健康检查超时 3 分钟 → 5 分钟**：真机冷启动约 154 秒，原余量过窄。

## v4.0.0 变更

- **移除本地模型**：不再包含 llama.cpp 安装、GGUF 模型管理、本地对话页与相关原生服务。
- **语言收敛为中英双语**，默认简体中文；日语与繁体中文因翻译完整度不足已移除，相关区域回退到简体中文。
- **轻量化打包**：不再把 300 MB 级运行环境塞进 APK，安装包从 331 MB 级降到 `13.4 MB`（实测）。
- **移除遗留 Node CLI**：仓库不再提供 `openclawx` npm 命令，仅保留 Android 应用。
- **AI 提供商收敛**：新建入口只保留 DeepSeek、小米 MiMo 与自定义 OpenAI 兼容端点；其余预设不再展示，已有配置仍可正常读取。

## v4.0.1 变更

- **版本钉死不再被绕过**：未显式选版本时回退 `pinnedOpenClawVersion`（`2026.11.11`），避免跟随 npm latest 装进有问题的 `2026.11.12`。
- **修复 `No safe OpenClaw temp root`**：启动前执行 `chmod go-w /` + `chmod 1777 /tmp`，解决 PRoot 虚拟根权限导致网关启动约 10 秒后自杀。
- **网关「僵尸运行中」**：改为探测健康才保留 `running`，连续 3 次健康失败自动降级 `starting`。
- **轻量包启动异常**：无 `assets/runtime/` 时不再白抛 `The asset does not exist or has empty data.`。
- **插件版本固定**：QQ Bot 插件固定 `@tencent-connect/openclaw-qqbot@2.0.4`，微信安装器固定 `@2.1.4`，避免 `@latest` 引入不兼容。

## 功能亮点

- 一键安装 Android 独立运行环境：Ubuntu RootFS、Node.js、OpenClaw 按需下载与部署，APK 保持精简。
- 中文首页与安装向导，可直接选择 OpenClaw 版本并完成初始化。
- 安装向导内含“预构建资源配置”引导，进入后是独立页面：可一键填充 GitHub `basic-resource` 默认链接，也可分别填写预构建 RootFS、Ubuntu base RootFS、Node.js 三个资源链接，或分别选择本地压缩包。
- AI 提供商管理（DeepSeek / 小米 MiMo / 自定义兼容端点）、消息平台接入、可选组件安装、节点能力配置。
- 网关端口可配置（设置 → 网关），默认 `18789`；同机运行多个实例时各用各的端口。
- 支持配置文件编辑、对话日志查看、备份导出、备份库切换与工作目录恢复。
- 支持局域网访问说明、节点日志复制、结构化对话日志展示等移动端优化。
- 支持 ARM64 APK 打包，便于真机测试。

## OpenClaw 版本通道与兼容性

安装向导和首页版本卡片使用显式通道，不会用 npm 最新版静默替换稳定版：

| 通道 | OpenClaw 版本 | 默认行为 | Gateway 协议 | Node.js |
| --- | --- | --- | --- | --- |
| 推荐稳定版 | `2026.11.11` | 标记“推荐”；通过 npm 安装 | 兼容 v4 | ARM64 使用 `24.22.3` |
| 历史版本 | npm 中 `2026.3.13` 及之后的其他版本 | 允许手动选择，不标记 Stable/Experimental；更早版本不再显示 | 依据服务端能力协商 | 安装前按完整 `engines.node` 范围校验 |

> `2026.11.12` 虽为 npm 最新版，但在 PRoot 下会破坏 state 迁移（`doctor --fix` 不收敛、网关在 state 准入上反复自锁），因此安装器钉在 `2026.11.11`。代码中它作为 `knownLatestVersion` 存在，仅供版本提示，不作为默认安装目标。

版本和运行时兼容层还包含以下保护：

- v3/v4 握手、Token、deviceToken、scope 和服务端重试建议由独立协议层处理；鉴权错误不会触发协议降级，deviceToken 最多重试一次。
- 启动时区分 `fresh / complete / repairable / upgradeInterrupted / manualRecoveryRequired`；自动修复只重建 wrapper、Bionic Bypass、PRoot compatibility 和 DNS 等运行文件，不删除 RootFS、配置或用户数据。
- 升级或降级前会显示来源、目标和通道，并创建保护性快照；失败时回滚 package、command 以及 `.openclaw` 下的 15 项数据（含记忆、技能、会话与节点状态）。降级保留 7.x 新增状态，但旧版可能忽略新字段。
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

### 在 App 内升级

首页右上角的版本号徽章就是更新入口：点击后读取本仓库 GitHub Release 的最新 tag，若有更新则提示并可下载 APK，下载完成后调起系统安装器。设置页也有同样的「检查更新」入口。

更新源固定为本 fork 的 `releases/latest`（`AppConstants.githubApiLatestRelease`），不走上游，避免拿到签名不兼容的官方包。由于采用同签名覆盖安装，升级后配置、会话与环境全部保留。

> **v4.1.1 起 v4 正式接替 v3**：包名回到 `com.junwan666.openclawzh`，与 v3 共用同一数据槽位，装完直接接管原有目录，不再并存发布。桌面标签 `OpenClaw`、网关端口回 `18789`。
>
> v4.0.2 起把运行环境打进 APK：Ubuntu 24.04.3 + Node.js `24.22.3` + npm `11.19.1` + OpenClaw `2026.11.11`，安装后无需联网即可初始化。APK 因此从 33.6 MB 增至约 370 MB（运行时归档 352 MB + 应用本体）。**注意：该离线包仅本地构建时产生，CI 产物是轻量包**，详见下节。
>
> 运行时归档本身**不含任何用户配置与密钥**（`/root/.openclaw`、`/root/.ssh` 在打包阶段被排除）。模型与 QQ 机器人凭据来自包内 `assets/defaults/openclaw-default.json`（仅本地构建带真实值；仓库里的 `.example` 是占位串）。

## 发布签名与密钥保管

本仓库的 CI 要求四项签名 secrets，否则 tag 构建直接失败：

| Secret | 值 |
| --- | --- |
| `KEYSTORE_BASE64` | keystore 文件的单行 base64 全文 |
| `KEYSTORE_PASSWORD` | keystore 口令 |
| `KEY_ALIAS` | 密钥别名 |
| `KEY_PASSWORD` | 密钥口令 |

**密钥的两条取用路径要分清：**

| 场景 | 密钥从哪来 |
| --- | --- |
| CI 构建（运行时来源） | 上面四个 GitHub Secrets。`Setup signing` 步骤把 `KEYSTORE_BASE64` 解码成 `release.jks` 并生成 `key.properties`，**完全不访问私有库** |
| 本地构建 | 私有仓库的本地克隆（本地没有 secrets）。`scripts/build-apk.sh` 默认读 `~/studyspace/openclaw-signing-repo/openclaw-release.keystore` |

**私有仓库是异地备份与灾难恢复来源，不是 CI 的运行依赖**：

```
git@github.com:xushankun/openclaw-termux-zh-secrets.git
```

该仓库为 **Private**，内含 `openclaw-release.keystore`、对应的 `.b64` 文本，以及 `README.md`（参数、证书指纹、灾难恢复步骤、CI 接入方式）。secrets 丢失或换 GitHub 账号时，从这里重建：

```bash
git clone git@github.com:xushankun/openclaw-termux-zh-secrets.git \
    ~/studyspace/openclaw-signing-repo
```

- 证书 SHA-256 定义在 `signing/expected-cert-sha256.txt`，**只有这一处**：本地脚本与 CI 都读它，换密钥时只改这一个文件。
- 本地构建在**出包前**校验 keystore 自身的证书指纹、**出包后**用 `apksigner` 校验 APK 的实际签名，任一不符立即失败。用 `OPENCLAW_KEYSTORE` 指向别的文件不会绕过校验。
- `app/build.gradle` 里的 release 签名不再回退 debug：密钥缺失时构建直接失败，而不会静默产出一个签名随机的包。

> ⚠️ **不要用 `~/.android/debug.keystore` 顶替发布密钥**。它只是当初那把钥匙的来源，重装系统或换机器会被重新生成成一把不同的。
>
> 另一个更隐蔽的风险是**密钥悄悄换掉**：`build.gradle` 判断签名可用性只看文件存在与否，一旦 keystore 被删，Android 工具链会自动生成新的一把，构建照常成功但签出的是另一个证书。这正是上面两道指纹校验要拦住的情况。


## 发版流程

发版由 **tag 唯一触发**。往 `main` 推代码不会再自动出包 —— 那会让任何一次文案改动都变成全量用户更新，而且绕过了测试。

```
推代码到任意分支 / 提交 PR  →  跑静态检查与单测 → 构建 APK → 只留在 Actions artifact
打 v* tag 并推送            →  以上全部 + 校验签名 + 创建 GitHub Release
```

具体步骤：

```bash
# 1. 版本号三处必须一致，否则 CI 直接失败
#    flutter_app/pubspec.yaml        version: 4.2.0+91
#    flutter_app/lib/constants.dart  static const String version = '4.2.0';
#    tag                              v4.2.0

# 2. 本地先跑一遍，避免把红的分支推上去
cd flutter_app
flutter analyze --no-fatal-infos
flutter test

# 3. 写发布说明（缺失时会退化成自动生成的 notes）
#    release/v4.2.0/Release.zh.md

# 4. 打 tag 触发发版
git tag v4.2.0 && git push origin v4.2.0
```

发版门禁分三层，任一层不过都不会产出 Release：

| 层级 | 检查内容 | 不过的后果 |
| --- | --- | --- |
| `test` job | `flutter analyze` + `flutter test` 全绿 | `build` 与 `release` 都不启动 |
| 版本校验 | pubspec / `AppConstants.version` / tag 三者一致，构建号 ≥ 90 | 构建失败 |
| 签名校验 | APK 证书 SHA-256 等于 `EXPECTED_CERT_SHA256` | 构建失败，不发布 |

想撤回一次发版，删掉 tag 与对应 Release 即可，main 上的代码不受影响。

### 共存测试包

要在**不干扰手机上正在运行的正式版**的前提下验证新构建，用共存包：

```bash
gh workflow run flutter-build.yml -f side_by_side=true
```

产物名为 `OpenClaw-v<版本>-side-by-side-arm64-v8a.apk`，特点：

- 包名 `com.junwan666.openclawzh.v4`，独立 data 目录，与正式版互不可见
- 网关端口 `19089`（正式版 `18789`），两个实例可同时运行
- 桌面图标显示为 `OpenClaw v4`
- 不会进 Release，只在 Actions artifact 里保留 30 天

> 密钥不进公开仓库：公开仓库若含私钥，任何人都能签出同签名 APK 覆盖安装到已装设备，继承其全部 data 目录（含模型密钥、QQ 凭据、会话）。

## v3.0.1 历史亮点

- ARM64 APK 内置 Ubuntu 24.04.3、Node.js 24.18.1、npm 11.16.0 和 OpenClaw 2026.3.23，首次初始化不再下载或执行完整 npm install。
- 首次初始化默认引导配置 DeepSeek 官方 API，不再内置可直接使用的第三方 API Key。
- `7749API（ywd 公益）` 切换到 `open7749` 新端点和模型，并自动迁移旧配置与用户已有 Key。
- QQ 与微信插件改为手动检测和显式安装；QQ 新增独立终端安装页。

## 下载指南

> APK 仅支持 ARM64。**CI 发布的是轻量包（约 14 MB）**，首次初始化需联网下载运行时。

| 文件 | 适用设备 | 大小 | 下载 |
| --- | --- | ---: | --- |
| `OpenClaw-v4.1.2-arm64-v8a.apk` | Android 10+ ARM64 手机和平板 | 约 14 MB | 见 Releases 页面 |

> v4.1.1 起**只发布正式包**（包名 `com.junwan666.openclawzh`）。它会接管 v3 的数据槽位，因此**无法与 v3 并存**。
>
> **签名已固定（v4.1.2 起）**：发布包使用稳定签名，可直接覆盖安装本仓库 v4.1.2 及之后的所有版本，数据保留。若设备上装的是官方签名的 v3 或 v4.1.1 及更早的包（签名各异），因签名不同无法覆盖，需先卸载（会清掉应用数据，务必先导出备份）再安装。
>
> 需要与旧版并排调试时，可手动打开 `flutter_app/android/gradle.properties` 里的 `appIdSuffix=.v4` 自行构建共存包；CI 默认断言该开关为空。

## 快速开始

### 方式一：Android APK（推荐）

1. 从 Releases 下载 `OpenClaw-v4.1.2-arm64-v8a.apk`。
2. 安装并打开应用，完成初始化（**需要联网**，约 1.5 GB 空闲空间）。
3. 若要沿用旧数据：同签名可直接覆盖安装；签名不一致时先导出备份，再卸载重装并在应用内导入。
4. 启动 Gateway，点击首页地址打开 Web 控制台。

> 已在用 v4.1.2 及之后的版本时，不必再走下载安装：点首页右上角版本号即可检查更新、下载并覆盖安装。

### 方式二：源码构建

构建链要求：Flutter `3.44.7`、JDK 17+、Gradle `8.14`、AGP `8.11.1`、Kotlin `2.2.20`。
（Flutter 3.50+ 要求 Gradle ≥ 9.3.1，本项目尚未迁移，请勿直接升级 Flutter。）

```bash
git clone https://github.com/xushankun/openclaw-termux-zh.git
cd openclaw-termux-zh
bash scripts/fetch-proot-binaries.sh
python scripts/build_release.py --version 4.1.2 --build-number 90 --non-interactive
```

发布脚本只生成 ARM64 APK。**从仓库 clone 构建得到的是轻量包**：运行环境不在安装包内，由应用首次初始化时下载。

Release 构建开启 R8 混淆与资源压缩，混淆规则位于 `flutter_app/android/app/proguard-rules.pro`。

### 内置运行时与轻量包

同一份代码可以产出两种包，区别只在 `flutter_app/assets/runtime/` 是否有归档：

| | 轻量包（CI 默认） | 离线包（仅本地可构建） |
| --- | --- | --- |
| 首启行为 | 联网下载 rootfs + Node.js + OpenClaw | 直接解压包内归档，无需联网 |
| 体积 | 约 14 MB | 约 370 MB（运行时归档 352 MB + 应用本体） |
| 归档位置 | 无 | `flutter_app/assets/runtime/openclaw-runtime-*.tar.gz` + `runtime-manifest.json` |

`assets/runtime/` 下的归档被 `.gitignore` 排除，CI 拿不到，因此 CI 产物恒为轻量包；该目录本身靠 `.gitkeep` 保留，因为 `pubspec.yaml` 声明了 `assets/runtime/`，目录不存在会让 `flutter build` 直接失败。

`BundledRuntimeService.hasBundledRuntime()` 会探测 `runtime-manifest.json` 是否存在并自动选择路径，两条路径自洽。要构建离线包，把归档放入该目录后本地执行 `flutter build apk --release`（或 `git add -f` 后推送让 CI 构建）。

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
- [release/v4.1.2/Release.zh.md](release/v4.1.2/Release.zh.md)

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

`--split-per-abi` 会让 AGP 给 arm64-v8a 包加 2000 的 ABI 偏移（`4.1.2+90` → `versionCode 2090`）。
不加这个参数直接 `flutter build apk --release` 得到的是 `versionCode 90`，与 Release 包差 2000，
安装时会被判定为降级而拒绝覆盖。

本地构建若要产出能覆盖手机的包，还需要用自己的 keystore 签名（`flutter_app/android/key.properties`），
且证书必须与设备上已装的包一致。fork 的正式发布用的是上文「发布签名与密钥保管」中的稳定密钥。
