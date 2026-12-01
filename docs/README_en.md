# OpenClaw Chinese Integration Edition (openclaw-termux-zh)

[简体中文](../README.md) | [English](README_en.md)

> A Chinese-focused community integration build of OpenClaw for Android.
>
> Built on:
> - Upstream Android integration: [`mithun50/openclaw-termux`](https://github.com/mithun50/openclaw-termux)
> - Translation base branch: [`TIANLI0/openclaw-termux` (`feature/translation`)](https://github.com/TIANLI0/openclaw-termux/tree/feature/translation)
> - Core project: [`openclaw/openclaw`](https://github.com/openclaw/openclaw)

## Current Version

- Version: `v4.1.1` (build 89; ARM64 APK versionCode 2089)
- Change log: [CHANGELOG.md](../CHANGELOG.md)
- Releases page: <https://github.com/JunWan666/openclaw-termux-zh/releases>

> **v4.1.1 supersedes v3.** The application ID is back to `com.junwan666.openclawzh`, sharing the same data slot as v3. The label is `OpenClaw` and the Gateway port is back to `18789`. There is no side-by-side build any more.
>
> The bundled runtime is Ubuntu 24.04.3 + Node.js `24.22.3` + npm `11.19.1` + OpenClaw `2026.11.11`, so the first-time setup works offline. The default config (`assets/defaults/openclaw-default.json`) ships the provider list, primary model, and QQ Bot credentials.

## What's New In v4.0.1

- **Lightweight package**: the APK no longer bundles Ubuntu RootFS, Node.js, or OpenClaw. They are downloaded during first-time setup, and the APK drops from ~331 MB to roughly 30 MB.
- **Runtime upgrade**: Node.js `24.22.3`, npm `11.19.1`, OpenClaw `2026.11.11`.
- **Local models removed**: llama.cpp installation, GGUF model management, and the local chat UI are gone.
- **Languages reduced to Simplified Chinese and English**; Simplified Chinese is the default.
- **AI provider presets reduced** to DeepSeek, Xiaomi MiMo, and a custom OpenAI-compatible endpoint. Existing configurations for other providers still load.
- **Plugin versions pinned**: QQ Bot `@tencent-connect/openclaw-qqbot@2.0.4`, Weixin installer `@2.1.4`.
- **Legacy Node CLI removed**: the `openclawx` npm command is no longer published.

See [runtime dependencies](../docs/runtime-dependencies.zh.md) for the full runtime manifest and version-pinning policy (Chinese).

## Download

| File | Target Device | Size | Download |
|---|---|---:|---|
| `OpenClaw-v4.1.1-arm64-v8a.apk` | Android 10+ ARM64 devices | ~380 MB | See Releases |

> Starting with v4.1.1 only the **official build** is published (application ID `com.junwan666.openclawzh`). It takes over the v3 data slot, so it **cannot coexist with v3**.
>
> **Signing**: fork builds have no release signing secrets and fall back to debug signing. If an official-signed v3 is installed, it cannot be upgraded in place — uninstall v3 first (which clears app data, so export a backup from v3 beforehand), then install v4.1.1.
>
> For side-by-side debugging, uncomment `appIdSuffix=.v4` in `flutter_app/android/gradle.properties` and build locally; CI asserts the switch stays empty.

## Quick Start

### Option A: APK

1. Export a backup from the previous version, then uninstall the old signed app.
2. Install the ARM64 build and complete the first-time setup. **A network connection and about 1.5 GB of free space are required.**
3. Import the old backup if needed, then start the Gateway.

### Option B: Build From Source

Toolchain: Flutter `3.44.7`, JDK 17+, Gradle `8.14`, AGP `8.11.1`, Kotlin `2.2.20`.
(Flutter 3.50+ requires Gradle ≥ 9.3.1; this project has not migrated yet, so do not upgrade Flutter alone.)

```bash
git clone https://github.com/JunWan666/openclaw-termux-zh.git
cd openclaw-termux-zh
bash scripts/fetch-proot-binaries.sh
python scripts/build_release.py --version 4.0.1 --build-number 84 --non-interactive
```

The release script produces an ARM64 APK only; the runtime is downloaded on first launch.
Release builds run R8 obfuscation and resource shrinking; the rules live in `flutter_app/android/app/proguard-rules.pro`.

#### Installing alongside an existing release

To try a new build without replacing the installed release, give it its own application id:

```bash
# 1. Uncomment `# appIdSuffix=.v4` in android/gradle.properties
# 2. Build normally
cd flutter_app
flutter build apk --release --split-per-abi --target-platform android-arm64
# 3. Re-comment the line afterwards to restore the normal package id
```

The result installs as `com.junwan666.openclawzh.v4` with the label `OpenClaw v4`. Its data directory, FileProvider authorities and notification channels are namespaced separately, so it neither replaces nor reads the existing install.

Keep in mind: the side-by-side build starts with empty data (the runtime is downloaded again). Both apps default to Gateway port `18789`; to run them at the same time, open **Settings → Gateway → Gateway port** in one of them, pick a port at least 120 away (derived ports use base+2 and base+4), and restart the gateway.

## Repository Structure

- `flutter_app/`: Flutter Android app and Kotlin native services
- `scripts/`: build and dependency scripts
- `docs/`: design notes and runtime documentation
- `release/`: release notes per version
- `CHANGELOG.md`: version history

## Disclaimer

This repository is a community-maintained Chinese integration variant and is not an official upstream release.

## License

MIT. See [LICENSE](../LICENSE).
