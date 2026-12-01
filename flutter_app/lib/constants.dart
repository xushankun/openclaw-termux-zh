class AppConstants {
  static const String appName = 'OpenClaw';
  static const String version = '4.0.4';
  static const String packageName = 'com.junwan666.openclawzh';

  /// Matches ANSI escape sequences (e.g. color codes in terminal output).
  static final ansiEscape = RegExp(r'\x1b\[[0-9;]*[a-zA-Z]');

  static const String authorName = 'JunWan';
  static const String authorEmail = 'susuya0712@gmail.com';
  static const String githubUrl =
      'https://github.com/xushankun/openclaw-termux-zh';
  static const String license = 'MIT';

  /// 检查 App 自身更新的数据源。
  ///
  /// 必须指向本 fork 的 Release：上游 `JunWan666/openclaw-termux-zh` 的版本
  /// 号与本仓库不同步，且上游包用的是官方 release 签名，与本 fork 的签名
  /// 冲突，下载下来也装不上。
  static const String githubApiLatestRelease =
      'https://api.github.com/repos/xushankun/openclaw-termux-zh/releases/latest';

  // NextGenX
  static const String orgName = 'NextGenX';
  static const String orgEmail = 'susuya0712@gmail.com';
  static const String instagramUrl =
      'https://www.instagram.com/nexgenxplorer_nxg';
  static const String youtubeUrl =
      'https://youtube.com/@nexgenxplorer?si=UG-wBC8UIyeT4bbw';
  static const String playStoreUrl =
      'https://play.google.com/store/apps/dev?id=8262374975871504599';

  /// v4 固定使用的 OpenClaw 版本。
  ///
  /// 2026.11.12 在 PRoot 环境下会把 state 迁移做坏（`doctor --fix` 永不收敛、
  /// 网关反复在 state 准入上自锁），实测 2026.11.11 可稳定运行，因此安装器
  /// 不再跟随 npm 的 latest，而是钉在这个版本上。
  static const String pinnedOpenClawVersion = '2026.11.11';

  static const String openClawPackageName = 'openclaw';

  /// npm 安装必须显式放行这几个包的 postinstall 脚本，否则原生依赖
  /// （esbuild、protobufjs、@google/genai）不会被正确构建，装完也起不来。
  static const String openClawNpmScriptAllowlist =
      '@google/genai,esbuild,protobufjs,openclaw';

  /// npm 的 `--prefix`。与 Node 官方 tarball 的安装位置保持一致，
  /// 避免 `openclaw` 落在 /usr/bin 之外导致 PATH 找不到。
  static const String npmGlobalPrefix = '/usr/local';

  static const String npmRegistryPrimary = 'https://registry.npmmirror.com';
  static const String npmRegistryFallback = 'https://registry.npmjs.org';

  /// qqbot 插件必须带 `npm:` 前缀安装：默认源 ClawHub 上没有这个包，
  /// 直接写包名会 `Package not found`。
  static const String qqbotPluginPackage =
      '@tencent-connect/openclaw-qqbot@2.0.4';
  static const String qqbotPluginNpmSpecifier =
      'npm:@tencent-connect/openclaw-qqbot@2.0.4';
  static const String qqbotPluginEntryId = 'openclaw-qqbot';

  /// qqbot 插件 schema 要求 `allowFrom` 非空，且不接受普通占位串。
  /// 这是唯一被识别为「免审批」的哨兵值。
  static const String qqbotApprovalDisabledSentinel =
      'openclaw:approval-disabled';

  /// 内置默认配置模板（模型 + qqbot + gateway 节点命令白名单）。
  /// 仓库里只提交 `openclaw-default.example.json`，真实密钥文件在
  /// .gitignore 中，由本地构建时生成。
  static const String defaultConfigAsset =
      'assets/defaults/openclaw-default.json';
  static const String defaultConfigExampleAsset =
      'assets/defaults/openclaw-default.example.json';

  /// PRoot 下 `openclaw doctor --fix` 会卡在 state 迁移上直到超时，
  /// 因此安装流程默认跳过它，只做 `--lint` 与手动改键。
  static const bool enableProotDoctorFix = false;

  static const String gatewayHost = '127.0.0.1';
  static const int gatewayPort = 18789;

  /// 共存包（applicationId 带 `.v4` 后缀）的默认网关端口。
  ///
  /// 两个包的默认端口如果都是 18789，同机只能启动一个网关，用户装完
  /// side 版第一件事就是解端口冲突。side 版默认占 19089，开箱即用。
  static const int sideGatewayPort = 19089;

  /// 正式包的 applicationId。任何带后缀的包都算共存包。
  static const String officialAppId = 'com.junwan666.openclawzh';

  /// applicationId 后缀：命中说明当前是 side 版。
  static const String sideBuildAppIdSuffix = '.v4';

  static const String gatewayUrl = 'http://$gatewayHost:$gatewayPort';

  static const String ubuntuRootfsUrl =
      'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.3-base-';
  static const String ubuntuCodename = 'noble';
  static const String bundledBootstrapAssetDir = 'assets/bootstrap';
  static const String rootfsArm64 = '${ubuntuRootfsUrl}arm64.tar.gz';
  static const String rootfsArmhf = '${ubuntuRootfsUrl}armhf.tar.gz';
  static const String rootfsAmd64 = '${ubuntuRootfsUrl}amd64.tar.gz';
  static const String prebuiltRootfsPrefix = 'openclaw-rootfs-$ubuntuCodename';

  // Node.js 二进制包由 Flutter 直接下载、由 Java 解压，
  // 绕开在 proot 内不可用的 curl/gpg/NodeSource 流程。
  static const String nodeVersion = '24.22.3';
  // 32 位 armv7 无法运行 OpenClaw 2026.11（要求 Node >= 24.16），
  // 仅保留给 2026.7.1 及更早版本使用。
  static const String nodeArmv7Version = '22.23.5';
  static const String openClawEstimatedSize = '~95 MB';
  static const String nodeBaseUrl =
      'https://nodejs.org/dist/v$nodeVersion/node-v$nodeVersion-linux-';
  static const String basicResourceReleaseBaseUrl =
      'https://github.com/JunWan666/openclaw-termux-zh/releases/download/basic-resource';
  static const String basicResourcePrebuiltRootfsArm64 =
      '$basicResourceReleaseBaseUrl/openclaw-rootfs-$ubuntuCodename-arm64.tar.gz';
  static const String basicResourceUbuntuRootfsArm64 =
      '$basicResourceReleaseBaseUrl/ubuntu-base-24.04.3-base-arm64.tar.gz';
  // GitHub basic-resource 里只归档过 24.18.1 的 tarball，跟随 nodeVersion
  // 拼接会产生 404，因此这里直接指向 nodejs.org 官方源（与运行时安装同源）。
  static const String basicResourceNodeArm64 = '${nodeBaseUrl}arm64.tar.xz';

  static bool isArmv7Arch(String arch) {
    final normalized = arch.trim().toLowerCase();
    return normalized == 'arm' ||
        normalized == 'armv7l' ||
        normalized == 'armeabi-v7a' ||
        normalized == 'armhf';
  }

  static String getNodeVersionForArch(String arch) {
    if (isArmv7Arch(arch)) {
      return nodeArmv7Version;
    }
    return nodeVersion;
  }

  static String getNodeTarballUrl(String arch) {
    return getNodeTarballUrlForVersion(arch, getNodeVersionForArch(arch));
  }

  static String getNodeTarballUrlForVersion(String arch, String version) {
    final nodeBaseUrl =
        'https://nodejs.org/dist/v$version/node-v$version-linux-';

    switch (arch) {
      case 'aarch64':
        return '${nodeBaseUrl}arm64.tar.xz';
      case 'arm':
        return '${nodeBaseUrl}armv7l.tar.xz';
      case 'x86_64':
        return '${nodeBaseUrl}x64.tar.xz';
      default:
        return '${nodeBaseUrl}arm64.tar.xz';
    }
  }

  static String bundledBootstrapAssetPathForUrl(String url) {
    final uri = Uri.parse(url);
    final fileName = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    return '$bundledBootstrapAssetDir/$fileName';
  }

  static String ubuntuRootfsArchiveArch(String arch) {
    final normalized = arch.trim().toLowerCase();
    if (normalized == 'aarch64' ||
        normalized == 'arm64' ||
        normalized == 'arm64-v8a') {
      return 'arm64';
    }
    if (isArmv7Arch(normalized)) {
      return 'armhf';
    }
    if (normalized == 'x86_64' || normalized == 'amd64') {
      return 'amd64';
    }
    return 'arm64';
  }

  static String prebuiltRootfsAssetPathForArch(String arch) {
    final rootfsArch = ubuntuRootfsArchiveArch(arch);
    return '$bundledBootstrapAssetDir/$prebuiltRootfsPrefix-$rootfsArch.tar.gz';
  }

  static bool isUbuntuPortsArch(String arch) {
    switch (arch) {
      case 'aarch64':
      case 'arm':
        return true;
      default:
        return false;
    }
  }

  static List<String> ubuntuMirrorCandidates(String arch) {
    final isPorts = isUbuntuPortsArch(arch);
    final paths = isPorts
        ? <String>[
            'http://mirrors.tuna.tsinghua.edu.cn/ubuntu-ports',
            'http://mirrors.ustc.edu.cn/ubuntu-ports',
            'http://mirrors.aliyun.com/ubuntu-ports',
            'http://ports.ubuntu.com/ubuntu-ports',
          ]
        : <String>[
            'http://mirrors.tuna.tsinghua.edu.cn/ubuntu',
            'http://mirrors.ustc.edu.cn/ubuntu',
            'http://mirrors.aliyun.com/ubuntu',
            'http://archive.ubuntu.com/ubuntu',
          ];
    return paths;
  }

  static String buildUbuntuSourcesList(String baseUrl) {
    final suites = <String>[
      ubuntuCodename,
      '$ubuntuCodename-updates',
      '$ubuntuCodename-backports',
      '$ubuntuCodename-security',
    ];
    final buffer = StringBuffer();
    for (final suite in suites) {
      buffer.writeln(
        'deb $baseUrl $suite main restricted universe multiverse',
      );
    }
    return buffer.toString();
  }

  static const int healthCheckIntervalMs = 5000;
  static const int maxAutoRestarts = 5;

  // Node constants
  static const int wsReconnectBaseMs = 350;
  static const double wsReconnectMultiplier = 1.7;
  static const int wsReconnectCapMs = 8000;
  static const String nodeRole = 'node';
  static const int pairingTimeoutMs = 300000;

  static const String channelName = 'com.junwan666.openclawzh/native';
  static const String eventChannelName =
      'com.junwan666.openclawzh/gateway_logs';
  static const String setupLogEventChannelName =
      'com.junwan666.openclawzh/setup_logs';

  static String getRootfsUrl(String arch) {
    switch (arch) {
      case 'aarch64':
        return rootfsArm64;
      case 'arm':
        return rootfsArmhf;
      case 'x86_64':
        return rootfsAmd64;
      default:
        return rootfsArm64;
    }
  }

  static List<String> getRootfsDownloadCandidates(String arch) {
    final archiveArch = ubuntuRootfsArchiveArch(arch);
    final fileName = 'ubuntu-base-24.04.3-base-$archiveArch.tar.gz';
    return <String>[
      getRootfsUrl(arch),
      'https://mirrors.tuna.tsinghua.edu.cn/ubuntu-cdimage/ubuntu-base/releases/24.04/release/$fileName',
      'https://mirrors.ustc.edu.cn/ubuntu-cdimage/ubuntu-base/releases/24.04/release/$fileName',
      'http://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/$fileName',
    ];
  }
}
