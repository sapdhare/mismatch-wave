@Tags(['live'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';
import 'package:mismatch_wave/taste/languages.dart';

void main() {
  final yt = YouTubeSource();
  tearDownAll(yt.close);

  for (final l in languages.where((l) => l.chart != null)) {
    test('${l.label} weekly chart still has songs', () async {
      final (_, songs) = await yt.playlist(l.chart!, max: 100);
      expect(songs.length, greaterThanOrEqualTo(20), reason: '${l.label} chart ${l.chart}');
    }, timeout: const Timeout(Duration(seconds: 90)));
  }

  test('search suggestions answer for a partial word', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(suggestionsProvider('arijit'), (_, _) {}); // as the search screen does while it is open
    final s = await c.read(suggestionsProvider('arijit').future);
    expect(s, isNotEmpty);
    expect(s.first.toLowerCase(), contains('arijit'));
  });
}
