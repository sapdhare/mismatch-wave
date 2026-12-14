import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/theme/palettes.dart';

void main() {
  test('contrastRatio matches WCAG reference values', () {
    expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.01));
    expect(contrastRatio(Colors.white, Colors.white), closeTo(1, 0.01));
  });

  test('spec colors are used verbatim', () {
    final v = Palettes.of(PaletteId.violet, Brightness.dark);
    expect(v.background, const Color(0xFF121019));
    expect(v.surface, const Color(0xFF1D1A28));
    expect(v.accent, const Color(0xFFA78BFA));
    expect(v.text, const Color(0xFFE9E6F0));
    expect(v.muted, const Color(0xFF958FA6));
    expect(
      Palettes.of(PaletteId.ember, Brightness.light).accent,
      const Color(0xFFA15C00),
    );
  });

  for (final b in Brightness.values) {
    for (final id in PaletteId.values) {
      test('${id.name}/${b.name}: text pairs reach WCAG AA 4.5:1', () {
        final p = Palettes.of(id, b);
        final pairs = {
          'text/background': (p.text, p.background),
          'text/surface': (p.text, p.surface),
          'muted/background': (p.muted, p.background),
          'muted/surface': (p.muted, p.surface),
          'onAccent/accent': (p.onAccent, p.accent),
          'accent/background': (p.accent, p.background),
        };
        pairs.forEach((name, pair) {
          expect(
            contrastRatio(pair.$1, pair.$2),
            greaterThanOrEqualTo(4.5),
            reason: name,
          );
        });
      });

      test(
        '${id.name}/${b.name}: accent on surface reaches 3:1 (icons, sliders)',
        () {
          final p = Palettes.of(id, b);
          expect(contrastRatio(p.accent, p.surface), greaterThanOrEqualTo(3.0));
        },
      );
    }
  }

  test('lerp blends every token', () {
    final a = Palettes.of(PaletteId.ember, Brightness.dark);
    final c = Palettes.of(PaletteId.ocean, Brightness.dark);
    expect(PaletteTokens.lerp(a, c, 0).accent, a.accent);
    expect(PaletteTokens.lerp(a, c, 1).background, c.background);
  });
}
