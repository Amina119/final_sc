import 'package:flutter/material.dart';

import 'strings.dart';

/// Lightweight English / French localisation backed by [appStrings].
class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [Locale('en'), Locale('fr')];
  static const delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations) ??
      AppLocalizations(const Locale('en'));

  /// Looks up [key]; `{name}` placeholders are replaced from [args].
  String t(String key, [Map<String, Object?> args = const {}]) {
    var text = appStrings[locale.languageCode]?[key] ??
        appStrings['en']![key] ??
        key;
    args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
    return text;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      appStrings.containsKey(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension L10nContext on BuildContext {
  String tr(String key, [Map<String, Object?> args = const {}]) =>
      AppLocalizations.of(this).t(key, args);
}
