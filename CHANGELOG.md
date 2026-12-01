# Changelog

## v4.1.2 - 修复发布包签名不稳定

**本版让发布包可以覆盖安装已有版本，数据全部保留。**

### 签名固定

此前 CI 每次构建都用 GitHub runner 现场生成的临时 debug keystore 签名，每个包证书都不同，
设备上已有的安装无法被覆盖，用户只能卸载重装并丢失全部配置。真因是签名判断写在 step 级
`if` 里：

```yaml
if: env.KEYSTORE_BASE64 != ''   # step 级 if 读不到该 step 自身的 env 块，恒为假
```

签名步骤从未执行，Gradle 回落到 runner 临时 keystore。现在开关提到 **job 级 env** 求值，
签名步骤真正生效，并在构建后校验 APK 实际证书指纹。

实测四代产物证书，问题一目了然：

| 版本 | 证书 SHA-256（前 8 位） |
| --- | --- |
| v4.0.0 | `7d06ebeb` |
| v4.0.4 | `97f0d829` |
| v4.1.1 | `d4672620` |
| v4.1.2 | `67c1659b` ← 与设备已装包一致 |

### 自启网关增加配置前置条件

「自动启动网关」开关默认仍是关闭。打开后，还需确认确实配置过内容才会自动启动：
存在带非空 API Key 的模型提供商，或至少配置了一个消息通道（QQ / 微信 / 飞书）。

判定要点：`ProviderConfigService.hasUsableModelConfig()` 必须判 apiKey 非空白，因为
`ensureInitialAppConfig()` 会预写一个 apiKey 为空串的 DeepSeek 占位 provider；
`MessagePlatformConfigService.hasConfiguredChannel()` 读 `platforms` 段，空值被归一化为
`{'configured': true}` 也算已配置。全新安装或清空配置后，不会启动一个无事可做的网关。

### CI 校验强化

- 发布构建必须使用固定签名密钥，否则 tag 构建失败（不再静默产出装不上的包）
- 产物证书指纹必须等于 `EXPECTED_CERT_SHA256`，否则失败
- tag 版本号、`pubspec.yaml`、`AppConstants.version` 三者必须一致
- 构建号必须大于等于 90
- 未配签名密钥时不发 Release（避免发布不可安装的包）

### 真机验证

`adb install -r -d` 覆盖安装 v4.1.1 → v4.1.2 实测（黑鲨 PRS-A0 / Android 12）：

| 项目 | 结果 |
| --- | --- |
| versionCode | 2089 → 2090 |
| `firstInstallTime` | 保持不变（证明确为覆盖安装，data 未被清空） |
| 历史会话 | `transcript facts backfill pass complete: 3/3 sessions completed` |
| agent 数据库 | `state/agent-admission ... agentId=main` 正常加载 |
| 模型 / 运行时 | `mimo-v2.6-pro` / `2026.11.11` 均保留 |
| QQ 机器人 | `[qqbot] gateway READY`，自动重连成功 |
| 网关 | 冷启动约 209 秒后就绪，`curl` 返回 HTTP 200 |

## v4.1.1 - v4 正式接替 v3

**包名回到 `com.junwan666.openclawzh`，与 v3 共用同一数据槽位，不再并存发布。**

### 包名从共存包改回正式包

v4.0.x 一直以 `com.junwan666.openclawzh.v4` 发布（标签 "OpenClaw v4"，端口 19089），
目的是让用户并排试用。v4 稳定后继续并存只会带来两个图标、两套数据、两个端口的困扰。

| 项目 | v4.0.x | v4.1.x |
| --- | --- | --- |
| applicationId | `...openclawzh.v4` | `...openclawzh` |
| 桌面标签 | OpenClaw v4 | OpenClaw |
| 网关端口 | 19089 | 18789 |

`appIdSuffix` 开关保留但默认注释。CI 改为断言该开关必须为空，避免误发共存包。

### 内置默认配置

首次启动读取包内 `assets/defaults/openclaw-default.json` 合并进 `openclaw.json`：
5 个 provider、主模型 `custom-openai-2/mimo-v2.6-pro`（含两个 failover）、节点命令白名单、
QQ 机器人凭据。

仓库只提交 `openclaw-default.example.json`（密钥为 `REPLACE_WITH_*`）；真实密钥文件在
`.gitignore` 里，仅本地构建时打入。`DefaultConfigService.hasPlaceholders()` 据此决定
整段覆盖还是只合并结构性字段。

qqbot 凭据放独立的 `bootstrap.qqbot` 段而非 `channels.qqbot`：首次安装时插件还没装，
直接写 `channels.qqbot` 会让网关以 `unknown channel id: qqbot` 拒绝配置（exit 78）。
改为「初始化只登记 plugins.entries → 装好插件后表单自动预填 → 保存才写 channels」。

### 修复初始化卡 94%

首次安装跑到「正在配置本地服务… 94%」必定失败：

```
Setup failed: Bad state: Gateway health check failed after restart:
SocketException: Connection refused ..., port 18789
```

真因在更深处：`[gateway] startup phase: cli.bootstrap.gateway-lock` 阶段抛
`cannot verify Gateway ownership ... holder 10973 at unknown host`。

机理：`_verifyGatewayHealth()` 第 1 次 `startGateway()` 被健康检查超时打断后，进程停了
但 `tmp/openclaw-0/*.lock` 与 `state_leases` 租约残留；第 2 次启动时 PRoot 的 `/proc`
隔离让新进程无法自证锁归属，于是「网关已停」也被判定为被别的 host 占用。

v4.0.4 修过同类锁问题但只覆盖了装插件那条路径。现在 `_verifyGatewayHealth()` 每轮启动
前都先 `stopGateway()` + `clearGatewayLocks()`，成功后再清一次，避免把僵尸锁留给用户
第一次手动启动网关。

### 健康检查超时 3 分钟 → 5 分钟

真机实测（黑鲨 PRS-A0 / Android 12）首次冷启动：`process.bootstrap` 到可用约 154 秒，
其中 `gateway.server-start-import` 单项 18.5 秒，79 个插件走 ESM 解析还要十几秒。
原来 3 分钟只剩 26 秒余量，机器稍忙即判超时；而 `forceBundledRuntime: true` 让每次
重试都重新解压 1.1GB rootfs，超时代价极高。

### 真机验收

初始化 100%、端口 18789、`/health` 返回 `{"ok":true,"status":"live"}`、
模型 `mimo-v2.6-pro`、QQ 机器人 `WebSocket connected` → `gateway READY`（bot `PlanB-Bot`）。

## v4.0.4 - 修好 qqbot 插件安装

本版只有一个目的：让 QQ 机器人插件真的能装上。

### 装插件前先清网关锁

真机按界面提示装插件必定失败，报：

```
cannot verify Gateway ownership from this process at
/root/.openclaw/tmp/openclaw-0/state.<id>.lock.
holder 8200 at unknown host, last renewed 485 s ago.
```

根因双重：初始化收尾的健康检查会启动一次网关并留下 `tmp/openclaw-0/*.lock` 与
`state_leases` 租约；而 PRoot 的 `/proc` 是隔离的，CLI 无法自证锁归属，于是在网关
已停的情况下仍持续抛 `GatewayLockNamespaceError`。

`QqbotInstallerScreen` 原先只调 `ensureSafeTempRoot()`，不处理锁。现在安装前先
`stopGateway()` 再 `clearGatewayLocks()`。清锁后 `openclaw plugins list` 恢复正常
（`Plugins (48/79 enabled)`）。

### versionCode 文档改回真实值

`--split-per-abi` 会让 AGP 给 arm64-v8a 加 2000 偏移，实际是 `2087` 而非 `87`。
同时补上「本地构建必须带 `--split-per-abi`」，否则版本号小 2000、安装被判降级。

