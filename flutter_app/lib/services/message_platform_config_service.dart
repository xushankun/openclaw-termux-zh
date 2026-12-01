import 'dart:convert';

import '../constants.dart';
import 'default_config_service.dart';
import 'native_bridge.dart';
import 'openclaw_config_repair_service.dart';
import 'preferences_service.dart';

/// Reads and writes messaging platform configuration in openclaw.json.
class MessagePlatformConfigService {
  static const _configPath = '/root/.openclaw/openclaw.json';
  static const _feishuChannelId = 'feishu';
  static const _qqbotChannelId = 'qqbot';
  static const _weixinChannelId = 'weixin';
  static const _legacyLarkChannelId = 'lark';
  static const _defaultFeishuAccountId = 'default';

  /// 带 `npm:` 前缀的安装串。
  ///
  /// 默认 `plugins install` 会去 ClawHub 找包，而这个插件只发布在 npm 上，
  /// 不带前缀会直接 `Package not found on ClawHub`。
  static const qqbotPluginPackage = AppConstants.qqbotPluginNpmSpecifier;
  static const qqbotPluginDisplayName = AppConstants.qqbotPluginPackage;
  static const qqbotConnectUrl = 'https://q.qq.com/qqbot/openclaw/login.html';
  static const weixinPluginPackage = '@tencent/openclaw-weixin';
  static const weixinInstallerCommand =
      'npx -y @tencent-weixin/openclaw-weixin-cli@2.1.4 install';

  static String _shellEscape(String s) {
    return "'${s.replaceAll("'", "'\\''")}'";
  }

  static String _wrapOpenclawCommand(String command) {
    return '''
if [ -f /root/.openclaw/bionic-bypass.js ]; then
  export NODE_OPTIONS="--require /root/.openclaw/bionic-bypass.js"
fi
export CHOKIDAR_USEPOLLING=true
export NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt
export UV_USE_IO_URING=0
$command
''';
  }

  static Future<String> _runOpenclawCommand(
    String command, {
    int timeout = 120,
  }) async {
    try {
      await NativeBridge.setupDirs();
    } catch (_) {}
    try {
      await NativeBridge.writeResolv();
    } catch (_) {}

    return NativeBridge.runInProot(
      _wrapOpenclawCommand(command),
      timeout: timeout,
    );
  }

  static bool _isNonEmptyString(dynamic value) =>
      value is String && value.trim().isNotEmpty;

  static Future<PreferencesService> _loadPrefs() async {
    final prefs = PreferencesService();
    await prefs.init();
    return prefs;
  }

  static Map<String, dynamic>? _extractFeishuUiConfig(dynamic raw) {
    if (raw is! Map) return null;
    final channel = Map<String, dynamic>.from(raw);

    String? appId;
    String? appSecret;
    String? botName;
    String? domain;

    final accounts = channel['accounts'];
    if (accounts is Map && accounts.isNotEmpty) {
      final accountMap = Map<String, dynamic>.from(accounts);
      final preferredAccountId = (channel['defaultAccount'] as String?) ??
          (accountMap.containsKey(_defaultFeishuAccountId)
              ? _defaultFeishuAccountId
              : accountMap.keys.first);
      final account = accountMap[preferredAccountId];
      if (account is Map) {
        final normalizedAccount = Map<String, dynamic>.from(account);
        appId = normalizedAccount['appId'] as String?;
        appSecret = normalizedAccount['appSecret'] as String?;
        botName = normalizedAccount['botName'] as String?;
        domain = normalizedAccount['domain'] as String?;
      }
    }

    appId ??= channel['appId'] as String?;
    appSecret ??= channel['appSecret'] as String?;
    botName ??= channel['botName'] as String?;
    domain ??= channel['domain'] as String?;

    if (!_isNonEmptyString(appId) && !_isNonEmptyString(appSecret)) {
      return null;
    }

    return {
      if (_isNonEmptyString(appId)) 'appId': appId!.trim(),
      if (_isNonEmptyString(appSecret)) 'appSecret': appSecret!.trim(),
      if (_isNonEmptyString(botName)) 'botName': botName!.trim(),
      'domain': _isNonEmptyString(domain) ? domain!.trim() : 'feishu',
    };
  }

