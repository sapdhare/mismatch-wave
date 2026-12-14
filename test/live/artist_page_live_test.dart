@Tags(['live', 'heavy'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';
import 'package:mismatch_wave/taste/recommender.dart';

// The artist page must be a real list: 50+ of the artist's own songs from the same searches the app runs.
void main() {
  for (final artist in ['Arijit Singh', 'Taylor Swift', 'Karan Aujla']) {
    test('artist page for $artist has 50+ original songs, most popular first', () async {
      final yt = YouTubeSource();
      try {
        final all = <Track>[];
        for (final q in artistQueries(artist)) {
          all.addAll(await yt.search(q, pages: 3));
        }
        final songs = originalsBy(artist, all);
        // ignore: avoid_print
        print(
          'LIVE $artist: ${songs.length} originals from ${all.length} results; top: ${songs.take(3).map((t) => '${t.title.split('|').first.trim()} (${t.views})').join(', ')}',
        );
        expect(songs.length, greaterThanOrEqualTo(50));
        expect(songs.first.views, greaterThan(songs.last.views ?? 0));
      } finally {
        yt.close();
      }
    });
  }
}