## v4.0.3 - 真机实测修复

v4.0.2 装到真机跑一遍后补的两处修复，功能与 v4.0.2 一致。

### 初始化后网关不应常驻

`_verifyGatewayHealth()` 在初始化收尾时启动网关做健康检查，成功路径直接返回、没有停掉。

结果是初始化一结束网关就在跑、界面显示「运行中」，而此刻 `models.providers.*.apiKey` 与 `channels.qqbot` 通常都还没配 —— 等于把 `GatewayPreflightService` 的硬拦截绕过去了。用户看到运行中，实际模型全 401、QQ 消息全收不到。

改为健康检查通过后立即 `stopGateway()`。用户点「启动网关」时才走前置校验，按需引导去配置。

### 离线包的欢迎页文案

`runtime_welcome_screen.dart` 把文案写死成「核心组件在首次初始化时联网下载，安装包保持精简」，内置运行时的包也是这句，用户会误以为必须联网，实际是本地解压。

改为探测 `BundledRuntimeService.hasBundledRuntime()` 后分别显示：离线包说「运行环境已内置，本地解压，无需联网」，轻量包才说联网下载。

## v4.0.2 - 内置离线运行时 + 启动前置校验

### 内置离线运行时

- **重新把运行环境打进 APK**：Ubuntu 24.04.3 + Node.js `24.22.3` + npm `11.19.1` + OpenClaw `2026.11.11 (a257c0f)`，首次初始化无需联网。
- APK 从 33.6 MB 增至约 400 MB；运行时归档压缩后 352 MB，解压后约 1.2 GB。
- 归档在设备上就地提取，**与已安装运行的版本完全一致**，不含 Docker 交叉构建的版本漂移。
- 打包阶段严格排除 `/root/.openclaw`、`/root/.ssh`、`/root/.cache`、`/root/.npm` 与 apt 索引/缓存，**归档内不含任何密钥或用户数据**（已用 `tar -tf | grep -c` 校验为 0）。
- 精简项：`var/lib/apt/lists`（291 MB）、`var/cache/apt`（115 MB）、`usr/share/doc|man`、`usr/local/include`，合计约 470 MB，均可在需要时重建。

### 运行时探测改为自适应

`BundledRuntimeService.hasBundledRuntime` 从 `const bool` 改为探测 `assets/runtime/runtime-manifest.json` 是否真的存在：

- 有归档 → 走内置安装
- 无归档（如 CI 构建的轻量包）→ 自动回退在线安装

这样「改开关」与「放文件」不再需要严格同步，任何一边缺失都不会在启动时抛 asset 异常。

`pubspec.yaml` 声明了 `assets/runtime/`，因此该目录必须存在；用 `.gitkeep` 占位，归档本身被 `.gitignore` 排除（GitHub 单文件上限 100 MB）。

### 启动网关前置校验（硬拦截）

新增 `GatewayPreflightService`，点「启动网关」时先校验，不通过直接拦下并列明原因：

- **模型**：`agents.defaults.model.primary` 非空；provider 存在；`apiKey` 非空且不是 `REPLACE_WITH_*` 占位串。
- **QQ 机器人**：`channels.qqbot` 存在、`enabled`、`appId` 与 `clientSecret` 非空且非占位串；插件目录真实存在。

不做校验的后果很隐蔽：网关能起、`/health` 返回 live，但模型调用全 401、QQ 消息全收不到，用户只看到「运行中」却什么都不工作。弹窗提供「去配置模型」「去配置 QQ 机器人」直达入口。

### App 更新检查

- **数据源改指本 fork**：`xushankun/openclaw-termux-zh`。原先指向上游，版本号不同步且签名冲突，下载了也装不上。
- **顶部版本号可点击**直接检查更新（此前是纯展示标签，旁边另有按钮，用户习惯性点版本号却没反应）。
- **无新版本时改为弹窗**（标题「暂无新版本」+ 当前版本 + 关闭按钮），替代原先会自动消失的 SnackBar。
- 点击时强制重新请求 Release，不再命中「有更新」的旧缓存导致看起来毫无反应。

## v4.0.1 - 安装与网关稳定性修复

### 修复

- **版本钉死不再被绕过**：`installVersion('latest')` 会请求 npm registry 不存在的 `/openclaw/latest` 路径，必然 404。未显式选版本时改为回退 `pinnedOpenClawVersion`（`2026.11.11`），避免跟随 npm latest 装进 2026.11.12。
- **`No safe OpenClaw temp root`**：新增 `OpenClawConfigRepairService.ensureSafeTempRoot()`。OpenClaw 2026.11 起会校验临时根的**所有祖先**，只要有一个 group/world 可写且无 sticky 位就拒绝启动；PRoot 的虚拟根 `/` 恰好是 0777，导致网关启动约 10 秒后自杀。现在安装收尾与每次启动网关前都会执行 `chmod go-w /` + `chmod 1777 /tmp`。
- **网关"僵尸运行中"**：进程存活不等于端口可用。PRoot 下网关自我重启期间老进程还在、监听端口已消失，旧逻辑只要曾经 `startedAt` 过就永久保留 `running`，界面长期撒谎。改为「探测健康才保留 `running`」，并新增连续 3 次健康失败自动降级 `starting`。
- **轻量包启动异常**：`hasBundledRuntime=false` 时没有 `assets/runtime/`，读 manifest 必抛 `The asset does not exist or has empty data.`。入口处强制降级为 `forceBundledRuntime = false`，`_canRestoreBundledVersion` 也先短路，不再白抛异常污染失败日志。
- **内置默认配置补全**：默认配置新增 `auth.profiles`（`custom-openai-2` 走 `api_key` 模式）与 `meta.migrations` 标记，避免装完后模型不可用或重复迁移。qqbot `clientSecret` 更新为实测可用值。

### 说明

- 网关锁残留（`GatewayLockNamespaceError`）属 PRoot `/proc` 隔离的固有限制：`holder` 死亡后新网关无法自证所有权。v4 侧已由 `clearGatewayLocks()` 在启动前清理；v3.0.1 无此逻辑，需手动清 `tmp/openclaw-0/*.lock` 与 `state_leases`。

## v4.0.0 - 轻量化改造

### 破坏性变更

- **移除本地模型**：删除 llama.cpp 安装、GGUF 模型目录、本地对话与相关原生前台服务，共移除约 1 万行代码。
- **语言收敛**：仅保留简体中文与英文，默认简体中文；日语与繁体中文因完整度不足移除，相关区域回退简体中文。
- **不再内置运行环境**：APK 不再打包 Ubuntu RootFS、Node.js 与 OpenClaw，改为首次初始化时下载；安装包体积从 331 MB 级降到 **13.4 MB**（实测）。
- **移除遗留 Node CLI**：不再发布 `openclawx` npm 包。
- **AI 提供商收敛**：新建入口只保留 DeepSeek、小米 MiMo 与自定义 OpenAI 兼容端点。

### 构建

- 开启 R8 代码压缩与资源压缩（`minifyEnabled` + `shrinkResources`）：字节码 11 MB → 约 3.3 MB，APK 28.2 MB → 13.4 MB。
- 新增 `android/app/proguard-rules.pro`：为 `zstd-jni`（JNI 符号）、Apache Commons Compress（ServiceLoader/反射探测）、`usb_serial`（反射 `ActivityThread`）保留必要类与成员。
- Gradle `8.11.1` → `8.14`，AGP `8.9.1` → `8.11.1`，Kotlin `2.1.20` → `2.2.20`，消除 Flutter 3.44.7 的"即将不再支持"告警。
- 关闭 Jetifier（依赖已全量 AndroidX），开启 Gradle 构建缓存；并行执行保持关闭（Flutter 生成的 `evaluationDependsOn(":app")` 会与之死锁）。
- 新增 `appIdSuffix` 开关：在 `android/gradle.properties` 取消注释即可产出独立包名的共存版，用于同机保留正式版做对比测试。
- CI 超时上限 30 → 45 分钟，构建缓存键纳入 `gradle.properties` 与混淆规则；产物名去掉 `-full` 后缀。

