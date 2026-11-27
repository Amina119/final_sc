import 'package:flutter/material.dart';

class AppTheme {
  static const _seed = Color(0xFF1565C0);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      ),
      inputDecorationTheme:
          const InputDecorationTheme(border: OutlineInputBorder()),
      cardTheme: const CardThemeData(margin: EdgeInsets.zero),
    );
  }
}

/// Semantic status colours (OK / NOT OK / warning) that work in both themes.
extension StatusColors on ColorScheme {
  Color get ok => brightness == Brightness.light
      ? const Color(0xFF2E7D32)
      : const Color(0xFF81C784);
  Color get notOk => error;
  Color get warning => brightness == Brightness.light
      ? const Color(0xFFEF6C00)
      : const Color(0xFFFFB74D);
}
