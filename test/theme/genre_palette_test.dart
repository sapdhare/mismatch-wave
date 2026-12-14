import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/theme/genre_palette.dart';
import 'package:mismatch_wave/theme/palettes.dart';

Track t({
  String title = 'Song',
  String artist = 'Someone',
  String? genre,
  List<String> tags = const [],
}) => Track(
  source: SourceId.youtube,
  id: title,
  title: title,
  artist: artist,
  url: 'u',
  genre: genre,
  tags: tags,
);

void main() {
  group('step 1: genre and tags win', () {
    test('genre field', () {
      expect(GenrePalette.pick(t(genre: 'Jazz')), PaletteId.ember);
      expect(GenrePalette.pick(t(genre: 'Deep House')), PaletteId.ocean);
      expect(GenrePalette.pick(t(genre: 'Hip-hop & Rap')), PaletteId.violet);
    });
    test('tags', () {
      expect(GenrePalette.pick(t(tags: ['ambient', 'drone'])), PaletteId.ocean);
      expect(GenrePalette.pick(t(tags: ['R&B'])), PaletteId.ember);
    });
    test('genre beats a conflicting title keyword', () {
      expect(
        GenrePalette.pick(t(title: 'Pop Song', genre: 'Classical')),
        PaletteId.ember,
      );
    });
  });

  group('step 2: title and artist keywords (whole word)', () {
    test('title keyword', () {
      expect(
        GenrePalette.pick(t(title: 'lofi hip hop radio - beats to relax')),
        PaletteId.ember,
      );
      expect(GenrePalette.pick(t(title: 'Deep Focus Piano')), PaletteId.ocean);
      expect(
        GenrePalette.pick(t(title: 'Best Punjabi Songs 2026')),
        PaletteId.violet,
      );
    });
    test('artist keyword', () {
      expect(GenrePalette.pick(t(artist: 'Jazz Café Radio')), PaletteId.ember);
    });
    test('does not match inside other words', () {
      // "popcorn" must not match "pop", "rapture" must not match "rap"
      expect(GenrePalette.fromText('Popcorn Rapture'), isNull);
    });
    test('first matching list wins: ember, then ocean, then violet', () {
      expect(GenrePalette.fromText('lofi hip hop'), PaletteId.ember);
      expect(GenrePalette.fromText('chill pop'), PaletteId.ocean);
    });
  });

  group('step 3: album-art hue', () {
    test('warm hues pick ember', () {
      expect(GenrePalette.fromHue(20, 0.8), PaletteId.ember);
      expect(GenrePalette.fromHue(345, 0.8), PaletteId.ember);
      expect(GenrePalette.fromHue(0, 0.8), PaletteId.ember);
      expect(GenrePalette.fromHue(60, 0.8), PaletteId.ember);
    });
    test('cool hues pick ocean', () {
      expect(GenrePalette.fromHue(150, 0.8), PaletteId.ocean);
      expect(GenrePalette.fromHue(210, 0.8), PaletteId.ocean);
      expect(GenrePalette.fromHue(260, 0.8), PaletteId.ocean);
    });
    test('purple and pink pick violet', () {
      expect(GenrePalette.fromHue(261, 0.8), PaletteId.violet);
      expect(GenrePalette.fromHue(300, 0.8), PaletteId.violet);
      expect(GenrePalette.fromHue(329, 0.8), PaletteId.violet);
    });
    test('green-yellow and grayish art fall through', () {
      expect(GenrePalette.fromHue(100, 0.8), isNull);
      expect(GenrePalette.fromHue(20, 0.1), isNull);
    });
    test('pick uses hue only when text gives nothing', () {
      expect(
        GenrePalette.pick(t(), artHue: 200, artSaturation: 0.7),
        PaletteId.ocean,
      );
      expect(
        GenrePalette.pick(t(genre: 'jazz'), artHue: 200, artSaturation: 0.7),
        PaletteId.ember,
      );
    });
  });

  test('step 4: violet by default', () {
    expect(GenrePalette.pick(t()), PaletteId.violet);
    expect(
      GenrePalette.pick(t(), artHue: 100, artSaturation: 0.9),
      PaletteId.violet,
    );
  });
}