### 发布流程

- CI 同时产出正式包与共存包：`OpenClaw-v<version>-arm64-v8a.apk` 与 `OpenClaw-v<version>-arm64-v8a-side.apk`。
- 共存包构建前会校验 `appIdSuffix=.v4` 是否真的生效，避免误产出两个相同包名的产物。
- 修正 CI 中的过时命名：`Build APK & AAB` → `Build APK`，`Build ARM64 full APK` → `Build ARM64 APK`。

### 网关

- 新增「设置 → 网关 → 网关端口」，可修改本地网关监听端口（默认 `18789`，范围 1024–65535），改完重启网关生效。
- 启动命令改为 `openclaw gateway --verbose --port <port>`；健康检查、看板地址、WebView、看门狗、前台通知全部改为跟随该端口，不再写死。
- 同机运行多个实例时，各实例端口建议相差 ≥120，避免派生端口（浏览器控制 base+2、canvas base+4）冲突。

### 依赖与插件

- QQ Bot 插件由 `@latest` 改为固定 `@tencent-connect/openclaw-qqbot@2.0.4`。
- 微信安装器固定为 `@tencent-weixin/openclaw-weixin-cli@2.1.4`。
- 新增 [运行时依赖与版本策略](docs/runtime-dependencies.zh.md)。

### 运行环境

- OpenClaw 升级到 `2026.11.12`（npm 最新稳定版）。
- Node.js 升级到 `24.22.3`（LTS Krypton），npm `11.19.1`。
- 32 位 armv7 因 Node 24 不再提供 `linux-armv7l` 构建，只能停留在 `2026.7.1` 及更早版本。

### 升级链路加固

- npm 安装优先走 `registry.npmmirror.com`，失败自动回退 `registry.npmjs.org`；版本元数据查询同样改为国内优先。
- 安装前检查可用空间：全新安装要求 1.0 GB、版本切换要求 1.4 GB，不足时直接提示所需与剩余容量，避免下载到一半才 `ENOSPC`。
- Node 运行时不可用的提示改为展示该版本要求的 engines 范围，不再只有笼统说明；校验在版本列表渲染时即完成，点击前就能看到。

### 修复

- 版本策略中 `knownLatestVersion` 长期停在 `2026.7.1`，导致最新版被标记为"历史版本"，现与新稳定版同步。
- 环境恢复页不再硬编码内置版本号，改为读取运行时清单；无内置运行时则隐藏该入口。
- 移除 `google_fonts` 运行时下载 Inter 字体，改用系统字体，避免国内网络下首屏字体回退。
- 修复 3 处 GBK/UTF-8 转换损坏的注释与正则。
- 修复初始化向导"使用 GitHub 默认值"时 Node 归档地址返回 404：该地址原本按 `nodeVersion` 拼接到 `basic-resource` release，但该 release 只归档过 `24.18.1`，现改为指向 nodejs.org 官方源。
- 修正发布说明中"OpenClaw 2026.7.1 → 2026.11.12"的表述：v3.0.1 内置的是 `2026.3.23`，`2026.7.1` 只是其可在应用内升级到的上限。
- 仓库清理：删除 198 MB 遗留离线缓存、308 MB 运行时归档、13.5 MB 架构图（转为 109 KB WebP）与 4 张零引用图片。

## v3.0.1 - AI 配置、消息平台安装流程与本地模型修复

### 关键改动

- **首次 AI 配置调整**：默认引导用户配置 DeepSeek 官方 API；初始配置不再内置可直接使用的第三方 API Key。
- **7749API 配置迁移**：提供商 ID 更新为 `open7749`，切换到新端点和模型，并自动迁移旧 ID、模型引用及用户已有 API Key。
- **QQ 与微信插件显式安装**：平台页面不再自动检查或安装插件；QQ 新增独立终端安装页，微信安装结果按进程退出码判断。
- **llama.cpp 运行时下载修复**：最新稳定 Release 缺少 Ubuntu 二进制包时，继续扫描近期滚动版本，再使用固定回退版本。
- **本地模型页面调整**：运行时安装入口和安装日志移到页面前部，简化顶部提示。
- **版本元数据**：应用与 CLI 升级到 `3.0.1`，Android 基础构建号升级到 `82`，ARM64 APK 实际 `versionCode` 为 `2082`。

## v3.0.0 - 内置运行环境、初始化重构与快速版本缓存

### 重大变化

- **ARM64 APK 内置完整运行环境**：内置 Ubuntu 24.04.3、Node.js 24.18.1、npm 11.16.0 和 OpenClaw 2026.3.23；首次初始化不下载核心运行环境，也不执行完整 npm install。
- **首次使用流程整体重构**：新增欢迎与协议页、环形平滑进度、阶段轨道、实时部署动态和独立完成页；初始化完成后由用户确认进入首页。
- **内置环境事务部署与恢复**：加入架构、页大小、空间、SHA-256 和关键文件校验；中断或失败时优先恢复旧 RootFS，避免留下半安装状态。
- **AI 提供商**：默认引导配置 DeepSeek 官方 API；`7749API（ywd 公益）` 改用 `open7749` 和新端点，需用户自行获取 API Key。
- **正式支持 OpenClaw 2026.7.1**：7.1 显示“最新 · 推荐”，配置迁移、Gateway v4、doctor 检查和 Node.js 要求均纳入升级链路。
- **内置版本快速恢复**：选择 2026.3.23 时直接从 APK 提取 OpenClaw 包，不联网、不运行 npm install，也不替换整个 RootFS。
- **完整版本快照缓存**：切离已安装版本时保存完整 OpenClaw 包目录，再次切回时直接交换本地快照并跳过下载与 npm install。
- **npm 缓存升级**：默认容量提升至 1 GB，支持用户设置容量；超限时按旧文件渐进淘汰，不再一次性清空全部缓存。
- **Gateway 与 WebView 优化**：修复冷启动、残留进程、配置准备顺序和 Web 控制台连接延迟；页面缩放提示不再遮挡聊天输入区域。
- **版本元数据**：应用版本升级至 `3.0.0`，Android 基础构建号升级至 `81`，Flutter 分 ABI 后 ARM64 APK 的实际 `versionCode` 为 `2081`；正式发布只生成与内置运行环境匹配的 ARM64 完整版 APK。
- **启用新的长期正式签名**：不再使用 Android Debug 证书；由于签名身份变化，2.x 用户需要先导出备份、卸载旧版、安装 3.0.0 后再导入数据。

## v2.0.3 - OpenClaw 兼容、环境恢复与提供商优化

### 关键改动

