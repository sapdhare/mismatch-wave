import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/taste/languages.dart';
import 'package:mismatch_wave/taste/recommender.dart';

Track song(int i) => Track(
  source: SourceId.youtube,
  id: 'id$i',
  title: 'Song number $i',
  artist: 'Artist $i',
  url: 'u',
  duration: const Duration(minutes: 3),
);

void main() {
  test('Hindi and English read YouTube charts; languages without one search', () {
    expect(topQuery(languageById('hindi')!), startsWith('chart:PL'));
    expect(topQuery(languageById('english')!), startsWith('chart:PL'));
    expect(topQuery(languageById('marathi')!), 'top marathi songs');
  });

  test('the four stations keep their names and each has several searches to vary', () {
    final s = stationsOf(languageById('hindi')!);
    expect(s.map((e) => e.$1), ['Hindi radio', 'Retro Hindi', 'Hindi romance', 'Hindi party']);
    for (final (_, queries) in s) {
      expect(queries.toSet().length, greaterThanOrEqualTo(5));
      expect(queries.every((q) => q.contains('hindi')), isTrue);
    }
  });

  group('Discover', () {
    final pool = [for (var i = 0; i < 40; i++) song(i)];
    final d1 = DateTime(2026, 10, 21);

    test('ten songs, the same order within a day, a different order the next day', () {
      List<String> deck(DateTime d) => discoverDeck(pool, seen: {}, blocked: (_) => false, now: d).map((t) => t.key).toList();
      expect(deck(d1), hasLength(10));
      expect(deck(d1), deck(d1));
      expect(deck(DateTime(2026, 10, 22)), isNot(deck(d1)));
    });

    test('songs shown before, skipped or played lately never come back', () {
      final first = discoverDeck(pool, seen: {}, blocked: (_) => false, now: d1);
      final next = discoverDeck(
        pool,
        seen: {for (final t in first) t.key},
        blocked: (t) => t.id == 'id0',
        now: d1,
      );
      expect(next, hasLength(10));
      expect(next.map((t) => t.key).toSet().intersection(first.map((t) => t.key).toSet()), isEmpty);
      expect(next.any((t) => t.id == 'id0'), isFalse);
    });

    test('when everything has been shown the cycle starts again instead of an empty deck', () {
      final all = {for (final t in pool) t.key};
      expect(discoverDeck(pool, seen: all, blocked: (_) => false, now: d1), hasLength(10));
    });

    test('the searches change angle from day to day', () {
      final a = discoverQueries(['hindi'], ['Arijit Singh'], d1);
      final b = discoverQueries(['hindi'], ['Arijit Singh'], DateTime(2026, 10, 22));
      expect(a, isNot(b));
      expect(a, contains('new hindi songs'));
      expect(a, contains('new Arijit Singh songs'));
    });
  });
}
