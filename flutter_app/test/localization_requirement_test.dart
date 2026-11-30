import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/l10n/app_localizations.dart';

void main() {
  group('Node 运行时不可用提示', () {
    test('中文文案替换 requirement 占位符', () {
      final l10n = AppLocalizations(const Locale('zh'));

      final message = l10n.t('openClawNodeRuntimeUnsupported', {
        'requirement': '>=24.99.0 <25',
      });

      expect(message, contains('>=24.99.0 <25'));
      expect(message, isNot(contains('{requirement}')));
    });

    test('英文文案替换 requirement 占位符', () {
      final l10n = AppLocalizations(const Locale('en'));

      final message = l10n.t('openClawNodeRuntimeUnsupported', {
        'requirement': '>=24.99.0 <25',
      });

      expect(message, contains('>=24.99.0 <25'));
      expect(message, isNot(contains('{requirement}')));
    });
  });
}
