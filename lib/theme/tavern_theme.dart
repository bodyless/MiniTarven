import 'package:flutter/material.dart';

import 'tavern_typography.dart';

ThemeData tavernTheme() {
  const ink = Color(0xFF120E0B);
  const panel = Color(0xFF1C1612);
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFFC4843C),
    brightness: Brightness.dark,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: ink,
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: panel,
      foregroundColor: Color(0xFFF3E6D4),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: panel,
      indicatorColor: const Color(0xFFC4843C).withValues(alpha: 0.28),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      alignLabelWithHint: true,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    cardTheme: const CardThemeData(color: Color(0xFF241C16), elevation: 0),
  );
  final textTheme = TavernTypography.apply(base.textTheme);
  return base.copyWith(
    textTheme: textTheme,
    extensions: [TavernTextStyles(bubble: TavernTypography.bubbleStyle(textTheme))],
  );
}
