# OpenClaw Chinese Integration Edition (openclaw-termux-zh)

[简体中文](../README.md) | [English](README_en.md)

> A Chinese-focused community integration build of OpenClaw for Android.
>
> This fork: `xushankun/openclaw-termux-zh` (no longer a GitHub fork; released independently).
>
> Built on:
> - Upstream Android integration: [`mithun50/openclaw-termux`](https://github.com/mithun50/openclaw-termux)
> - Translation base branch: [`TIANLI0/openclaw-termux` (`feature/translation`)](https://github.com/TIANLI0/openclaw-termux/tree/feature/translation)
> - Core project: [`openclaw/openclaw`](https://github.com/openclaw/openclaw)

## Current Version

- Version: `v4.1.2` (build 90; ARM64 APK versionCode 2090)
- Change log: [CHANGELOG.md](../CHANGELOG.md)
- Releases page: <https://github.com/xushankun/openclaw-termux-zh/releases>

> **v4.1.2 fixes release signing.** CI previously signed every build with a throwaway debug keystore generated on the runner, so no build could overwrite another. Starting with this version the certificate is stable, in-place upgrades keep all data, and the workflow fails the build if the APK certificate does not match the expected fingerprint.
>
> **v4.1.1 supersedes v3.** The application ID is back to `com.junwan666.openclawzh`, sharing the same data slot as v3. The label is `OpenClaw` and the Gateway port is back to `18789`. There is no side-by-side build any more.
>
> The runtime archive is Ubuntu 24.04.3 + Node.js `24.22.3` + npm `11.19.1` + OpenClaw `2026.11.11`. **CI publishes the lightweight package**; the bundled (offline) package is only produced by local builds. See "Bundled Runtime vs Lightweight Package" below. The default config (`assets/defaults/openclaw-default.json`) ships the provider list, primary model, and QQ Bot credentials.

## In-App Updates

The version badge in the top-right corner of the dashboard is the update entry point: tapping it queries this fork's `releases/latest`, offers the download when a newer version exists, and hands the APK to the system installer. The settings page has an equivalent "Check for updates" action.

The update source is pinned to this fork (`AppConstants.githubApiLatestRelease`) rather than upstream, because upstream releases use a different signing key and cannot be installed over these builds. Because upgrades reuse the same certificate, configuration, sessions, and runtime are preserved.

## Data Retention Boundaries

There are four kinds of "update", and each preserves a **different** set of data. Do not generalize from one to another:

| Operation | Data under `/root/.openclaw` | Rest of the rootfs |
|---|---|---|
| **Install over an existing build** (same signature, includes in-app updates) | Fully preserved | Fully preserved |
| **Switch OpenClaw version** (upgrade/downgrade) | The 15 paths below | Untouched |
| **Re-run setup** (settings entry, rebuilds rootfs) | The 15 paths below | **Lost**, replaced by the new archive |
| **Import a workspace backup** | **The 15 paths are wiped first**, then extracted | Untouched |

Three things that are easy to get wrong:

- **Re-running setup does not wipe your configuration.** `preserveExistingWorkspace()` copies the 15 paths into the new rootfs, so the "Re-run setup" entry is a safe way to repair a broken environment. Anything outside `.openclaw` does go back to factory state, though — `/root/.ssh`, extra apt packages, and modified `/etc` files will not survive.
- **Importing a backup replaces, it does not merge.** The 15 paths are deleted before extraction, so directories absent from the backup will also be absent afterwards. Export a current backup first. The good news: the archive passes structure and path-safety validation before anything is deleted, so a malformed backup cannot destroy data.
- **Version switches are transactional.** The transaction manifest is written to disk before the first destructive move, so an interrupted upgrade is rolled back automatically on the next launch instead of being left half-installed.

<details>
<summary>The 15 protected paths (one shared definition used by all four code paths)</summary>

`.env`, `openclaw.json`, `data`, `memory`, `skills`, `config`, `extensions`, `agents`, `state`, `devices`, `nodes`, `identity`, `workspace`, `canvas`, `skill-workshop`

</details>

Source of truth: `workspaceBackupRelativePaths` in `BootstrapManager.kt`.

## What's New In v4.1.2

- **Stable release signing**: CI signs with a fixed release key and verifies the certificate fingerprint after building, so builds can overwrite each other in place and keep all data.
- **Auto-start gating**: the "auto-start gateway" switch still defaults to off; once enabled, it only starts when a usable configuration exists (a provider with a non-empty API key, or a configured messaging channel).
- **Stricter CI checks**: the tag, `pubspec.yaml`, and `AppConstants.version` must agree; the build number must be ≥ 90; a certificate mismatch fails the build immediately.

## What's New In v4.0.0

- **Lightweight package**: the APK no longer bundles Ubuntu RootFS, Node.js, or OpenClaw. They are downloaded during first-time setup, and the APK drops from the 331 MB range to **13.4 MB** (measured).
- **Local models removed**: llama.cpp installation, GGUF model management, and the local chat UI are gone.
- **Languages reduced to Simplified Chinese and English**; Simplified Chinese is the default.
- **AI provider presets reduced** to DeepSeek, Xiaomi MiMo, and a custom OpenAI-compatible endpoint. Existing configurations for other providers still load.
- **Legacy Node CLI removed**: the `openclawx` npm command is no longer published.

The runtime shipped with later versions is Node.js `24.22.3`, npm `11.19.1`, OpenClaw `2026.11.11`; plugin versions are pinned to QQ Bot `@tencent-connect/openclaw-qqbot@2.0.4` and Weixin installer `@2.1.4`.

See [runtime dependencies](../docs/runtime-dependencies.zh.md) for the full runtime manifest and version-pinning policy (Chinese).

## Download

| File | Target Device | Size | Download |
|---|---|---:|---|
| `OpenClaw-v4.1.2-arm64-v8a.apk` | Android 10+ ARM64 devices | ~14 MB | See Releases |

> Starting with v4.1.1 only the **official build** is published (application ID `com.junwan666.openclawzh`). It takes over the v3 data slot, so it **cannot coexist with v3**.
>
> **Signing**: releases from v4.1.2 onward use a stable release key, so they can overwrite each other in place and keep all data. Official-signed v3 and the v4.1.1-and-earlier builds each had a different certificate, so upgrading from them still requires an uninstall (which clears app data — export a backup first).
>
> For side-by-side debugging, uncomment `appIdSuffix=.v4` in `flutter_app/android/gradle.properties` and build locally; CI asserts the switch stays empty.

## Quick Start

### Option A: APK

1. Download `OpenClaw-v4.1.2-arm64-v8a.apk` from Releases.
2. Install it and complete the first-time setup. **A network connection and about 1.5 GB of free space are required.**
3. To carry data over: in-place install works when the certificate matches; otherwise export a backup, uninstall, reinstall, then import it.
4. Start the Gateway and open the address shown on the dashboard.

> Already on v4.1.2 or later? Tap the version badge on the dashboard to check for updates, download, and install in place.

### Option B: Build From Source

Toolchain: Flutter `3.44.7`, JDK 17+, Gradle `8.14`, AGP `8.11.1`, Kotlin `2.2.20`.
(Flutter 3.50+ requires Gradle ≥ 9.3.1; this project has not migrated yet, so do not upgrade Flutter alone.)

```bash
git clone https://github.com/xushankun/openclaw-termux-zh.git
cd openclaw-termux-zh
bash scripts/fetch-proot-binaries.sh
python scripts/build_release.py --version 4.1.2 --build-number 90 --non-interactive
```

The release script produces an ARM64 APK only. Builds from a fresh clone are **lightweight packages**: the runtime is downloaded on first launch.
Release builds run R8 obfuscation and resource shrinking; the rules live in `flutter_app/android/app/proguard-rules.pro`.

### Bundled Runtime vs Lightweight Package

The same code produces two variants, differing only in whether `flutter_app/assets/runtime/` holds an archive:

| | Lightweight (CI default) | Offline / bundled (local only) |
|---|---|---|
| First launch | Downloads rootfs + Node.js + OpenClaw | Extracts the bundled archive, no network |
| Size | ~14 MB | ~370 MB (352 MB runtime archive + app shell) |
| Archive | none | `flutter_app/assets/runtime/openclaw-runtime-*.tar.gz` + `runtime-manifest.json` |

The archive in `assets/runtime/` is excluded by `.gitignore`, so CI never sees it and always produces the lightweight package. The directory itself is kept via `.gitkeep` because `pubspec.yaml` declares `assets/runtime/`; a missing directory makes `flutter build` fail outright.

`BundledRuntimeService.hasBundledRuntime()` probes for `runtime-manifest.json` and picks the path automatically, so both variants stay consistent.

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

## Release Signing

CI requires four signing secrets; tag builds fail without them: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`.

The keystore itself, plus recovery instructions, is backed up in a **private** repository:

```
git@github.com:xushankun/openclaw-termux-zh-secrets.git
```

- Certificate SHA-256: `67c1659b350347df3743e770754e68171d2daf2d6b0bc9597953aca1aa19efd3`
- That value is checked as `EXPECTED_CERT_SHA256` in `.github/workflows/flutter-build.yml`; update it whenever the key changes.

> Losing this keystore means no future build can overwrite an installed release — users would have to uninstall and lose their data. It evolved from a local `~/.android/debug.keystore`, which is regenerated per machine and will not come back on a reinstall.
>
> The key is deliberately kept out of the public repository: anyone holding it could sign an APK that overwrites an installed device and inherits its data directory (model keys, QQ credentials, sessions).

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
