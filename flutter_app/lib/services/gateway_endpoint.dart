import '../constants.dart';
import 'native_bridge.dart';
import 'preferences_service.dart';

/// Resolves the loopback endpoint of the local OpenClaw gateway.
///
/// The port is user-configurable (Settings → 网关端口) because a second install,
/// or a second gateway instance on the same device, needs its own port. Every
/// caller that talks to the local gateway must go through this class instead of
/// hardcoding [AppConstants.gatewayPort].
class GatewayEndpoint {
  GatewayEndpoint._();

  static int _port = AppConstants.gatewayPort;

  /// 当前包是否为共存包（applicationId 带 `.v4`）。null 表示还没探测过。
  static bool? _isSideBuild;

  /// Port the local gateway is expected to listen on.
  static int get port => _port;

  /// Base URL without a trailing slash, e.g. `http://127.0.0.1:18789`.
  static String get url => 'http://${AppConstants.gatewayHost}:$_port';

  /// Base URI without a trailing slash.
  static Uri get baseUri => Uri.parse(url);

  /// Base URI with a trailing slash, for requests that append a path.
  static Uri get rootUri => Uri.parse('$url/');

  /// 按包名判断当前的默认端口。side 版用 19089，避免和正式包的
  /// 18789 抢端口；用户在设置里改过端口时以保存值为准。
  static Future<int> defaultPort() async {
    _isSideBuild ??= await _detectSideBuild();
    return _isSideBuild!
        ? AppConstants.sideGatewayPort
        : AppConstants.gatewayPort;
  }

  static Future<bool> _detectSideBuild() async {
    try {
      final appId = await NativeBridge.getApplicationId();
      if (appId.isEmpty) return false;
      // 带任何后缀（.v4 / .test …）都算共存包；只有正式包用 18789。
      return appId != AppConstants.officialAppId;
    } catch (_) {
      return false;
    }
  }

  /// Reads the persisted port. Safe to call before the gateway starts.
  static Future<void> load() async {
    final prefs = PreferencesService();
    await prefs.init();
    final fallback = await defaultPort();
    _port = prefs.localGatewayPortOr(fallback);
  }

  /// Applies a port immediately (used right after the user edits the setting).
  static void setPort(int value) {
    _port = value.clamp(1024, 65535);
  }

  static void reset() {
    _port = AppConstants.gatewayPort;
  }
}
