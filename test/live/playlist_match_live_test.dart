@Tags(['live', 'heavy'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mismatch_wave/library/playlist_import.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';

// Spotify and JioSaavn playlists (50 songs each) matched to YouTube, as the app does it.
void main() {
  for (final link in [
    'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M',
    'https://www.jiosaavn.com/featured/trending-today/I3kvhipIy73uCJW60TJk1Q__',
  ]) {
    test('import $link', () async {
      final yt = YouTubeSource();
      try {
        final importer = PlaylistImporter(
          youtubeVideos: yt.videos,
          youtubePlaylist: (l) => yt.playlist(l),
          getText: (u) async => utf8.decode(
            (await http.get(
              u,
              headers: const {'User-Agent': 'Mozilla/5.0'},
            )).bodyBytes,
          ),
          search: yt.search,
        );
        final r = await importer.run(parsePlaylistLink(link)!);
        // ignore: avoid_print
        print(
          'LIVE "${r.name}": ${r.tracks.length} found, ${r.missed} missed; e.g. ${r.tracks.take(3).map((t) => t.title).join(' / ')}',
        );
        expect(r.tracks.length, greaterThanOrEqualTo(40));
      } finally {
        yt.close();
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