- **Stable / Experimental 通道**：固定 `2026.3.23` 为离线可用的默认 Stable；npm `latest` 作为 Experimental 显示，历史版本继续可选但不会误标通道。
- **完整 Node.js engines 校验**：版本范围支持 `||`、上下界、caret、tilde、wildcard、hyphen、prerelease 和数字 revision；只会从已验证运行时中选择真正满足完整范围的 Node.js，arm64/x86_64 固定为 `24.18.1`。
- **Gateway v3/v4 协议层**：新增 hello、auth、policy、features、session defaults 和结构化错误解析；鉴权失败不会误触发降级，deviceToken 重试和 `retryAfterMs` 受单次重试与总连接预算限制。
- **安全恢复模式**：启动状态从单一 Boolean 扩展为 `fresh / complete / repairable / upgradeInterrupted / manualRecoveryRequired`；自动修复仅重建可恢复运行文件，不清理 RootFS 或 `/root/.openclaw`。
- **受保护的升级事务**：升级/降级前备份 package、command、配置和 Session/Goal/Provider 等状态路径，执行 doctor lint/fix、结构化脱敏 diff 和健康验证；事务清单先于破坏性移动落盘，并持久化 package、doctor、配置和验证阶段，App 或设备中断后会在启动时自动回滚非终态事务。
- **自定义 Base URL 保真**：保存、重新加载、连接测试和旧配置迁移均不再给自定义地址追加 `/v1`，内置 OpenAI/OpenRouter 地址继续保留官方路径。
- **冷启动可取消与残留清理**：Gateway 冷启动期间新增“停止网关”操作；停止时按同 UID 的 `/proc` 命令行识别并清理 PRoot/OpenClaw 进程，避免进程重命名后留下残留。
- **AI 提供商目录优化**：自定义模型提供商更名为“自定义 OpenAI 兼容模型”；DeepSeek、英伟达（NVIDIA 免费）和智谱调整到前列，移除 OpenRouter 与 xAI，更新内置模型、Key 获取入口、模型列表拉取和连接测试能力。
- **自定义模型列表拉取**：自定义 OpenAI 兼容配置填写 Base URL 与 API Key 后可自动请求 `/models`，也可手动刷新并从下拉列表选择模型，同时保留手工模型 ID 输入。
- **首次配置简化**：`2026.3.13` 及之后版本使用最小基础配置跳过终端交互，初始化完成后可直接进入首页配置 API；版本选择隐藏更早版本，仅为 `2026.3.13` 与 `2026.3.23` 显示推荐标记。
- **验证门禁**：119 项 Flutter 测试通过，`flutter analyze` 无新增 error/warning；版本策略、Gateway 协议、恢复状态、升级保护、Provider 配置和模型目录均有回归覆盖。
- **版本元数据同步到 `v2.0.3`**：Android 构建号提升到 `78`，用于覆盖安装 v2.0.2 及此前正式包。

## v2.0.2 - 合并运行时瘦身、初始化稳定性与终端性能优化

### 关键改动

- **APK 运行时资源瘦身**：不再把 `assets/bootstrap/` 下的大体积 RootFS / Node.js 资源打进 APK，通用包约 45.96 MB，分 ABI 包约 27 MB。
- **运行时资源支持独立页面配置**：预构建资源配置从安装页挪到独立页面，可一键使用 GitHub `basic-resource` 资源，也可分别填写或选择预构建 RootFS、Ubuntu base RootFS、Node.js 三个资源。
- **保留预构建 rootfs 失败兜底**：如果外部或本地预构建包缺失、解压失败，或基础包校验不通过，会自动回退到标准 Ubuntu base rootfs + 在线 apt 流程，避免初始化卡死。
- **修复 32 位 ARM Node.js 下载 404**：`armeabi-v7a` 设备初始化时不再尝试不存在的 Node.js 24 `linux-armv7l` 包；armv7 单独使用官方仍提供的 Node.js 22.22.2，arm64 和 x86_64 继续使用 Node.js 24.14.1。
- **国内网络 DNS 与镜像兜底优化**：修复部分国内网络下初始化失败并提示 `Temporary failure resolving 'ports.ubuntu.com'` 的问题；DNS 兜底改为 `223.5.5.5`、`119.29.29.29`、`8.8.8.8`，Ubuntu 镜像探测失败时优先留在国内镜像候选。
- **初始化前补齐 apt/dpkg 运行目录**：自动创建 `/var/cache/apt/archives/partial` 和 `/var/lib/apt/lists/partial` 等目录，减少 apt `exit code 100`。
- **PRoot 失败摘要更可诊断**：命令失败时优先展示真正的 `E:`、`Err:`、`dpkg:` 和 DNS 解析错误，不再只显示一串依赖包名。
- **终端输出改为批量刷新**：配置向导、Onboarding、普通终端、包安装和微信安装终端现在会把 PTY 输出合并后再写入 UI，减少 OpenClaw 新版本大量日志输出时的卡顿。
- **安装向导布局与 i18n 补齐**：首次安装页改为小图标标题、步骤时间线和更紧凑的设置区；预构建资源页与示例配置弹窗补齐简体、繁体、英文、日文本地化。
- **终端历史收敛到 3000 行**：降低长时间输出后的内存和渲染压力，提升移动端滚动和输入响应。
- **交互终端默认使用 fast PRoot 模式**：普通终端入口默认避开 `--sysvipc` 等较重兼容参数，减少进入终端后的运行开销，同时保留兼容模式入口方便后续兜底。
- **DNS 初始化统一收口**：终端页面不再各自重复 `setupDirs/writeResolv` 和 DNS fallback，统一走 `ProotDnsService.ensureReady()`，减少进入终端前的重复准备工作。
- **示例配置更新为测试体验链路**：内置 `2026.3.13`、`2026.3.23`、`2026.4.9` 示例配置默认指向 OpenAI 兼容测试提供商，方便新用户快速验证。
- **本地模型路径补充强提醒**：本地模型页明确当前方案是 PRoot + llama.cpp + GGUF CPU，不是 Google AI Edge 原生 GPU。
- **版本元数据同步到 `v2.0.2`**：Android 构建号提升到 `77`，可覆盖安装 v2.0.1 及此前测试包。

## v2.0.1 - 本地模型与对话中心、备份中心和发布整理

### 关键改动

- **自定义模型不再串到其他提供商**：修复 AI 提供商页面中“自定义模型”输入被其他渠道共用的问题；现在自定义模型值只会绑定在当前提供商上，切换渠道时不会错误复用上一次输入。
- **对话日志读取绕开旧的 PRoot DNS 依赖**：日志页改为直接读取应用工作目录中的 JSONL 会话文件，不再为查看会话日志额外走 `runInProot()`；这会一并规避部分设备上再次出现的 `config/resolv.conf ENOENT` 旧问题。
- **首页快捷操作补齐“本地模型和对话”与“备份中心”**：本地模型入口从“可选工具”延伸到首页快捷操作，放在 SSH 下方；日志快捷入口默认隐藏，备份入口改为进入统一的备份中心。
- **本地模型链路补齐为可独立使用的一套工具**：支持安装官方 `llama.cpp` 运行时、内置 GGUF 模型列表、一键下载、在线搜索公开模型、Gemma 4 热门模型预设、中文大白话模型建议、下载进度与预计时间展示，以及已安装模型列表管理。
- **本地对话页升级为直接可用的调试台**：即使本地服务还没启动也能先进入对话页；可在对话设置中切换本地模型、已保存配置或手动填写接口；补齐流式输出、思考开关、思考内容查看、Markdown 渲染、停止按钮、折叠头部、内存占用展示与 API 地址复制。
- **本地模型资源设置更适合手机使用**：新增 CPU 核心、内存软限制和性能模式设置；内存限制改为按 GB 输入，并补充更直白的性能说明。
- **备份能力升级为统一的备份中心**：支持导入外部备份、把当前配置保存到备份库、统一管理和切换已保存备份，以及继续导出配置备份或工作目录备份。
- **正式发布元数据重新收口到 `v2.0.1`**：应用版本、CLI 版本、Node 包版本、README、发布说明与构建目录统一整理到 `v2.0.1`，Android 构建号提升到 `68`，用于本次重新打包发布。

## v2.0.0 - 初始化提速、Web 控制台适配与文档体系升级

### 关键改动

