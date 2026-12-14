import 'package:flutter/material.dart';

import 'palettes.dart';

ThemeData buildTheme(PaletteTokens p, Brightness b) {
  final scheme = ColorScheme(
    brightness: b,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: b == Brightness.dark
        ? const Color(0xFFF2B8B5)
        : const Color(0xFFB3261E),
    onError: b == Brightness.dark
        ? const Color(0xFF601410)
        : const Color(0xFFFFFFFF),
    surface: p.background,
    onSurface: p.text,
    onSurfaceVariant: p.muted,
    surfaceContainerLowest: p.background,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surface,
    outline: p.muted,
    outlineVariant: p.surface,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    useMaterial3: true,
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      thumbColor: p.accent,
      inactiveTrackColor: p.surface,
    ),
    // Notices such as "Skipped ..." use the app's own surface instead of Material's default light bar.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.surface,
      contentTextStyle: TextStyle(color: p.text),
      actionTextColor: p.accent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.accent.withValues(alpha: 0.24),
    ),
  );
}
