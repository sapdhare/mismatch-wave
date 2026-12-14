import '../core/models.dart';
import 'palettes.dart';

/// Spec section 3, "Genre-based color". Pure and deterministic; caching happens in the UI layer.
abstract final class GenrePalette {
  // Checked in this order: the first list with a whole-word hit wins.
  static const _keywords = <PaletteId, List<String>>{
    PaletteId.ember: [
      'lo-fi',
      'lofi',
      'lo fi',
      'jazz',
      'soul',
      'r&b',
      'rnb',
      'blues',
      'acoustic',
      'folk',
      'country',
      'classical',
      'bollywood',
      'ghazal',
    ],
    PaletteId.ocean: [
      'ambient',
      'chill',
      'chillout',
      'electronic',
      'house',
      'deep',
      'piano',
      'study',
      'focus',
      'instrumental',
      'podcast',
    ],
    PaletteId.violet: [
      'pop',
      'hip-hop',
      'hip hop',
      'hiphop',
      'rap',
      'edm',
      'dance',
      'synthwave',
      'k-pop',
      'kpop',
      'rock',
      'metal',
      'punjabi',
    ],
  };

  static final _patterns = {
    for (final e in _keywords.entries)
      e.key: RegExp(
        '(?:^|[^a-z0-9])(?:${e.value.map(RegExp.escape).join('|')})(?:\$|[^a-z0-9])',
        caseSensitive: false,
      ),
  };

  static PaletteId? fromText(String text) {
    for (final id in [PaletteId.ember, PaletteId.ocean, PaletteId.violet]) {
      if (_patterns[id]!.hasMatch(text)) return id;
    }
    return null;
  }

  static PaletteId? fromHue(double hue, double saturation) {
    if (saturation < 0.2) return null;
    final h = hue % 360;
    if (h <= 60 || h >= 330) return PaletteId.ember;
    if (h >= 150 && h <= 260) return PaletteId.ocean;
    if (h > 260 && h < 330) return PaletteId.violet;
    return null;
  }

  /// Steps 1–2 only (genre/tags, then title/artist). null = needs the album-art step.
  static PaletteId? fromTrackText(Track t) =>
      fromText([t.genre ?? '', ...t.tags].join(' , ')) ??
      fromText('${t.title} ${t.artist}');

  static PaletteId pick(Track t, {double? artHue, double? artSaturation}) =>
      fromTrackText(t) ??
      (artHue == null ? null : fromHue(artHue, artSaturation ?? 1)) ??
      PaletteId.violet;
}
