import '../constants.dart';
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

  /// Port the local gateway is expected to listen on.
  static int get port => _port;

  /// Base URL without a trailing slash, e.g. `http://127.0.0.1:18789`.
  static String get url => 'http://${AppConstants.gatewayHost}:$_port';

  /// Base URI without a trailing slash.
  static Uri get baseUri => Uri.parse(url);

  /// Base URI with a trailing slash, for requests that append a path.
  static Uri get rootUri => Uri.parse('$url/');

  /// Reads the persisted port. Safe to call before the gateway starts.
  static Future<void> load() async {
    final prefs = PreferencesService();
    await prefs.init();
    _port = prefs.localGatewayPort;
  }

  /// Applies a port immediately (used right after the user edits the setting).
  static void setPort(int value) {
    _port = value.clamp(1024, 65535);
  }

  static void reset() {
    _port = AppConstants.gatewayPort;
  }
}
