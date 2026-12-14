@Tags(['live'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';

// The user's own link (50 ids) and a public YouTube playlist.
const userLink = [
  'YAmQlYam4yo',
  'jLHpTVLifMk',
  'ZXEC0IrOWGk',
  'YsnQWIehKf8',
  'mVw5MJW9RH0',
  'dSwXa6_O2sQ',
  'hItwPfLlNCU',
  'MVYuz_sLp_Y',
  'WaF7do4-RzY',
  'OP1zyQdGfp8',
  'NO-QRVPSpJ0',
  'eb7jLoU9x64',
  'nT5abXqj1As',
  '1so934vTl3E',
  'FQ7xe-bXiRk',
  '18of6cp7PjI',
  'SXg2XUr6sa4',
  'WBGFAYaNPjU',
  'GR5huwvhDtI',
  '7RMZnO-K9_s',
  '0aUFjV_6nnI',
  '3XShkcOze3s',
  'V1H9Qg1RkFQ',
  'stergrN1B7w',
  'RDN-uSO8boY',
  'ddyQ0jD3RdE',
  '5e8z6GJoF5M',
  '9lhYFSRYNiU',
  'fon6ypzQNNY',
  'w22-yGmKeng',
  'ULqWMlZaIv4',
  'NC-9HaQB2cU',
  'eni2joMiJ9k',
  'TWcSSDtSz0o',
  'TO_kSckiLUI',
  'b4_Vxy6_tvs',
  'bVEN1GwSjss',
  'N5YkSzS35U4',
  'KJJU2MAb04A',
  'NTSXKum2cQo',
  'y8KGg-kZzcw',
  '56LyFDYYyNw',
  'WJnvAwkyMMg',
  'a8yvOZNefb8',
  'NtSBJoO-pqg',
  '9alCtTJu5_Y',
  '8sAN4BmbW2A',
  'iN8LTxG4jE0',
  'HY5pWfc5o6w',
  'd5cs-ADcHkA',
];

void main() {
  // Checked 2026-09-28: only 14 of these 50 videos still exist (YouTube itself reports the rest unavailable).
  test(
    'a watch_videos link imports every song that still exists, in order',
    () async {
      final yt = YouTubeSource();
      try {
        final (_, tracks) = await yt.videos(userLink);
        // ignore: avoid_print
        print(
          'LIVE videos: ${tracks.length} songs, first: ${tracks.first.title}',
        );
        expect(tracks.length, greaterThanOrEqualTo(10));
        final positions = [for (final t in tracks) userLink.indexOf(t.id)];
        expect(
          positions,
          [...positions]..sort(),
          reason: 'same order as the link',
        );
        expect(tracks.every((t) => t.title.isNotEmpty), isTrue);
      } finally {
        yt.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test('a YouTube playlist link imports its name and songs', () async {
    final yt = YouTubeSource();
    try {
      final (name, tracks) = await yt.playlist(YouTubeSource.chartPlaylistId);
      // ignore: avoid_print
      print('LIVE playlist: "$name" ${tracks.length} songs');
      expect(tracks.length, greaterThanOrEqualTo(20));
    } finally {
      yt.close();
    }
  }, timeout: const Timeout(Duration(seconds: 60)));

  // 453 entries, but YouTube hides ~93 unavailable ones ("Unavailable videos are hidden"): 352 playable songs.
  test('a long YouTube playlist imports every playable song, well past the old 200', () async {
    final yt = YouTubeSource();
    try {
      final (name, tracks) = await yt.playlist(
        'PLqk7-nJei7COAX-nf11fViRA1cp6E_dV3',
      );
      // ignore: avoid_print
      print(
        'LIVE long playlist: "$name" ${tracks.length} songs; last: ${tracks.last.title}',
      );
      expect(tracks.length, greaterThanOrEqualTo(340));
      expect(
        tracks.map((t) => t.id).toSet().length,
        tracks.length,
        reason: 'no duplicates',
      );
    } finally {
      yt.close();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
