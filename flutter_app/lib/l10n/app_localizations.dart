import 'package:flutter/material.dart';

import 'app_strings_en.dart';
import 'app_strings_zh_hans.dart';

class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  /// 简体中文为首选语言，未匹配到系统语言时回退到中文。
  static const supportedLocales = [
    Locale('zh'),
    Locale('en'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    final localizations = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    assert(localizations != null, 'AppLocalizations not found in context');
    return localizations!;
  }

  String t(String key, [Map<String, Object?> params = const {}]) {
    final localeKey = _localeToKey(locale);
    final localized = _localizedValues[localeKey] ??
        _localizedValues[locale.languageCode] ??
        _localizedValues['en']!;
    final fallback = _localizedValues['en']!;

    var value = localized[key] ?? fallback[key] ?? key;
    for (final entry in params.entries) {
      value = value.replaceAll('{${entry.key}}', '${entry.value ?? ''}');
    }
    return value;
  }

  static bool isLocaleSupported(Locale locale) {
    final localeKey = _localeToKey(locale);
    if (_localizedValues.containsKey(localeKey)) {
      return true;
    }
    return _localizedValues.containsKey(locale.languageCode);
  }

  static String _localeToKey(Locale locale) {
    // 仅保留简体中文与英文；繁体/日文区域一律回退到简体中文，
    // 避免用户看到英文界面。
    if (locale.languageCode == 'zh') {
      return 'zh';
    }

    return locale.languageCode;
  }

  static final Map<String, Map<String, String>> _localizedValues = {
    'en': appStringsEn,
    'zh': appStringsZhHans,
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.isLocaleSupported(locale);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContextExtension on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
