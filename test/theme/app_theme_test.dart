import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/theme/app_theme.dart';
import 'package:mismatch_wave/theme/palettes.dart';

void main() {
  test('theme maps palette tokens onto Material roles', () {
    final p = Palettes.of(PaletteId.violet, Brightness.dark);
    final t = buildTheme(p, Brightness.dark);
    expect(t.colorScheme.brightness, Brightness.dark);
    expect(t.colorScheme.primary, p.accent);
    expect(t.colorScheme.onPrimary, p.onAccent);
    expect(t.colorScheme.surface, p.background);
    expect(t.colorScheme.surfaceContainer, p.surface);
    expect(t.colorScheme.onSurface, p.text);
    expect(t.colorScheme.onSurfaceVariant, p.muted);
    expect(t.scaffoldBackgroundColor, p.background);
  });

  test('light theme uses light tokens', () {
    final p = Palettes.of(PaletteId.ember, Brightness.light);
    expect(
      buildTheme(p, Brightness.light).colorScheme.surface,
      const Color(0xFFFBF7F1),
    );
  });

  test('notices (snackbars) use the palette instead of the default light bar, in dark and light', () {
    for (final b in Brightness.values) {
      final p = Palettes.of(PaletteId.violet, b);
      final sb = buildTheme(p, b).snackBarTheme;
      expect(sb.backgroundColor, p.surface, reason: b.name);
      expect(sb.contentTextStyle?.color, p.text, reason: b.name);
      expect(sb.actionTextColor, p.accent, reason: b.name);
      expect(sb.behavior, SnackBarBehavior.floating, reason: b.name);
    }
  });
}