- **初始化配置 API 现在支持内置示例配置直达首页**：安装完成后点击“配置 API”时，会检测当前已安装的 OpenClaw 版本是否命中应用内置示例配置；目前内置 `2026.3.13`、`2026.3.23`、`2026.4.9` 三套示例文件，命中后可一键套用，跳过终端引导，直接进入首页，再到“AI 提供商”中替换成自己的 Base URL、API Key 与模型即可。
- **版本选择与安装链路更适合移动端正式使用**：初始化与首页版本选择默认优先推荐 `2026.3.23`，并为 `2026.3.13`、`2026.3.23` 打上“推荐”标记；安装 OpenClaw 时继续保留详细日志、下载进度、速度与 ETA，并在内部默认附带 `--no-audit`、`--no-fund`、`--no-progress` 与并行编译环境，减少无价值等待。
- **对话日志重构为更直观的气泡时间线**：日志页会自动读取最新 `.jsonl` 会话文件，并按消息、事件、工具调用、原始行拆分显示；支持自动刷新、自动滚动到最新位置、“跳到最新”快捷按钮和一键复制日志，移动端追踪对话过程更直观。
- **“常用命令”升级为支持 Markdown 的“常用说明”**：每条说明改为独立教程页，支持 Markdown 渲染、代码块与提示词复制按钮；新增“如何进行局域网访问”指南，并把浏览器 flag、地址示例、批准设备命令与可直接发给 OpenClaw 的提示词放到对应步骤里，减少误导。
- **配置编辑器与节点页面补齐移动端细节**：配置文件编辑时，软键盘弹出后顶部会收敛成“实时校验 + 保存”紧凑工具栏，给文本区让出更多空间；节点页新增独立配置入口，节点日志支持一键复制，同时明确将 `Canvas` 标记为未可用能力，避免误判。
- **内嵌 Web Dashboard 改为原生自适应优先**：补齐加载超时、空白页探测、`127.0.0.1` / `localhost` 自动切换、外部浏览器打开入口和手动倍率菜单；倍率设置会记忆，下次进入自动恢复，并新增 `Adaptive` 自适应模式，优先按手机可视宽度适配，避免缩小后只压高度、底部出现大片空白。
- **README 与配套文档整体升级到正式发布形态**：主 README 现已补充中文截图墙、节点能力、重要警告、架构图、Star History 与交流反馈入口；新增 `docs/jsonl_format_guide.md`，方便后续继续对齐对话日志格式与展示风格。
- **正式发布元数据同步到 `v2.0.0`**：应用版本、CLI 版本、Node 包版本、发布说明与构建目录统一切换到 `v2.0.0`，Android 构建号提升到 `54`，可覆盖此前的 `2.0.x` 测试包。

## v1.9.9 - 维护备份升级、工作目录恢复与发布链路准备

### 关键改动

- **维护页升级为更通用的备份入口**：设置页现在可导出两种备份，一种是仅包含 `openclaw.json` 的配置文件，另一种是带标识的工作目录压缩包；导入时会自动识别配置 JSON、旧版快照 JSON 和工作目录 ZIP，不再要求用户先手动选择类型。
- **工作目录备份覆盖配置、记忆与会话沉淀**：新增工作目录备份/恢复链路，聚焦 `/root/.openclaw` 下的 `openclaw.json`、`.env`、`memory`、`agents`、`skills`、`config`、`extensions` 等核心数据，便于迁移历史配置、恢复记忆和保留会话上下文。
- **工作目录恢复增加安全边界**：导入工作目录备份前会先停止网关，只允许恢复白名单路径，并校验 ZIP 标识、内部条目和路径边界，避免无边界覆盖整个 rootfs 或误导入普通压缩包带来的状态损坏。
- **安装向导同步支持新备份导入**：首次安装完成后的导入入口也已切换到新备份识别逻辑，可直接恢复配置文件、旧快照或工作目录备份。
- **正式发布元数据同步到 `v1.9.9`**：应用版本、CLI 版本、README、发布目录与中文/英文说明同步更新到 `v1.9.9`，Android 构建号递增到 `44`，用于后续正式打包发布。

## v1.9.8 - 离线引导资源、真实安装进度与网关状态同步优化
### 关键改动

- **初始化支持离线 RootFS / Node.js 24 优先复用**：安装流程现在会优先使用 APK 内置或本地缓存的 `ubuntu-base-24.04.3-base-arm64.tar.gz` 与 `node-v24.14.1-linux-arm64.tar.xz`，只有本地资源不存在或解压失败时才回退到在线下载，减少重复初始化时的等待和流量消耗。
- **安装过程补齐实时速度、预计时间与滚动日志**：安装向导和首页“安装所选版本”现在都会展示更真实的下载大小、当前速度、ETA 与细粒度状态文案，并把基础包安装、npm 安装等实时日志以小字详情持续滚动显示，减少“进度条像假的”与“长时间不知道在做什么”的体验问题。
- **APT 镜像与 OpenClaw 安装链路优化**：Ubuntu 基础包安装前会自动探测更快的镜像源；OpenClaw 版本安装改为优先下载 npm tarball 到本地缓存，并细化到依赖安装、bin wrapper 创建、版本校验等阶段，同时支持复用已安装运行时，降低网络抖动导致的重复工作。
- **网关首页状态绑定与配置生效时机更稳定**：首页控制台地址会优先从配置文件同步并更快刷新；健康检查与状态切换更及时；保存模型或通道配置后改为优先走热重载/状态同步，避免重复 stop/start 带来的错位日志和状态闪烁。
- **设置布局与正式发布元数据同步**：设置页把“维护”区域移动到“系统信息”上方；应用内安装状态提示补齐多语言本地化；Android 正式包名恢复为 `com.junwan666.openclawzh`，应用版本、CLI 版本、README 与发布目录统一同步到 `v1.9.8`，Android 构建号递增到 `43`。

## v1.9.7 - 版本安装保护、快照版本校验与网关鉴权稳定性修复

### 关键改动

- **安装所选版本增加保护**：首页“安装所选版本”新增二次确认弹窗；如果当前已安装的版本与所选版本一致，会直接提示“已是当前版本”并禁用重复安装入口，避免手滑误触后重复下载。
- **快照导出/导入携带版本信息**：快照导出文件名现在会自动拼接 App 版本与 OpenClaw 版本；导入时会先分析快照与当前环境的版本差异，如果缺少版本信息或版本不一致，会先弹出提醒再决定是否继续恢复。
- **网关 token 优先从配置文件读取**：新增 `GatewayAuthConfigService`，优先从 `openclaw.json` 与 `.env` 解析 `gateway.auth.token`，首页控制台地址与 Node 连接都会优先使用配置中的 token，不再过度依赖日志抓取或历史缓存 URL。
- **兼容日志降噪与状态同步优化**：过滤掉 `xai-auth bootstrap config fallback`、`boot-md skipped` 等低价值噪声日志，并将本地兼容模式、Bonjour 重试、模型定价超时等常见 Android 场景重写为更易理解的提示；网关状态同步也更保守，降低 Web UI 返回首页后误显示“已停止”的概率。
- **RootFS 时区与 cpolar DNS 兜底**：Ubuntu RootFS 启动/修复时会默认写入 `Asia/Shanghai` 时区；cpolar 初始化前会额外确保 `config/resolv.conf` 与 RootFS 内 `etc/resolv.conf` 都存在，减少因 DNS 文件缺失导致的启动失败。
- **版本元数据同步到正式版 1.9.7**：应用内版本号、CLI 版本号、发布说明与发布目录统一更新到 `v1.9.7`，Android 构建号递增到 `40`。

## v1.9.6 - cpolar、消息平台初始化修复与网关状态同步

### 关键改动

