import 'dart:convert';

import 'native_bridge.dart';
import 'openclaw_config_repair_service.dart';

/// 网关启动前必须满足的条件类别。
enum PreflightIssueKind { model, qqbot, config }

/// 一条阻塞启动的问题。
class PreflightIssue {
  const PreflightIssue({
    required this.kind,
    required this.message,
  });

  final PreflightIssueKind kind;
  final String message;
}

/// 网关启动前置校验结果。
class PreflightResult {
  const PreflightResult({required this.issues});

  const PreflightResult.pass() : issues = const [];

  final List<PreflightIssue> issues;

  bool get passed => issues.isEmpty;

  bool get hasModelIssue =>
      issues.any((i) => i.kind == PreflightIssueKind.model);

  bool get hasQqbotIssue =>
      issues.any((i) => i.kind == PreflightIssueKind.qqbot);
}

/// 启动网关前的配置预检。
///
/// 为什么要在 UI 层硬拦截：
/// 网关本身对「模型没配」「qqbot 通道残缺」是宽容的——它能起来、`/health`
/// 也返回 live，只是模型调用全部 401、QQ 消息全部收不到。用户看到的表象
/// 是「网关运行中，但是不干活」，排查成本极高。与其让半残状态跑起来，
/// 不如在按钮上就拦住，直接说清缺哪一项。
class GatewayPreflightService {
  /// 占位串前缀：无密钥构建（CI）写入的模板值，必须视为未配置。
  static const _placeholderPrefix = 'REPLACE_WITH_';

  static Future<PreflightResult> check() async {
    final issues = <PreflightIssue>[];

    Map<String, dynamic> config;
    try {
      final raw = await NativeBridge.readRootfsFile(
        OpenClawConfigRepairService.configPath,
      );
      if (raw == null || raw.trim().isEmpty) {
        return const PreflightResult(issues: [
          PreflightIssue(
            kind: PreflightIssueKind.config,
            message: '尚未生成 OpenClaw 配置，请先完成环境初始化。',
          ),
        ]);
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const PreflightResult(issues: [
          PreflightIssue(
            kind: PreflightIssueKind.config,
            message: '配置文件格式异常（根节点不是对象）。',
          ),
        ]);
      }
      config = Map<String, dynamic>.from(decoded);
    } catch (error) {
      return PreflightResult(issues: [
        PreflightIssue(
          kind: PreflightIssueKind.config,
          message: '读取配置失败：$error',
        ),
      ]);
    }

    _checkModel(config, issues);
    await _checkQqbot(config, issues);

    return PreflightResult(issues: issues);
  }

  // ---------------------------------------------------------------------------
  // 模型
  // ---------------------------------------------------------------------------

  static void _checkModel(Map<String, dynamic> config, List<PreflightIssue> out) {
    final agents = _asMap(config['agents']);
    final defaults = _asMap(agents?['defaults']);
    final model = _asMap(defaults?['model']);
    final primary = (model?['primary'] as String? ?? '').trim();

    if (primary.isEmpty) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.model,
        message: '未选择默认模型。请在「AI 提供商」里选择或添加一个模型。',
      ));
      return;
    }

    // primary 形如 `custom-openai-2/mimo-v2.6-pro`，取斜杠前那一段作为
    // provider id。没有斜杠说明写法不规范，provider 无从定位。
    final slash = primary.indexOf('/');
    if (slash <= 0) {
      out.add(PreflightIssue(
        kind: PreflightIssueKind.model,
        message: '默认模型 "$primary" 缺少提供商前缀，格式应为 "提供商/模型名"。',
      ));
      return;
    }
    final providerId = primary.substring(0, slash);

    final models = _asMap(config['models']);
    final providers = _asMap(models?['providers']);
    final provider = _asMap(providers?[providerId]);
    if (provider == null) {
      out.add(PreflightIssue(
        kind: PreflightIssueKind.model,
        message: '默认模型所属的提供商 "$providerId" 在配置里不存在。',
      ));
      return;
    }

    final apiKey = (provider['apiKey'] as String? ?? '').trim();
    if (apiKey.isEmpty) {
      out.add(PreflightIssue(
        kind: PreflightIssueKind.model,
        message: '提供商 "$providerId" 没有填写 API Key。',
      ));
      return;
    }
    if (apiKey.startsWith(_placeholderPrefix)) {
      // 无密钥构建（CI）会写入占位串。它非空，若不专门识别，界面会显示
      // 「已配置」，直到真正对话才 401，属于最难排查的一类问题。
      out.add(PreflightIssue(
        kind: PreflightIssueKind.model,
        message: '提供商 "$providerId" 的 API Key 仍是安装包里的占位值，'
            '需要填写真实密钥。',
      ));
    }
  }

  // ---------------------------------------------------------------------------
  // qqbot
  // ---------------------------------------------------------------------------

  static Future<void> _checkQqbot(
    Map<String, dynamic> config,
    List<PreflightIssue> out,
  ) async {
    final pluginInstalled =
        await OpenClawConfigRepairService.isQqbotPluginInstalled();

    final channels = _asMap(config['channels']);
    final qqbot = _asMap(channels?['qqbot']);

    if (qqbot == null) {
      out.add(PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: pluginInstalled
            ? '尚未配置 QQ 机器人。请在「接入消息平台 → QQ 机器人」里填写 App ID 与 Secret。'
            : 'QQ 机器人插件未安装，且通道未配置。请先在「接入消息平台 → QQ 机器人」'
                '里安装插件并填写凭据。',
      ));
      return;
    }

    if (qqbot['enabled'] != true) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人通道已存在但处于禁用状态。',
      ));
    }

    final appId = (qqbot['appId'] as String? ?? '').trim();
    final secret = (qqbot['clientSecret'] as String? ??
            qqbot['appSecret'] as String? ??
            '')
        .trim();

    if (appId.isEmpty) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人的 App ID 为空。',
      ));
    } else if (appId.startsWith(_placeholderPrefix)) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人的 App ID 仍是安装包里的占位值。',
      ));
    }

    if (secret.isEmpty) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人的 App Secret 为空。',
      ));
    } else if (secret.startsWith(_placeholderPrefix)) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人的 App Secret 仍是安装包里的占位值。',
      ));
    }

    if (!pluginInstalled) {
      out.add(const PreflightIssue(
        kind: PreflightIssueKind.qqbot,
        message: 'QQ 机器人插件未安装，通道无法注册。'
            '请到「接入消息平台 → QQ 机器人」执行安装。',
      ));
    }
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    return null;
  }
}