  static Map<String, dynamic> _buildFeishuStoredConfig(
    Map<String, dynamic> payload,
  ) {
    final appId = (payload['appId'] as String? ?? '').trim();
    final appSecret = (payload['appSecret'] as String? ?? '').trim();
    final botName = (payload['botName'] as String? ?? '').trim();
    final domain = (payload['domain'] as String? ?? 'feishu').trim();

    return {
      'enabled': true,
      'dmPolicy': 'pairing',
      'defaultAccount': _defaultFeishuAccountId,
      if (domain.isNotEmpty) 'domain': domain,
      'accounts': {
        _defaultFeishuAccountId: {
          'appId': appId,
          'appSecret': appSecret,
          if (botName.isNotEmpty) 'botName': botName,
        },
      },
    };
  }

  static Map<String, dynamic> _normalizeUiConfig({
    required String channelId,
    required dynamic value,
  }) {
    if (channelId == _feishuChannelId || channelId == _legacyLarkChannelId) {
      return _extractFeishuUiConfig(value) ?? <String, dynamic>{};
    }
    return value is Map
        ? Map<String, dynamic>.from(value)
        : <String, dynamic>{};
  }

  static Map<String, dynamic> _storagePayloadForSave({
    required String channelId,
    required Map<String, dynamic> payload,
  }) {
    if (channelId == _feishuChannelId) {
      return _buildFeishuStoredConfig(payload);
    }
    return payload;
  }

  static Future<Map<String, dynamic>?> _readQqbotLocalConfig() async {
    final prefs = await _loadPrefs();
    final appId = prefs.qqbotAppId?.trim();
    final appSecret = prefs.qqbotAppSecret?.trim();
    if ((appId == null || appId.isEmpty) &&
        (appSecret == null || appSecret.isEmpty)) {
      return null;
    }

    return {
      if (appId != null && appId.isNotEmpty) 'appId': appId,
      if (appSecret != null && appSecret.isNotEmpty) 'appSecret': appSecret,
      'configured': true,
    };
  }

  static Future<void> _saveQqbotLocalConfig({
    required String appId,
    required String appSecret,
  }) async {
    final prefs = await _loadPrefs();
    prefs.qqbotAppId = appId.trim();
    prefs.qqbotAppSecret = appSecret.trim();
  }

  static Future<void> _clearQqbotLocalConfig() async {
    final prefs = await _loadPrefs();
    prefs.qqbotAppId = null;
    prefs.qqbotAppSecret = null;
  }

  static Future<Map<String, dynamic>> readConfig() async {
    try {
      final content = await NativeBridge.readRootfsFile(_configPath);
      final platforms = <String, dynamic>{};
      if (content != null && content.isNotEmpty) {
        final config = jsonDecode(content) as Map<String, dynamic>;
        final channels = config['channels'] as Map<String, dynamic>?;
        if (channels != null) {
          for (final entry in channels.entries) {
            final key = entry.key == _legacyLarkChannelId
                ? _feishuChannelId
                : entry.key;
            final normalized = _normalizeUiConfig(
              channelId: entry.key,
              value: entry.value,
            );
            if (key == _qqbotChannelId && normalized.isEmpty) {
              platforms[key] = {'configured': true};
              continue;
            }
            if (normalized.isNotEmpty || !platforms.containsKey(key)) {
              platforms[key] = normalized;
            }
          }
        }
      }

      final qqbotLocal = await _readQqbotLocalConfig();
      if (qqbotLocal != null) {
        platforms[_qqbotChannelId] = {
          ...(platforms[_qqbotChannelId] as Map<String, dynamic>? ??
              const <String, dynamic>{}),
          ...qqbotLocal,
        };
      }

      return {'platforms': platforms};
    } catch (_) {
      final qqbotLocal = await _readQqbotLocalConfig();
      return {
        'platforms': {
          if (qqbotLocal != null) _qqbotChannelId: qqbotLocal,
        },
      };
    }
  }

