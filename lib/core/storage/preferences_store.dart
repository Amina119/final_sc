import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Non-sensitive user preferences (never tokens).
class PreferencesStore {
  PreferencesStore(this._prefs);

  static const _theme = 'pref.theme';
  static const _locale = 'pref.locale';
  static const _email = 'pref.remembered_email';
  final SharedPreferences _prefs;

  ThemeMode get themeMode => ThemeMode.values.firstWhere(
        (m) => m.name == _prefs.getString(_theme),
        orElse: () => ThemeMode.system,
      );

  Future<void> setThemeMode(ThemeMode mode) =>
      _prefs.setString(_theme, mode.name);

  String? get localeCode => _prefs.getString(_locale);

  Future<void> setLocaleCode(String code) => _prefs.setString(_locale, code);

  String? get rememberedEmail => _prefs.getString(_email);

  Future<void> setRememberedEmail(String? email) => email == null
      ? _prefs.remove(_email)
      : _prefs.setString(_email, email);
}