- **新增 cpolar 可选组件**：在“可选组件”页面加入 cpolar，一站式提供安装、卸载、启动、停止、状态显示、Web 面板入口，以及安装过程中的实时日志滚动输出，方便直接在应用内完成穿透服务准备。
- **QQ / 微信接入初始化修复**：补齐 PRoot 原生运行时兜底逻辑，启动消息平台相关命令前会先准备 `libproot.so`、loader 与 DNS 配置；当部分设备未正确挂载原生库目录时，也能从 APK 中回退提取，修复插件初始化阶段的 `Native runtime binary is missing: libproot.so` 问题。
- **首页控制台地址与运行状态更稳定**：Dashboard URL 解析现在会自动清理误拼接到 token 后面的 `copy`、`copied`、`GatewayWS` 等噪声后缀；从 Web 控制台返回首页后会主动重新同步网关状态，尽量避免“实际仍在运行但首页显示已停止”的错位情况。
- **OpenClaw 版本切换增加进度百分比**：首页切换 OpenClaw 版本时，安装进度条旁会实时显示百分比，长时间安装时反馈更直观。
- **关键配置支持自动应用**：修改模型提供商、消息平台等关键配置后，如果网关当前正在运行，应用会自动重启网关以应用新配置，并在日志中明确记录应用过程；若网关未运行，则会提示下次启动生效。
- **版本元数据同步到正式版 1.9.6**：应用内版本号、CLI 版本号、发布产物命名与本次发布目录统一收口到 `v1.9.6`，并将 Android 构建号递增到 `39`，便于从测试包平滑覆盖安装。

## v1.9.5 - 快照导出选位置与智谱 AI 适配

### 关键改动

- **快照导出改为系统保存面板**：设置页导出快照时改为直接调用 Android 系统保存面板，可自行选择保存位置与文件名，不再把备份固定写入应用私有目录。
- **原生桥接补齐快照写入链路**：Android 原生侧新增快照写入能力，导出完成后会返回真实保存的文件名，便于确认备份位置与结果。
- **新增独立的智谱 AI 提供商**：AI 提供商列表新增 `智谱 AI`，内置官方基础地址 `https://open.bigmodel.cn/api/paas/v4` 与常用 `GLM` 模型预设。
- **自定义提供商适配智谱兼容模式**：新增 `智谱 AI Compatible` 兼容模式；当基础地址为 `bigmodel.cn` 时，会优先按智谱规则测试和保存，不再错误补成 `/v1`。
- **多语言文案与测试同步**：简中、繁中、英文、日文的智谱与快照相关提示文案同步更新，自定义提供商连接测试也补充了对应自动识别与地址归一化测试。

## v1.9.4 - 首页控制台 Token URL 双重保险

### 关键改动

- **首页控制台地址补全更稳**：修复部分用户在安装完成或网关重启后，首页控制台地址没有自动带上 `#token=` 的问题；现在会优先从日志提取 token URL。
- **主动探测补齐 token**：当日志里没有及时出现完整 token URL 时，应用会在网关健康后主动向控制台发起探测，请求补全首页地址中的 `#token=`。
- **token URL 解析兼容性增强**：不再只依赖 `localhost` / `127.0.0.1` 的固定格式，同时支持 query / fragment token 和部分响应体里的 token 信息。
- **启动时序优化**：启动网关时改为先订阅日志再拉起网关进程，减少因监听过晚导致首条控制台地址漏抓的问题。
- **Node 与 CLI 元数据同步**：统一 Node 侧读取网关 token 的解析逻辑，并修正 CLI 脚本中的版本号显示，避免版本元数据不一致。

## v1.9.3 - 应用内更新安装权限引导修复

### 关键改动

- **应用内更新安装链路修复**：修复更新包下载完成后直接跳回浏览器下载页的问题；现在会优先尝试调起 Android 系统安装器。
- **补齐未知来源安装权限引导**：当设备尚未允许 OpenClaw 安装未知应用时，更新流程会先打开系统授权页；授权返回后会继续尝试安装，不需要手动重新找安装包。
- **失败回退更准确**：只有真正无法在应用内继续安装时，才会回退到浏览器下载页，并展示更明确的错误提示。
- **多语言提示同步**：同步补充简中、繁中、英文、日文的安装权限提示文案，让不同语言界面的更新反馈保持一致。

## v1.9.2 - 首页更新提醒按钮与统一更新入口

### 关键改动

- **首页更新提醒更直观**：在首页左上角 `OpenClaw` 标题右侧新增轻量化的检查更新按钮，默认保持低存在感；当检测到新版本时，会切换为更明显的更新样式并附带红点提示。
- **静默刷新更新状态**：首页会在首次进入、应用回到前台，以及从设置等页面返回后静默刷新版本状态，减少必须手动进入设置页检查的步骤。
- **更新流程入口统一**：首页标题按钮和设置页“检查更新”现在共用同一套下载、安装和失败回退逻辑，体验更一致。

## v1.9.1 - QQ / 微信接入与应用内更新安装

### 关键改动

- **QQ 机器人接入**：新增 QQ 机器人接入页，进入页面后会自动检测并安装 `@tencent-connect/openclaw-qqbot@latest` 插件，可快捷打开腾讯 QQ Bot 接入页面；保存时会执行 `openclaw channels add --channel qqbot --token "<AppID>:<AppSecret>"` 完成绑定。
- **微信接入引导**：新增微信接入入口与独立绑定终端，可检测微信插件状态，并一键执行 `npx -y @tencent-weixin/openclaw-weixin-cli install`；终端中的二维码或登录链接可直接扫码、截图或复制后继续绑定。
- **应用内更新下载与安装**：检查更新会从 GitHub Release 读取全部安装包，自动识别当前机型并优先下载对应 APK；下载完成后会直接调起 Android 系统安装器。
- **失败自动回退到浏览器**：如果应用内下载或安装失败，会自动回退到浏览器打开对应 Release 下载页，避免更新链路卡死。
- **安装桥接能力补齐**：新增安装器调用链路、相关权限与 ABI 选择测试覆盖，提升应用内更新稳定性。

## v1.9.0 - 自定义兼容提供商、API 检测与安装引导权限修正

### 关键改动

- **自定义兼容提供商扩展**：新增独立的自定义提供商详情页，可保存多个预设，并支持 OpenAI Chat Completions、OpenAI Responses、Anthropic Messages、Google Generative AI 兼容模式与自动识别。
- **保存前自动检测 API**：自定义提供商新增“测试连接”与保存前自动检测；当 API 不可用时会展示失败原因，并由用户决定是否继续保存。
- **首页版本状态提示重构**：首页网关卡片的版本状态提示已改为“已选版本 + 是否可更新”的表达，减少“当前最新”带来的误导。
- **安装引导导入快照更克制**：安装引导完成页仍支持直接导入快照；但在安装引导场景恢复快照时，不再自动重新启用 Node，避免旧快照触发整套 Node 权限申请。
- **仓库发布元数据同步**：应用内 GitHub 链接、版本检查来源与 CLI 版本号统一对齐到本仓库的 1.9.0 发布链路。

## v1.8.9 - 可选 OpenClaw 版本、快照恢复与日志持久化

### 关键改动

- **OpenClaw 版本选择**：安装首页与首页网关卡片都可拉取已发布版本，默认选中最新版本，也可手动安装、重装、升级或降级指定版本。
- **版本安装链路增强**：版本选择会同步展示对应安装体积和 Node.js 要求；如内置 Node.js 版本不足，安装流程会先自动补齐再继续。
- **快照恢复更顺手**：快照导入改为 Android 文件选择器；安装完成页新增“导入快照”按钮，恢复已有配置更直接。
- **快照导出体验优化**：快照导出支持先手动输入文件名，再保存到设备目录。
- **网关日志持久化与轮转**：新增可选的网关日志持久化开关，写入 `/root/openclaw.log`，单文件超过 5 MB 自动轮转，最多保留 3 份历史日志。
- **首页信息密度优化**：首页网关卡片排版细节优化，当前模型、版本和更新信息更紧凑，移动端查看更清晰。

## v1.8.8 - 仪表盘增强、配置编辑器与 OpenClaw 更新链路

### 关键改动

