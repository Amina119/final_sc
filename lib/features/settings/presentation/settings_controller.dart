import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';

class AppSettings {
  const AppSettings({required this.themeMode, required this.locale});
  final ThemeMode themeMode;
  final Locale locale;
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final prefs = ref.watch(preferencesStoreProvider);
    final code = prefs.localeCode ??
        (WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'fr' ? 'fr' : 'en');
    return AppSettings(themeMode: prefs.themeMode, locale: Locale(code));
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = AppSettings(themeMode: mode, locale: state.locale);
    await ref.read(preferencesStoreProvider).setThemeMode(mode);
  }

  Future<void> setLocale(String code) async {
    state = AppSettings(themeMode: state.themeMode, locale: Locale(code));
    await ref.read(preferencesStoreProvider).setLocaleCode(code);
  }
}
