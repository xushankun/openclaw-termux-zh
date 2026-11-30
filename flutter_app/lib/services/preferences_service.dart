import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import 'dashboard_url_resolver.dart';

class PreferencesService {
  static const _keyAutoStart = 'auto_start_gateway';
  static const _keySetupComplete = 'setup_complete';
  static const _keyFirstRun = 'first_run';
  static const _keyPendingSetupCompletionChoice =
      'pending_setup_completion_choice';
  static const _keyDashboardUrl = 'dashboard_url';
  static const _keyWebDashboardScale = 'web_dashboard_scale';
  static const _keyWebDashboardPreferredHost = 'web_dashboard_preferred_host';
  static const _keyLocaleCode = 'locale_code';
  static const _keyBonjourEnabled = 'bonjour_enabled';
  static const _keyNodeEnabled = 'node_enabled';
  static const _keyNodeDeviceToken = 'node_device_token';
  static const _keyNodeDeviceTokenEndpoint = 'node_device_token_endpoint';
  static const _keyNodeDeviceTokenRole = 'node_device_token_role';
  static const _keyNodeDeviceTokenScopes = 'node_device_token_scopes';
  static const _keyNodeMainSessionKey = 'node_main_session_key';
  static const _keyNodeGatewayHost = 'node_gateway_host';
  static const _keyNodeGatewayPort = 'node_gateway_port';
  static const _keyLocalGatewayPort = 'local_gateway_port';
  static const _keyNodePublicKey = 'node_ed25519_public';
  static const _keyNodeGatewayToken = 'node_gateway_token';
  static const _keyLastAppVersion = 'last_app_version';
  static const _keyQqbotAppId = 'qqbot_app_id';
  static const _keyQqbotAppSecret = 'qqbot_app_secret';
  static const _keyShowPrereleaseVersions = 'show_prerelease_versions';
  static const _keyBundledRuntimeAgreementVersion =
      'bundled_runtime_agreement_version';
  static const bundledRuntimeAgreementVersion = 1;

  static final ValueNotifier<bool> showPrereleaseVersionsChanges =
      ValueNotifier<bool>(false);

  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  bool get autoStartGateway => _prefs.getBool(_keyAutoStart) ?? false;
  set autoStartGateway(bool value) => _prefs.setBool(_keyAutoStart, value);

  bool get showPrereleaseVersions =>
      _prefs.getBool(_keyShowPrereleaseVersions) ?? false;
  set showPrereleaseVersions(bool value) {
    _prefs.setBool(_keyShowPrereleaseVersions, value);
    showPrereleaseVersionsChanges.value = value;
  }

  bool get setupComplete => _prefs.getBool(_keySetupComplete) ?? false;
  set setupComplete(bool value) => _prefs.setBool(_keySetupComplete, value);

  bool get hasAcceptedBundledRuntimeAgreement =>
      (_prefs.getInt(_keyBundledRuntimeAgreementVersion) ?? 0) >=
      bundledRuntimeAgreementVersion;

  Future<void> acceptBundledRuntimeAgreement() => _prefs.setInt(
        _keyBundledRuntimeAgreementVersion,
        bundledRuntimeAgreementVersion,
      );

  bool get isFirstRun => _prefs.getBool(_keyFirstRun) ?? true;
  set isFirstRun(bool value) => _prefs.setBool(_keyFirstRun, value);

  bool get pendingSetupCompletionChoice =>
      _prefs.getBool(_keyPendingSetupCompletionChoice) ?? false;
  set pendingSetupCompletionChoice(bool value) =>
      _prefs.setBool(_keyPendingSetupCompletionChoice, value);

  String? get dashboardUrl {
    final rawValue = _prefs.getString(_keyDashboardUrl);
    final normalized = DashboardUrlResolver.normalizeDashboardUrl(rawValue);
    if (rawValue != normalized) {
      if (normalized != null) {
        _prefs.setString(_keyDashboardUrl, normalized);
      } else {
        _prefs.remove(_keyDashboardUrl);
      }
    }
    return normalized;
  }

  set dashboardUrl(String? value) {
    final normalized = DashboardUrlResolver.normalizeDashboardUrl(value);
    if (normalized != null) {
      _prefs.setString(_keyDashboardUrl, normalized);
    } else {
      _prefs.remove(_keyDashboardUrl);
    }
  }

  double get webDashboardScale {
    final value = _prefs.getDouble(_keyWebDashboardScale);
    if (value == null || value <= 0) {
      return 1.0;
    }
    return value;
  }

  set webDashboardScale(double value) {
    if (value <= 0 || (value - 1.0).abs() < 0.0001) {
      _prefs.remove(_keyWebDashboardScale);
    } else {
      _prefs.setDouble(_keyWebDashboardScale, value);
    }
  }

  String? get webDashboardPreferredHost {
    final value = _prefs.getString(_keyWebDashboardPreferredHost)?.trim();
    return value == 'localhost' || value == '127.0.0.1' ? value : null;
  }

  set webDashboardPreferredHost(String? value) {
    if (value == 'localhost' || value == '127.0.0.1') {
      _prefs.setString(_keyWebDashboardPreferredHost, value!);
    } else {
      _prefs.remove(_keyWebDashboardPreferredHost);
    }
  }

