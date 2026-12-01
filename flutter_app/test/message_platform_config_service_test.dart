import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/constants.dart';
import 'package:openclaw/services/message_platform_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QQ 通道配置的行为契约。
///
/// 这里断言的是「最终写进 openclaw.json 的内容」和「绝不碰插件安装」，
/// 而不是某一条具体命令——历史实现从 `openclaw channels add` 换成了直接
/// 改写 config JSON，若把断言钉在命令字符串上，这类合理重构会误报失败。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(AppConstants.channelName);

  late List<String> commands;
  late Map<String, String> rootfsFiles;
  late List<String> failureHints;

  setUp(() {
    commands = <String>[];
    rootfsFiles = <String, String>{};
    failureHints = <String>[];

    SharedPreferences.setMockInitialValues(<String, Object>{});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(call.arguments as Map);

      switch (call.method) {
        case 'setupDirs':
        case 'writeResolv':
          return true;

        // 内存文件系统：让「先读现有 config、补字段、再写回」这条路径
        // 能在没有真机的情况下完整跑通。
        case 'readRootfsFile':
          return rootfsFiles[arguments['path'] as String];

        case 'writeRootfsFile':
          rootfsFiles[arguments['path'] as String] =
              arguments['content'] as String;
          return true;

        case 'runInProot':
          commands.add(arguments['command'] as String);
          return '';

        default:
          // 记录未预期的方法调用，避免静默通过。
          failureHints.add(call.method);
          throw MissingPluginException('Unhandled method: ${call.method}');
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('QQ configuration never installs the plugin implicitly', () async {
    await MessagePlatformConfigService.configureQqbot(
      appId: '123456',
      appSecret: 'secret',
    );

    // 1. 无论走哪条路径，都不能出现插件安装动作。
    //    隐式安装会改变用户环境的依赖状态，且失败时报错极难定位。
    for (final command in commands) {
      expect(
        command,
        isNot(contains('plugins install')),
        reason: 'QQ 配置不应触发插件安装，实际命令: $command',
      );
    }

    // 2. 必须真的把通道配置落盘，否则重启网关后配置就丢了。
    final configPath = rootfsFiles.keys.firstWhere(
      (path) => path.endsWith('openclaw.json'),
      orElse: () => '',
    );
    expect(configPath, isNotEmpty, reason: '没有写出 openclaw.json');

    final written = jsonDecode(rootfsFiles[configPath]!) as Map;
    final qqbot = (written['channels'] as Map)['qqbot'] as Map;

    expect(qqbot['enabled'], isTrue);
    expect(qqbot['appId'], '123456');
    expect(qqbot['clientSecret'], 'secret');

    // 3. 插件条目只做「启用」，不负责安装。
    final entry = (written['plugins'] as Map)['entries'] as Map;
    expect(entry[AppConstants.qqbotPluginEntryId], isNotNull);
    expect((entry[AppConstants.qqbotPluginEntryId] as Map)['enabled'], isTrue);

    expect(failureHints, isEmpty, reason: '出现未预期的原生方法调用');
  });

  test('QQ configuration enforces the approval-disabled allowFrom sentinel',
      () async {
    await MessagePlatformConfigService.configureQqbot(
      appId: '  spaced-id  ',
      appSecret: '  spaced-secret  ',
    );

    final configPath = rootfsFiles.keys.firstWhere(
      (path) => path.endsWith('openclaw.json'),
      orElse: () => '',
    );
    expect(configPath, isNotEmpty);

    final written = jsonDecode(rootfsFiles[configPath]!) as Map;
    final qqbot = (written['channels'] as Map)['qqbot'] as Map;

    // 首尾空白必须被裁掉，否则 openclaw 侧会认为 appId 不合法。
    expect(qqbot['appId'], 'spaced-id');
    expect(qqbot['clientSecret'], 'spaced-secret');
    expect(qqbot['dmPolicy'], 'open');

    // 这个 sentinel 是「关闭审批」的约定值，改动它等于悄悄打开了审批流程。
    expect(
      qqbot['allowFrom'],
      contains(AppConstants.qqbotApprovalDisabledSentinel),
    );
  });
}