- **首页快捷操作重构**：新增首页 OpenClaw 版本显示，并支持检查更新、显示最新版本和直接更新。
- **OpenClaw 更新链路打通**：更新流程会自动检测 npm 最新 `openclaw` 版本与 Node.js 版本要求，不满足时自动升级内置 Node.js 后再更新 OpenClaw。
- **配置文件编辑器**：新增“修改配置文件”页面，可直接编辑 `openclaw.json`，支持 JSON 校验、格式化、保存和语法高亮。
- **常用命令入口**：新增“常用命令”页面，内置常见 OpenClaw 命令，支持一键复制。
- **日志查看增强**：日志页面支持切换查看“网关日志”和“对话日志”；对话日志读取 `/root/.openclaw/agents/main/sessions/` 下最新的 `.jsonl` 文件。
- **网关状态控制更明确**：网关按钮新增“启动中 / 停止中”状态；停止时会主动清理残留进程，减少“已经在运行”的误判。
- **自定义提供商配置修复**：修复自定义提供商配置后可能因 `gateway.mode` 未设置而导致网关启动失败的问题。
- **安装向导与元数据优化**：安装向导显示 OpenClaw 预计安装大小，作者名统一为 `JunWan`。

## v1.8.7 - 自定义 OpenAI、飞书消息平台与日志优化

### 关键改动

- **自定义 OpenAI 兼容提供商**：新增“自定义 OpenAI 兼容”AI 提供商，可填写 API 基础地址、API Key 与自定义模型名，方便接入各类兼容 OpenAI API 的服务。
- **网关日志可读性优化**：移除 ANSI 颜色控制符，统一显示为更直观的 `YYYY-MM-DD HH:mm:ss` 时间格式，并收敛部分 PRoot 启动 warning。
- **首页快捷操作调整**：将“AI 提供商”放在首位，并新增“接入消息平台”入口。
- **飞书消息平台接入**：新增飞书（Feishu）消息平台配置页，按照官方 `channels.feishu` 结构写入，并支持自动迁移旧的错误 `channels.lark` 配置。
- **飞书插件启用更省心**：飞书插件启用后，可在网关启动阶段自动完成插件启用与配置修正，减少手动执行 `doctor --fix` 的成本。

## v1.8.6 - 安装进度、日志工具与发布脚本

### 关键改动

- **安装进度反馈增强**：安装向导中的 RootFS 解压、基础包安装、Node.js 处理和 OpenClaw 安装阶段现在会显示更平滑的步骤百分比，减少长时间看起来“卡住不动”的情况。
- **日志工具补齐**：日志页面新增“清空日志”按钮，并带确认弹窗；该操作只会清空应用内日志列表，不会删除磁盘上的日志文件。
- **节点 WebSocket 心跳修复**：改为底层 ping 帧，不再发送纯文本 `ping`，从而避免网关侧的 JSON 解析错误。
- **PRoot 标准输入输出绑定优化**：仅在 `/proc/self/fd/0/1/2` 实际可绑定时才进行绑定，减少部分设备上的启动 warning。
- **发布打包脚本**：新增 Python 发布构建脚本，可交互输入版本号和构建号，并自动将 APK / AAB 整理到 `release/v1.8.6/` 目录。

## v1.8.5 - 汉化整合与仓库初始化

### 关键改动

- **中文整合版初始化**：本版本基于上游 `mithun50/openclaw-termux`，整合 `TIANLI0/openclaw-termux` 的 `feature/translation` 分支并做中文维护。
- **文档重构**：完成中文主文档重构，新增英文文档并支持中英文切换。
- **i18n 整合**：纳入简中、繁中、日文等多语言相关改动。
- **版本同步**：统一版本为 `v1.8.5`，同步 Changelog 与项目版本元数据。
- **包名调整**：修改 Android 包名为 `com.junwan666.openclawzh`，避免与上游官方英文版冲突，可与官方版本并存安装。

---

## v1.8.4 - Serial, Log Timestamps & ADB Backup

### New Features