  String? get localeCode => _prefs.getString(_keyLocaleCode);
  set localeCode(String? value) {
    if (value != null && value.isNotEmpty) {
      _prefs.setString(_keyLocaleCode, value);
    } else {
      _prefs.remove(_keyLocaleCode);
    }
  }

  bool get bonjourEnabled => _prefs.getBool(_keyBonjourEnabled) ?? false;
  set bonjourEnabled(bool value) => _prefs.setBool(_keyBonjourEnabled, value);

  bool get nodeEnabled => _prefs.getBool(_keyNodeEnabled) ?? false;
  set nodeEnabled(bool value) => _prefs.setBool(_keyNodeEnabled, value);

  String? get nodeDeviceToken => _prefs.getString(_keyNodeDeviceToken);
  set nodeDeviceToken(String? value) {
    if (value != null) {
      _prefs.setString(_keyNodeDeviceToken, value);
    } else {
      _prefs.remove(_keyNodeDeviceToken);
    }
  }

  String? get nodeDeviceTokenEndpoint =>
      _prefs.getString(_keyNodeDeviceTokenEndpoint);
  String? get nodeDeviceTokenRole => _prefs.getString(_keyNodeDeviceTokenRole);
  List<String> get nodeDeviceTokenScopes =>
      _prefs.getStringList(_keyNodeDeviceTokenScopes) ?? const [];
  String? get nodeMainSessionKey => _prefs.getString(_keyNodeMainSessionKey);

  /// 保存 Token 的授权上下文；旧版单字符串 Token 仍可直接读取。
  void saveNodeDeviceToken({
    required String token,
    required String endpoint,
    required String role,
    required List<String> scopes,
  }) {
    _prefs.setString(_keyNodeDeviceToken, token);
    _prefs.setString(_keyNodeDeviceTokenEndpoint, endpoint);
    _prefs.setString(_keyNodeDeviceTokenRole, role);
    _prefs.setStringList(_keyNodeDeviceTokenScopes, scopes);
  }

  void clearNodeDeviceToken() {
    _prefs.remove(_keyNodeDeviceToken);
    _prefs.remove(_keyNodeDeviceTokenEndpoint);
    _prefs.remove(_keyNodeDeviceTokenRole);
    _prefs.remove(_keyNodeDeviceTokenScopes);
  }

  set nodeMainSessionKey(String? value) {
    if (value != null && value.isNotEmpty) {
      _prefs.setString(_keyNodeMainSessionKey, value);
    } else {
      _prefs.remove(_keyNodeMainSessionKey);
    }
  }

  String? get nodeGatewayHost => _prefs.getString(_keyNodeGatewayHost);
  set nodeGatewayHost(String? value) {
    if (value != null) {
      _prefs.setString(_keyNodeGatewayHost, value);
    } else {
      _prefs.remove(_keyNodeGatewayHost);
    }
  }

  String? get nodePublicKey => _prefs.getString(_keyNodePublicKey);

  String? get nodeGatewayToken => _prefs.getString(_keyNodeGatewayToken);
  set nodeGatewayToken(String? value) {
    if (value != null && value.isNotEmpty) {
      _prefs.setString(_keyNodeGatewayToken, value);
    } else {
      _prefs.remove(_keyNodeGatewayToken);
    }
  }

  String? get lastAppVersion => _prefs.getString(_keyLastAppVersion);
  set lastAppVersion(String? value) {
    if (value != null) {
      _prefs.setString(_keyLastAppVersion, value);
    } else {
      _prefs.remove(_keyLastAppVersion);
    }
  }

  String? get qqbotAppId => _prefs.getString(_keyQqbotAppId);
  set qqbotAppId(String? value) {
    if (value != null && value.isNotEmpty) {
      _prefs.setString(_keyQqbotAppId, value);
    } else {
      _prefs.remove(_keyQqbotAppId);
    }
  }

  String? get qqbotAppSecret => _prefs.getString(_keyQqbotAppSecret);
  set qqbotAppSecret(String? value) {
    if (value != null && value.isNotEmpty) {
      _prefs.setString(_keyQqbotAppSecret, value);
    } else {
      _prefs.remove(_keyQqbotAppSecret);
    }
  }

  int? get nodeGatewayPort {
    final val = _prefs.getInt(_keyNodeGatewayPort);
    return val;
  }

  set nodeGatewayPort(int? value) {
    if (value != null) {
      _prefs.setInt(_keyNodeGatewayPort, value);
    } else {
      _prefs.remove(_keyNodeGatewayPort);
    }
  }

  /// Port the local gateway listens on. Falls back to the built-in default.
  int get localGatewayPort => localGatewayPortOr(AppConstants.gatewayPort);

  /// 同 [localGatewayPort]，但允许调用方给出默认值。
  /// side 包（`.v4`）默认走 19089，避免和正式包抢 18789。
  int localGatewayPortOr(int fallback) {
    final val = _prefs.getInt(_keyLocalGatewayPort);
    if (val == null || val < 1024 || val > 65535) {
      return fallback;
    }
    return val;
  }

  set localGatewayPort(int value) {
    final normalized = value.clamp(1024, 65535);
    _prefs.setInt(_keyLocalGatewayPort, normalized);
  }
}
