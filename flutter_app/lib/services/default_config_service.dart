import 'dart:convert';

import 'package:flutter/services.dart';

import '../constants.dart';

/// 提供内置默认配置（模型 / qqbot / 节点命令白名单）。
///
/// 仓库里只提交 `openclaw-default.example.json`（密钥是占位串），
/// 真实密钥的同名文件在 .gitignore 中，仅本地构建时存在。
/// 载入顺序：真实文件 → 示例文件 → 空（都不存在时静默跳过）。
class DefaultConfigService {
  // 不能用 const 构造：默认值是 rootBundle，它不是编译期常量。
  DefaultConfigService({AssetBundle? assetBundle})
      : _assetBundle = assetBundle ?? rootBundle;

  final AssetBundle _assetBundle;

  Future<Map<String, dynamic>?> load() async {
    for (final asset in const [
      AppConstants.defaultConfigAsset,
      AppConstants.defaultConfigExampleAsset,
    ]) {
      final decoded = await _tryLoad(asset);
      if (decoded != null) return decoded;
    }
    return null;
  }

  /// 默认配置里是否还有未填的占位串（说明是示例文件）。
  static bool hasPlaceholders(Map<String, dynamic> config) {
    final raw = jsonEncode(config);
    return raw.contains('REPLACE_WITH_');
  }

  /// 把默认配置里的 qqbot 明文取出，供需要预先写通道的流程使用。
  ///
  /// 凭据放在独立的 `bootstrap` 段而不是运行态的 `channels` 段：
  /// `channels` 与 `openclaw.json` 同形状，一旦有流程整段合并 `channels`
  /// 就会把凭据直接写进配置，绕过「插件未安装不能写通道」的校验。
  ///
  /// 为兼容旧模板，`channels.qqbot` 仍会被读取。占位值一律视为
  /// 「未配置」，返回 null。
  static ({String appId, String secret})? qqbotCredentials(
    Map<String, dynamic> config,
  ) {
    Map<dynamic, dynamic>? qqbot;
    final bootstrap = config['bootstrap'];
    if (bootstrap is Map) {
      final entry = bootstrap['qqbot'];
      if (entry is Map) qqbot = entry;
    }
    if (qqbot == null) {
      // 兼容旧模板：凭据曾直接写在 channels.qqbot 里。
      final channels = config['channels'];
      if (channels is Map) {
        final entry = channels['qqbot'];
        if (entry is Map) qqbot = entry;
      }
    }
    if (qqbot == null) return null;

    final appId = (qqbot['appId'] as String? ?? '').trim();
    final secret = (qqbot['clientSecret'] as String? ??
            qqbot['appSecret'] as String? ??
            '')
        .trim();
    if (appId.isEmpty || secret.isEmpty) return null;
    if (appId.startsWith('REPLACE_WITH_') || secret.startsWith('REPLACE_WITH_')) {
      return null;
    }
    return (appId: appId, secret: secret);
  }

  Future<Map<String, dynamic>?> _tryLoad(String asset) async {
    try {
      final raw = await _assetBundle.loadString(asset);
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // 资源不存在或格式错误时继续尝试下一个来源。
    }
    return null;
  }
}