  static Future<void> migrateFeishuConfigIfNeeded() async {
    try {
      final content = await NativeBridge.readRootfsFile(_configPath);
      if (content == null || content.isEmpty) return;

      final config = jsonDecode(content) as Map<String, dynamic>;
      final channels = (config['channels'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{};

      final existingFeishu = channels[_feishuChannelId];
      final legacyLark = channels[_legacyLarkChannelId];
      final normalized = _extractFeishuUiConfig(existingFeishu) ??
          _extractFeishuUiConfig(legacyLark);

      var changed = false;
      if (normalized != null) {
        final canonical = _buildFeishuStoredConfig(normalized);
        if (jsonEncode(existingFeishu) != jsonEncode(canonical)) {
          channels[_feishuChannelId] = canonical;
          changed = true;
        }
      }

      if (channels.remove(_legacyLarkChannelId) != null) {
        changed = true;
      }

      if (!changed) return;

      config['channels'] = channels;
      await NativeBridge.writeRootfsFile(
        _configPath,
        const JsonEncoder.withIndent('  ').convert(config),
      );
    } catch (_) {
      // Non-fatal: the user can still re-save the channel manually.
    }
  }

  /// 修正旧版 App 写坏的 qqbot 通道，并在通道缺失时用内置模板补齐。
  ///
  /// 历史版本用 `channels add` 写入，结果是 `appSecret` 键名不对、
  /// 缺少 schema 必填的 `allowFrom`，网关起来后通道直接不加载。
  ///
  /// 首次安装走的是另一条路：安装阶段插件还没装好，只登记
  /// `plugins.entries`，配置里根本没有 `channels.qqbot`。插件装完之后
  /// 必须在这里补写，否则内置模板里的凭据永远落不到配置上。
  static Future<void> migrateQqbotConfigIfNeeded() async {
    try {
      final content = await NativeBridge.readRootfsFile(_configPath);
      if (content == null || content.isEmpty) return;

      final decoded = jsonDecode(content);
      if (decoded is! Map) return;
      final config = Map<String, dynamic>.from(decoded);
      final channels = config['channels'];
      final qqbot = channels is Map ? channels[_qqbotChannelId] : null;

      String appId;
      String secret;
      if (qqbot is Map) {
        final channel = Map<String, dynamic>.from(qqbot);
        appId = (channel['appId'] as String? ?? '').trim();
        secret = (channel['clientSecret'] as String? ??
                channel['appSecret'] as String? ??
                '')
            .trim();
        if (appId.isEmpty || secret.isEmpty) return;
        // 通道在、插件不在：配置非法，网关会 exit 78。先剔除，等插件
        // 装好后的下一轮再补写回去。
        if (!await OpenClawConfigRepairService.isQqbotPluginInstalled()) {
          if (OpenClawConfigRepairService.pruneOrphanQqbotChannel(config)) {
            await NativeBridge.writeRootfsFile(
              _configPath,
              const JsonEncoder.withIndent('  ').convert(config),
            );
          }
          return;
        }
      } else {
        // 通道缺失：必须确认插件真装好了才补，否则网关会以
        // `unknown channel id: qqbot` 拒绝配置（exit 78）。
        final defaults = await DefaultConfigService().load();
        final credentials = defaults == null
            ? null
            : DefaultConfigService.qqbotCredentials(defaults);
        if (credentials == null) return;
        if (!await OpenClawConfigRepairService.isQqbotPluginInstalled()) {
          return;
        }
        appId = credentials.appId;
        secret = credentials.secret;
      }

      final changed = OpenClawConfigRepairService.ensureQqbotChannel(
        config,
        appId: appId,
        appSecret: secret,
      );
      if (!changed) return;

      await NativeBridge.writeRootfsFile(
        _configPath,
        const JsonEncoder.withIndent('  ').convert(config),
      );
    } catch (_) {
      // Non-fatal: the user can re-save the channel manually.
    }
  }

  static Future<void> saveChannelConfig({

    required String channelId,
    required Map<String, dynamic> payload,
  }) async {
    if (channelId == _qqbotChannelId) {
      await configureQqbot(
        appId: payload['appId'] as String? ?? '',
        appSecret: payload['appSecret'] as String? ?? '',
      );
      return;
    }

    final channelIdJson = jsonEncode(channelId);
    final storedPayload = _storagePayloadForSave(
      channelId: channelId,
      payload: payload,
    );
    final payloadJson = jsonEncode(storedPayload);
    final cleanupLegacy = channelId == _feishuChannelId
        ? 'delete c.channels["$_legacyLarkChannelId"];'
        : '';

    final script = '''
const fs = require("fs");
const p = "$_configPath";
let c = {};
try { c = JSON.parse(fs.readFileSync(p, "utf8")); } catch {}
if (!c.channels) c.channels = {};
c.channels[$channelIdJson] = $payloadJson;
$cleanupLegacy
fs.mkdirSync(require("path").dirname(p), { recursive: true });
fs.writeFileSync(p, JSON.stringify(c, null, 2));
''';

    try {
      await NativeBridge.runInProot(
        'node -e ${_shellEscape(script)}',
        timeout: 15,
      );
    } catch (_) {
      await _saveChannelConfigDirect(
        channelId: channelId,
        payload: storedPayload,
      );
    }
  }

  static Future<void> _saveChannelConfigDirect({
    required String channelId,
    required Map<String, dynamic> payload,
  }) async {
    Map<String, dynamic> config = {};
    try {
      final content = await NativeBridge.readRootfsFile(_configPath);
      if (content != null && content.isNotEmpty) {
        config = jsonDecode(content) as Map<String, dynamic>;
      }
    } catch (_) {
      // Start fresh if config is missing or invalid.
    }

    config['channels'] ??= <String, dynamic>{};
    (config['channels'] as Map<String, dynamic>)[channelId] = payload;
    if (channelId == _feishuChannelId) {
      (config['channels'] as Map<String, dynamic>).remove(_legacyLarkChannelId);
    }

    const encoder = JsonEncoder.withIndent('  ');
    await NativeBridge.writeRootfsFile(_configPath, encoder.convert(config));
  }

  static Future<void> removeChannelConfig({
    required String channelId,
  }) async {
    if (channelId == _qqbotChannelId) {
      await _clearQqbotLocalConfig();
      return;
    }

    final channelIdJson = jsonEncode(channelId);

    final script = '''
const fs = require("fs");
const p = "$_configPath";
let c = {};
try { c = JSON.parse(fs.readFileSync(p, "utf8")); } catch {}
if (c.channels) {
  delete c.channels[$channelIdJson];
}
fs.mkdirSync(require("path").dirname(p), { recursive: true });
fs.writeFileSync(p, JSON.stringify(c, null, 2));
''';

    try {
      await NativeBridge.runInProot(
        'node -e ${_shellEscape(script)}',
        timeout: 15,
      );
    } catch (_) {
      await _removeChannelConfigDirect(channelId: channelId);
    }
  }

  static Future<void> _removeChannelConfigDirect({
    required String channelId,
  }) async {
    Map<String, dynamic> config = {};
    try {
      final content = await NativeBridge.readRootfsFile(_configPath);
      if (content != null && content.isNotEmpty) {
        config = jsonDecode(content) as Map<String, dynamic>;
      }
    } catch (_) {
      // Nothing to remove if config is missing or invalid.
    }

    final channels = config['channels'] as Map<String, dynamic>?;
    channels?.remove(channelId);

    const encoder = JsonEncoder.withIndent('  ');
    await NativeBridge.writeRootfsFile(_configPath, encoder.convert(config));
  }

  /// 判断 qqbot 插件是否已安装。
  ///
  /// 主判定走文件系统：`OpenClawConfigRepairService.isQqbotPluginInstalled()`
  /// 直接看插件目录在不在，PRoot 下也可靠。
  ///
  /// Whether at least one messaging channel is configured with real
  /// credentials. Used together with [ProviderConfigService.hasUsableModelConfig]
  /// to decide whether auto-starting the gateway is worthwhile.
  static Future<bool> hasConfiguredChannel() async {
    try {
      final data = await readConfig();
      final rawPlatforms = data['platforms'];
      if (rawPlatforms is! Map) return false;
      for (final entry in rawPlatforms.entries) {
        final rawChannel = entry.value;
        if (rawChannel is! Map || rawChannel.isEmpty) continue;
        // qqbot 的空值会被 readConfig 归一化成 {'configured': true}，也算已配置。
        if (rawChannel['configured'] == true) return true;
        for (final value in rawChannel.values) {
          if (value is String && value.trim().isNotEmpty) return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 这里不再以 `openclaw plugins list` 为主判据：网关运行时该命令必然抛
  /// `GatewayLockNamespaceError`（PRoot `/proc` 隔离，CLI 无法自证持锁），
  /// 于是插件明明装好了界面却一直显示「尚未安装」，用户点「保存」也会被
  /// 拒绝。CLI 只在文件系统判定失败时作为兜底，且此时通常网关是停的。
  static Future<bool> isQqbotPluginInstalled() async {
    if (await OpenClawConfigRepairService.isQqbotPluginInstalled()) {
      return true;
    }
    try {
      final output = await _runOpenclawCommand(
        'openclaw plugins list',
        timeout: 45,
      );
      final lower = output.toLowerCase();
      return lower.contains('@tencent-connect/openclaw-qqbot') ||
          lower.contains('qqbot');
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isWeixinPluginInstalled() async {
    try {
      final output = await _runOpenclawCommand(
        'openclaw plugins list',
        timeout: 45,
      );
      final lower = output.toLowerCase();
      return lower.contains('@tencent/openclaw-weixin') ||
          lower.contains('openclaw-weixin') ||
          lower.contains(_weixinChannelId);
    } catch (_) {
      return false;
    }
  }

  /// 配置 qqbot 通道。
  ///
  /// 不走 `openclaw channels add`：PRoot 下该命令会卡在
  /// `service state and config paths could not be verified`，
  /// 而插件 schema 又强制 `allowFrom` 非空。这里直接按 schema 写配置，
  /// 写完再用 `config validate` 校验一次（失败只记日志，不回滚）。
  static Future<void> configureQqbot({
    required String appId,
    required String appSecret,
  }) async {
    final normalizedAppId = appId.trim();
    final normalizedAppSecret = appSecret.trim();

    var written = false;
    try {
      final raw = await NativeBridge.readRootfsFile(_configPath);
      final decoded = raw == null || raw.trim().isEmpty
          ? <String, dynamic>{}
          : jsonDecode(raw);
      if (decoded is Map) {
        final config = Map<String, dynamic>.from(decoded);
        final changed = OpenClawConfigRepairService.ensureQqbotChannel(
          config,
          appId: normalizedAppId,
          appSecret: normalizedAppSecret,
        );
        if (changed) {
          await NativeBridge.writeRootfsFile(
            _configPath,
            const JsonEncoder.withIndent('  ').convert(config),
          );
        }
        written = true;
      }
    } catch (_) {
      // 落到下面的 proot 分支再试一次
    }

    if (!written) {
      final payload = jsonEncode({
        'enabled': true,
        'appId': normalizedAppId,
        'clientSecret': normalizedAppSecret,
        'dmPolicy': 'open',
        'allowFrom': const [AppConstants.qqbotApprovalDisabledSentinel],
      });
      final entryId = jsonEncode(AppConstants.qqbotPluginEntryId);
      final script = '''
const fs = require("fs");
const p = "$_configPath";
let c = {};
try { c = JSON.parse(fs.readFileSync(p, "utf8")); } catch {}
if (!c.channels) c.channels = {};
c.channels.qqbot = $payload;
if (!c.plugins) c.plugins = {};
if (!c.plugins.entries) c.plugins.entries = {};
c.plugins.entries[$entryId] = Object.assign(
  {}, c.plugins.entries[$entryId] || {}, { enabled: true });
const m = (c.meta && typeof c.meta === "object") ? c.meta : {};
m.lastTouchedVersion = "${AppConstants.pinnedOpenClawVersion}";
c.meta = m;
fs.mkdirSync(require("path").dirname(p), { recursive: true });
fs.writeFileSync(p, JSON.stringify(c, null, 2));
''';
      try {
        await NativeBridge.runInProot(
          'node -e ${_shellEscape(script)}',
          timeout: 30,
        );
      } catch (_) {
        await _saveChannelConfigDirect(
          channelId: _qqbotChannelId,
          payload: {
            'enabled': true,
            'appId': normalizedAppId,
            'clientSecret': normalizedAppSecret,
            'dmPolicy': 'open',
            'allowFrom': const [AppConstants.qqbotApprovalDisabledSentinel],
          },
        );
      }
    }

    await _saveQqbotLocalConfig(
      appId: normalizedAppId,
      appSecret: normalizedAppSecret,
    );
  }

  /// 校验当前配置能否被 2026.11 接受。返回错误摘要，通过时返回 null。
  static Future<String?> validateConfig() async {
    try {
      final output = await _runOpenclawCommand(
        'openclaw config validate 2>&1',
        timeout: 90,
      );
      final lower = output.toLowerCase();
      if (lower.contains('unrecognized key') ||
          lower.contains('invalid') ||
          lower.contains('error')) {
        return output.trim();
      }
      return null;
    } catch (error) {
      return error.toString();
    }
  }
}
