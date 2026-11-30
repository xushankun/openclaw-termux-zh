# 运行时环境依赖与版本策略

> 适用于 v4.0.0 起的轻量包（不内置运行环境）。

## 一、最小可用运行时清单

OpenClaw 要在 Android + PRoot 里跑起来，下面这些缺一不可。

### 1. 底座

| 组件                         | 版本                      | 来源                            |        体积 | 是否固定           |
| -------------------------- | ----------------------- | ----------------------------- | --------: | -------------- |
| Ubuntu base RootFS         | `24.04.3` (noble)       | 清华 / USTC / 官方 cdimage 镜像     | 29 MB（压缩） | **强固定**        |
| proot + libtalloc + loader | Termux 打包版              | 构建期取回，落 `jniLibs/libproot.so` |     ~2 MB | **强固定**（随 APK） |
| Node.js                    | `24.22.3` (LTS Krypton) | nodejs.org dist               | 29 MB（压缩） | **强固定**        |
| npm                        | `11.19.1`               | 随 Node 附带                     |         — | **强固定**        |

### 2. apt 系统包（首次初始化时装）

`ca-certificates git python3 make g++ curl wget`

| 包                          | 为什么必须                                       |
| -------------------------- | ------------------------------------------- |
| `ca-certificates`          | npm / git / 插件全部走 HTTPS，缺它直接 TLS 失败         |
| `curl`                     | npm 生命周期脚本、OpenClaw 健康检查、插件安装器都在调           |
| `git`                      | `openclaw plugins install` 支持 git 源；技能安装也依赖 |
| `python3` + `make` + `g++` | `node-gyp` 编译原生模块。缺这套，带原生依赖的插件会装不上          |
| `wget`                     | 部分第三方安装脚本只认 wget，保留成本极低                     |

安装后磁盘占用约 200 MB。

### 3. 应用本体

| 组件       | 版本           |                      体积 | 是否固定             |
| -------- | ------------ | ----------------------: | ---------------- |
| OpenClaw | `2026.11.12` | 291.6 MB（解包）/ 21,271 文件 | **固定默认值，允许用户切换** |

### 4. 可选插件（按需安装，不装不影响主流程）

| 插件     | 包名                                    | 版本      | 说明                           |
| ------ | ------------------------------------- | ------- | ---------------------------- |
| QQ Bot | `@tencent-connect/openclaw-qqbot`     | `2.0.4` | 需要 QQ 开放平台 AppID / AppSecret |
| 微信     | `@tencent-weixin/openclaw-weixin-cli` | `2.1.4` | 通过 CLI 安装器接入                 |

### 首次安装的实际开销

- 下载流量：约 **170 MB**（RootFS 29 + Node 29 + OpenClaw tarball 约 110）
- 磁盘占用：约 **0.6 GB**（含 apt 包与解包）
- 峰值空间：**建议预留 1.5 GB**（下载归档 + 解包过程会同时存在）
- 耗时：Wi-Fi 下约 5–10 分钟，取决于 apt 源与 npm 源速度

---

## 二、要不要固定版本：分三层处理

**结论：底座强固定，OpenClaw 固定默认值但可切换，插件固定。**

| 层                           | 策略                | 理由                                                                                              |
| --------------------------- | ----------------- | ----------------------------------------------------------------------------------------------- |
| Ubuntu / Node / npm / apt 包 | **强固定**，不给用户改     | PRoot + Bionic Bypass 是"只在这套组合上验证过"的。换 Node 大版本会改 ABI 与二进制路径，换 Ubuntu 版本会改 apt 源与 glibc，出问题极难定位 |
| OpenClaw                    | **固定默认版本**，保留手动切换 | 这是产品功能（版本管理页）。但默认值必须跟 npm `latest` 对齐，否则出现"装了最新版却被标成历史版本"的问题                                    |
| 第三方插件                       | **固定到具体版本**       | 插件与 Gateway 协议、渠道 API 强耦合，`@latest` 会在用户无感知时引入不兼容                                               |

`qqbot` 原本写的是 `@latest`，已改为 `2.0.4`；微信安装器改为 `@2.1.4`。要升级时改 `message_platform_config_service.dart` 里两个常量即可。

---

## 三、要不要内置运行时：不建议

先把体积算清楚：

| 方案                |         APK 体积 | 首次联网                 | 备注                 |
| ----------------- | -------------: | -------------------- | ------------------ |
| **不内置（当前）**       | **13.4 MB（实测）** | 约 170 MB             | 首次 5–10 分钟         |
| 只内置 RootFS + Node |       约 200 MB | 仍需下 OpenClaw（110 MB） | 只省几分钟，APK 涨 6 倍    |
| 内置全部              |      约 330 MB+ | 可离线                  | OpenClaw 每升版都要重发整包 |

关键点是：**OpenClaw 本体 292 MB，占了运行时的大头，而且它迭代最快。** 只要它还在包外，内置底座就省不掉联网这一步，只是把 5–10 分钟压到 2–3 分钟，代价是安装包从 13.4 MB 变成 200 MB。

所以当前选择是：**全不内置，只保留必须随包的原生件（proot）**，把"离线可用"留给用户自备本地压缩包（设置页已支持填写本地 RootFS / 预构建包路径）。

如果以后确实要做离线版，正确做法是单独出一个 `-offline` 变体，而不是让所有用户背着 300 MB。

---

## 四、版本升级 SOP

升运行时版本时，按顺序改这几处，缺一处就会不一致：

| 位置                                                    | 内容                                                               |
| ----------------------------------------------------- | ---------------------------------------------------------------- |
| `flutter_app/lib/constants.dart`                      | `nodeVersion`                                                    |
| `flutter_app/lib/models/openclaw_version_policy.dart` | `stableVersion` / `knownLatestVersion` / `stableNodeRequirement` |
| `scripts/build-prebuilt-rootfs.sh`                    | `NODE_VERSION` / `OPENCLAW_VERSION` 默认值                          |
| `flutter_app/pubspec.yaml`                            | 应用自身版本                                                           |

改完必须核对三件事：

1. 新版本 OpenClaw 的 `engines.node` 是否覆盖当前 Node 版本（`npm view openclaw@<ver> engines`）。
2. 网关协议 `minProtocol` / `maxProtocol` 是否仍在 `gateway_protocol.dart` 的 `compatible` 区间内。
3. `stableNodeRequirement` 是否与 npm 上真实 `engines` 完全一致——这个值参与"能否安装"的判定，写错会导致版本列表整片被标成不支持。
