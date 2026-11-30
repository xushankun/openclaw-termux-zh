import 'package:flutter/material.dart';

import '../services/preferences_service.dart';

class LocaleProvider extends ChangeNotifier {
  final PreferencesService _prefs = PreferencesService();

  // 首帧即按简体中文渲染，load() 完成后按已保存偏好覆盖。
  Locale? _locale = const Locale('zh');
  bool _initialized = false;

  Locale? get locale => _locale;
  String get localeCode {
    final value = _locale;
    if (value == null) {
      return 'system';
    }

    return value.languageCode;
  }

  Future<void> load() async {
    if (_initialized) return;
    await _prefs.init();
    _initialized = true;
    // 默认中文；仅当用户显式选择“跟随系统”时才交给系统语言。
    final stored = _prefs.localeCode;
    if (stored == 'system') {
      _locale = null;
    } else {
      _locale = _mapCodeToLocale(stored) ?? const Locale('zh');
    }
    notifyListeners();
  }

  Future<void> setLocaleCode(String code) async {
    if (!_initialized) {
      await load();
    }

    final normalized = code.trim();
    _prefs.localeCode = normalized.isEmpty ? null : normalized;
    _locale = _mapCodeToLocale(normalized);
    notifyListeners();
  }

  Locale? _mapCodeToLocale(String? code) {
    switch (code) {
      case 'en':
        return const Locale('en');
      case 'zh':
        return const Locale('zh');
      case 'system':
        return null;
      default:
        return null;
    }
  }
}
