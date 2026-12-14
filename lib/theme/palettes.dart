import 'dart:math' as math;

import 'package:flutter/material.dart';

enum PaletteId {
  ember('Warm Ember'),
  ocean('Deep Ocean'),
  violet('Violet Wave');

  const PaletteId(this.label);
  final String label;
}

@immutable
class PaletteTokens {
  const PaletteTokens({
    required this.background,
    required this.surface,
    required this.accent,
    required this.onAccent,
    required this.text,
    required this.muted,
  });

  final Color background;
  final Color surface;
  final Color accent;
  final Color onAccent;
  final Color text;
  final Color muted;

  static PaletteTokens lerp(PaletteTokens a, PaletteTokens b, double t) =>
      PaletteTokens(
        background: Color.lerp(a.background, b.background, t)!,
        surface: Color.lerp(a.surface, b.surface, t)!,
        accent: Color.lerp(a.accent, b.accent, t)!,
        onAccent: Color.lerp(a.onAccent, b.onAccent, t)!,
        text: Color.lerp(a.text, b.text, t)!,
        muted: Color.lerp(a.muted, b.muted, t)!,
      );
}

abstract final class Palettes {
  static const _dark = {
    PaletteId.ember: PaletteTokens(
      background: Color(0xFF15120E),
      surface: Color(0xFF221D17),
      accent: Color(0xFFF2A93B),
      onAccent: Color(0xFF2A1A03),
      text: Color(0xFFEDE6DC),
      muted: Color(0xFFA0968A),
    ),
    PaletteId.ocean: PaletteTokens(
      background: Color(0xFF0F1419),
      surface: Color(0xFF1A2129),
      accent: Color(0xFF4FD1C5),
      onAccent: Color(0xFF062320),
      text: Color(0xFFE6E9EC),
      muted: Color(0xFF8B96A1),
    ),
    PaletteId.violet: PaletteTokens(
      background: Color(0xFF121019),
      surface: Color(0xFF1D1A28),
      accent: Color(0xFFA78BFA),
      onAccent: Color(0xFF1A1036),
      text: Color(0xFFE9E6F0),
      muted: Color(0xFF958FA6),
    ),
  };

  static const _light = {
    PaletteId.ember: PaletteTokens(
      background: Color(0xFFFBF7F1),
      surface: Color(0xFFF3ECE1),
      accent: Color(0xFFA15C00),
      onAccent: Color(0xFFFFFFFF),
      text: Color(0xFF231B12),
      muted: Color(0xFF6F6456),
    ),
    PaletteId.ocean: PaletteTokens(
      background: Color(0xFFF4F8F9),
      surface: Color(0xFFE6EEF1),
      accent: Color(0xFF0F766E),
      onAccent: Color(0xFFFFFFFF),
      text: Color(0xFF0F1A1F),
      muted: Color(0xFF5B6B74),
    ),
    PaletteId.violet: PaletteTokens(
      background: Color(0xFFF7F5FB),
      surface: Color(0xFFEEEAF6),
      accent: Color(0xFF6D4FD8),
      onAccent: Color(0xFFFFFFFF),
      text: Color(0xFF1C1830),
      muted: Color(0xFF6B6480),
    ),
  };

  static PaletteTokens of(PaletteId id, Brightness b) =>
      (b == Brightness.dark ? _dark : _light)[id]!;
}

/// WCAG 2.1 contrast ratio, 1..21.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