- **Serial over Bluetooth & USB (#21)**: Added a `serial` node capability with 5 commands: `list`, `connect`, `disconnect`, `write`, `read`. Supports USB serial devices via `usb_serial` and BLE devices via Nordic UART Service (`flutter_blue_plus`). Device IDs are prefixed with `usb:` or `ble:` for disambiguation.
- **Gateway Log Timestamps (#54)**: All gateway log messages, both Kotlin and Dart side, now include ISO 8601 UTC timestamps for easier debugging.
- **ADB Backup Support (#55)**: Added `android:allowBackup="true"` to `AndroidManifest`, so users can back up app data via `adb backup`.

### Enhancements

- **Check for Updates (#59)**: Added a new "Check for Updates" option in Settings > About. It queries the GitHub Releases API, compares semver versions, and shows an update dialog with a download link if a newer release is available.

### Bug Fixes

- **Node Capabilities Not Available to AI (#56)**: `_writeNodeAllowConfig()` could silently fail when proot/node was not ready, causing the gateway to start without `allowCommands`. Added a direct file I/O fallback to write `openclaw.json` on the Android filesystem, and fixed `node.capabilities` to send both `commands` and `caps` fields.

### Node Command Reference Update

| Capability | Commands |
|------------|----------|
| Serial | `serial.list`, `serial.connect`, `serial.disconnect`, `serial.write`, `serial.read` |

---

## v1.8.3 - Multi-Instance Guard

### Bug Fixes

- **Duplicate Gateway Processes (#48)**: Services now guard against re-entry when Android re-delivers `onStartCommand` via `START_STICKY`, preventing duplicate processes, leaked wakelocks, and repeated answers to connected apps.
- **Wakelock Leaks**: All 5 foreground services release any existing wakelock before acquiring a new one.
- **Orphan PTY Instances**: Terminal, onboarding, configure, and package install screens now kill the previous PTY before starting a new one on retry.
- **Notification ID Collisions**: `SetupService` and `ScreenCaptureService` no longer share notification IDs with other services.

---

## v1.8.2 - DNS Reliability, Screenshot Capture, Custom Models & Setup Detection

### Bug Fixes

- **Setup State Detection (#44)**: `openclawx onboard` no longer says setup is incomplete after a successful setup. Replaced a slow proot exec check with a fast filesystem check plus a longer-timeout fallback.
- **DNS / No Internet Inside Proot (#45)**: `resolv.conf` is now written to both `config/resolv.conf` and `rootfs/ubuntu/etc/resolv.conf` at every entry point: app start, every proot invocation, gateway start, SSH start, and terminal screens.
- **NVIDIA NIM Config Breaks Onboarding (#46)**: Provider config save now falls back to direct file write if the proot Node.js one-liner fails, for example due to DNS issues.

### New Features

- **Screenshot Capture**: Terminal and log screens now have a camera button to capture the current view as a PNG image saved to device storage.
- **Custom Model Support (#46)**: AI Providers now allow entering any custom model name, such as `kimi-k2.5`, through a "Custom..." option in the model dropdown.
- **Updated NVIDIA Models (#46)**: Added `meta/llama-3.3-70b-instruct` and `deepseek-ai/deepseek-r1` to NVIDIA NIM default models.

### Reliability

- **resolv.conf at Every Entry Point**: `MainActivity.configureFlutterEngine()` ensures directories and `resolv.conf` exist on every app launch. `ProcessManager.ensureResolvConf()` guarantees it before every proot invocation. Kotlin services and Dart screens also have independent fallbacks.
- **APK Update Resilience**: Directories and DNS config are recreated on engine init, so the app recovers automatically after an APK update clears `filesDir`.

---

## v1.8.0 - AI Providers, SSH Access, Ctrl Keys & Configure Menu

### New Features

- **AI Providers**: Added an "AI Providers" screen to configure API keys and select models for 7 providers: Anthropic, OpenAI, Google Gemini, OpenRouter, NVIDIA NIM, DeepSeek, and xAI. Writes configuration directly to `~/.openclaw/openclaw.json`.
- **SSH Remote Access**: Added an "SSH Access" screen to start or stop an SSH server (`sshd`) inside proot, set the root password, and view copyable `ssh` commands.
- **Configure Menu**: Added a "Configure" dashboard card that opens `openclaw configure` in a built-in terminal.
- **Clickable URLs**: Terminal and onboarding screens now detect tapped URLs and offer Open / Copy / Cancel actions.

### Bug Fixes

- **Ctrl Key with Soft Keyboard (#37)**: Ctrl and Alt modifier state from the toolbar now applies to soft keyboard input across terminal-related screens.
- **Ctrl+Arrow/Home/End/PgUp/PgDn (#38)**: Toolbar Ctrl modifier now sends correct escape sequences for arrow keys and navigation keys.
- **resolv.conf ENOENT after Update (#40)**: DNS resolution failures caused by missing `resolv.conf` are now handled on app launch, before every proot operation, and during gateway service init.

### Dashboard

- Added "AI Providers" and "SSH Access" quick action cards.

---

## v1.7.3 - DNS Fix, Snapshot & Version Sync

### Bug Fixes

- **DNS Breaks After a While (#34)**: `resolv.conf` is now written before every gateway start in both the Flutter layer and the Android foreground service, not just during initial setup.
- **Version Mismatch (#35)**: Synced version strings across `constants.dart`, `pubspec.yaml`, `package.json`, and `lib/index.js` so they all report `1.7.3`.

### New Features

- **Config Snapshot (#27)**: Added Export / Import Snapshot buttons under Settings > Maintenance. Export saves `openclaw.json` and app preferences to a JSON file, and Import restores them. A "Snapshot" quick action card was also added to the dashboard.
- **Storage Access**: Added Termux-style "Setup Storage" in Settings. Grants shared storage permission and bind-mounts `/sdcard` into proot, so files in `/sdcard/Download` and similar directories are accessible inside the Ubuntu environment.

---

## v1.7.2 - Setup Fix

### Bug Fixes

- **node-gyp Python Error**: Fixed `PlatformException(PROOT_ERROR)` during setup caused by npm's bundled `node-gyp` failing to find Python. The rootfs now installs `python3`, `make`, and `g++`.
- **tzdata Interactive Prompt**: Fixed setup hanging on continent or timezone selection by pre-configuring timezone to UTC before installing `python3`.
- **proot-compat Spawn Mock**: Removed `node-gyp` and `make` from the mocked side-effect command list since real build tools are now installed.

---

## v1.7.1 - Background Persistence & Camera Fix

> Requires Android 10+ (API 29)

### Node Background Persistence

- **Lifecycle-Aware Reconnection**: Handles both `resumed` and `paused` lifecycle states, and forces a connection health check on app resume since Dart timers freeze while backgrounded.
- **Foreground Service Verification**: Watchdog, resume handler, and pause handler all verify the Android foreground service is still alive and restart it if killed.
- **Stale Connection Recovery**: On app resume, detects stale WebSocket connections and forces a full reconnect instead of silently staying in a paired state.
- **Live Notification Status**: Foreground notification text updates in real time to reflect node state.

### Camera Fix

- **Immediate Camera Release**: Camera hardware is released immediately after each snap or clip using `try/finally`, preventing repeated capture errors.
- **Auto-Exposure Settle**: Added a 500 ms settle time before snap for proper auto-exposure and focus.
- **Flash Conflict Prevention**: Flash capability releases the camera when torch is turned off so later snap or clip operations do not conflict.
- **Stale Controller Recovery**: Flash capability detects errored or stale controllers and recreates them instead of failing silently.

---

## v1.7.0 - Clean Modern UI Redesign

> Requires Android 10+ (API 29)

### UI Overhaul

- **New Color System**: Replaced default Material 3 purple with a black-and-white palette plus red (`#DC2626`) accent, inspired by Linear and Vercel.
- **Inter Typography**: Added Google Fonts Inter across the app for a cleaner modern feel.
- **AppColors Class**: Centralized color constants for consistent theming.
- **Dark Mode**: Near-black backgrounds, subtle surfaces, and bordered cards.
- **Light Mode**: Clean white backgrounds and light bordered cards.

### Component Redesign

- **Zero-Elevation Cards**: Cards now use 1 px borders with 12 px radius instead of drop shadows.
- **Pill Status Badges**: Gateway and Node controls show icon-plus-label status badges instead of small dots.
- **Monochrome Dashboard**: Removed rainbow icon colors from quick action cards in favor of neutral muted tones.
- **Uppercase Section Headers**: Settings, Node, and Setup screens use letter-spaced muted headers.
- **Red Accent Buttons**: Primary actions use red filled buttons, while destructive and secondary actions use outlined styles.
- **Terminal Toolbar**: Aligned toolbar colors to the new palette and improved active modifier styling.

### Splash Screen

- **Fade-In Animation**: Added an 800 ms fade-in on launch.
- **App Icon Branding**: Uses `ic_launcher.png` instead of the generic cloud icon.
- **Inter Bold Wordmark**: "OpenClaw" now uses Inter weight 800 with letter spacing.

### Polish

- **Log Colors**: INFO lines use muted grey instead of red, WARN uses amber.
- **Installed Badges**: Package screens use a consistent green (`#22C55E`) for "Installed" badges.
- **Capability Icons**: Node screen capability icons use muted colors instead of primary red.
- **Input Focus**: Text fields highlight with a red border on focus.
- **Switches**: Red thumb when active, grey when inactive.
- **Progress Indicators**: All progress indicators use the red accent color.

### CI

- Removed OpenClaw Node app build from workflow and kept gateway-only CI.

---

## v1.6.1 - Node Capabilities & Background Resilience

> Requires Android 10+ (API 29)

### New Features

- **7 Node Capabilities (15 commands)**: Camera, Flash, Location, Screen, Sensor, Haptic, and Canvas are fully registered and exposed to the AI through the WebSocket node protocol.
- **Proactive Permission Requests**: Camera, location, and sensor permissions are requested up front when the node is enabled.
- **Battery Optimization Prompt**: The app can ask users to exempt it from battery restrictions when enabling the node.

### Background Resilience

- **WebSocket Keep-Alive**: Added a 30-second periodic ping to prevent idle timeout.
- **Connection Watchdog**: Added a 45-second timer to detect dropped connections and trigger reconnects.
- **Stale Connection Detection**: Forces reconnect if no data is received for 90 seconds or more.
- **App Lifecycle Handling**: Auto-reconnects node when the app returns to the foreground.
- **Exponential Backoff**: Reconnect attempts now use 350 ms to 8 s backoff to avoid flooding.

### Fixes

- **Gateway Config**: Patches `/root/.openclaw/openclaw.json` to clear `denyCommands` and set `allowCommands` for all 15 commands.
- **Location Timeout**: Added a 10-second time limit to GPS fix with fallback to the last known position.
- **Canvas Errors**: Returns honest `NOT_IMPLEMENTED` errors instead of fake success responses.
- **Node Display Name**: Renamed from "OpenClaw Termux" to "OpenClawX Node".

### Node Command Reference

| Capability | Commands |
|------------|----------|
| Camera | `camera.snap`, `camera.clip`, `camera.list` |
| Canvas | `canvas.navigate`, `canvas.eval`, `canvas.snapshot` |
| Flash | `flash.on`, `flash.off`, `flash.toggle`, `flash.status` |
| Location | `location.get` |
| Screen | `screen.record` |
| Sensor | `sensor.read`, `sensor.list` |
| Haptic | `haptic.vibrate` |

---

## v1.5.5

- Initial release with gateway management, terminal emulator, and basic node support.
