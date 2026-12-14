import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/library/playlist_import.dart';

Track yt(String id, String title, String artist, {int secs = 200}) => Track(
  source: SourceId.youtube,
  id: id,
  title: title,
  artist: artist,
  url: 'u',
  duration: Duration(seconds: secs),
);

const spotifyEmbed =
    '<html><script id="__NEXT_DATA__" type="application/json">'
    '{"props":{"pageProps":{"state":{"data":{"entity":{"name":"Today\'s Top Hits","trackList":['
    '{"title":"Patient Zero","subtitle":"Taylor Swift","duration":225868},'
    '{"title":"BbY WOW","subtitle":"KAROL G, Judeline","duration":225834},'
    '{"title":"Nowhere Song","subtitle":"Nobody","duration":200000}'
    ']}}}}}}</script></html>';

const saavnJson =
    '{"title":"Trending Today","list":['
    '{"title":"Saathiya","more_info":{"duration":"193","artistMap":{"primary_artists":[{"name":"Darshan Raval"}]}}},'
    '{"title":"Tum &amp; Main &quot;Live&quot;","more_info":{"duration":"290","artistMap":{"primary_artists":[{"name":"Pritam"},{"name":"Shalmali"}]}}}'
    ']}';

void main() {
  group('parsePlaylistLink', () {
    test('YouTube: a watch_videos link carries the song ids', () {
      final l = parsePlaylistLink(
        'https://www.youtube.com/watch_videos?video_ids=YAmQlYam4yo,jLHpTVLifMk,ZXEC0IrOWGk',
      );
      expect(
        l,
        isA<YouTubeVideosLink>().having((l) => l.ids, 'ids', [
          'YAmQlYam4yo',
          'jLHpTVLifMk',
          'ZXEC0IrOWGk',
        ]),
      );
    });
    test('YouTube and YouTube Music playlists and albums', () {
      for (final u in [
        'https://www.youtube.com/playlist?list=PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i',
        'https://youtube.com/watch?v=YAmQlYam4yo&list=PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i&index=2',
        'https://music.youtube.com/playlist?list=PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i&si=abc',
      ]) {
        expect(
          parsePlaylistLink(u),
          isA<YouTubePlaylistLink>().having(
            (l) => l.listId,
            'list',
            'PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i',
          ),
          reason: u,
        );
      }
    });
    test('Spotify playlists and albums, also inside shared text', () {
      expect(
        parsePlaylistLink(
          'Listen: https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=x1y2 on Spotify',
        ),
        isA<SpotifyLink>().having(
          (l) => l.path,
          'path',
          'playlist/37i9dQZF1DXcBWIGoYBM5M',
        ),
      );
      expect(
        parsePlaylistLink(
          'https://open.spotify.com/intl-de/album/4aawyAB9vmqN3uQ7FjRGTy',
        ),
        isA<SpotifyLink>().having(
          (l) => l.path,
          'path',
          'album/4aawyAB9vmqN3uQ7FjRGTy',
        ),
      );
    });
    test('JioSaavn featured and user playlists and albums', () {
      expect(
        parsePlaylistLink(
          'https://www.jiosaavn.com/featured/trending-today/I3kvhipIy73uCJW60TJk1Q__',
        ),
        isA<SaavnLink>()
            .having((l) => l.type, 'type', 'playlist')
            .having((l) => l.token, 'token', 'I3kvhipIy73uCJW60TJk1Q__'),
      );
      expect(
        parsePlaylistLink('https://www.jiosaavn.com/album/animal/Ew7cdnCc7bI_'),
        isA<SaavnLink>()
            .having((l) => l.type, 'type', 'album')
            .having((l) => l.token, 'token', 'Ew7cdnCc7bI_'),
      );
    });
    test('a pasted list of song links (one per line) is a playlist: in order, no duplicates, others skipped', () {
      const block =
          'https://www.youtube.com/watch?v=NmGQuqTJhyc\n'
          'https://youtu.be/Ez1KGQqGFUU?si=x\n'
          'https://framatube.org/videos/watch/4294a720-f263-4ea4-9392-cf9cea4d5277\n'
          'https://www.youtube.com/shorts/rVYbguORmT4\n'
          'https://music.youtube.com/watch?v=MVAGbswi-yE&feature=share\n'
          'https://www.youtube.com/watch?v=NmGQuqTJhyc\n';
      expect(
        parsePlaylistLink(block),
        isA<YouTubeVideosLink>().having((l) => l.ids, 'ids', [
          'NmGQuqTJhyc',
          'Ez1KGQqGFUU',
          'rVYbguORmT4',
          'MVAGbswi-yE',
        ]),
      );
    });
    test('a pasted list longer than the limit keeps the first 500 songs', () {
      final block = [
        for (var i = 0; i < 520; i++)
          'https://www.youtube.com/watch?v=${'a${i.toString().padLeft(10, '0')}'}',
      ].join('\n');
      expect(
        (parsePlaylistLink(block)! as YouTubeVideosLink).ids,
        hasLength(importLimit),
      );
    });
    test('anything else is not a playlist', () {
      for (final u in [
        'hello',
        'https://www.youtube.com/watch?v=YAmQlYam4yo',
        'https://example.com/playlist?list=x',
        '',
      ]) {
        expect(parsePlaylistLink(u), isNull, reason: u);
      }
    });
  });

  test('Spotify embed page: name and songs', () {
    final (name, songs) = spotifyEmbedSongs(spotifyEmbed);
    expect(name, "Today's Top Hits");
    expect(songs.map((s) => '${s.artist} - ${s.title}'), [
      'Taylor Swift - Patient Zero',
      'KAROL G - BbY WOW',
      'Nobody - Nowhere Song',
    ]);
    expect(songs.first.duration, const Duration(milliseconds: 225868));
    expect(spotifyEmbedSongs('<html>no data</html>').$2, isEmpty);
  });

  test('JioSaavn answer: name and songs, HTML entities decoded', () {
    final (name, songs) = saavnSongs(saavnJson);
    expect(name, 'Trending Today');
    expect(songs.map((s) => '${s.artist} - ${s.title}'), [
      'Darshan Raval - Saathiya',
      'Pritam - Tum & Main "Live"',
    ]);
    expect(songs.first.duration, const Duration(seconds: 193));
    expect(saavnSongs('junk').$2, isEmpty);
  });

  group('PlaylistImporter', () {
    final calls = <String>[];
    PlaylistImporter importer({Map<String, List<Track>> results = const {}}) =>
        PlaylistImporter(
          youtubeVideos: (ids, onProgress) async {
            calls.add('videos:${ids.length}');
            for (var i = 1; i <= ids.length; i++) {
              onProgress?.call(i, ids.length);
            }
            return (null, [for (final id in ids) yt(id, 'Song $id', 'Artist')]);
          },
          youtubePlaylist: (list) async {
            calls.add('playlist:$list');
            return ('My list', [yt('a', 'A', 'X')]);
          },
          getText: (url) async {
            calls.add('get:${url.host}');
            return url.host.contains('spotify') ? spotifyEmbed : saavnJson;
          },
          search: (q) async => results[q] ?? const [],
        );
    setUp(calls.clear);

    test('a YouTube videos link imports those exact songs, no searching, with progress', () async {
      final progress = <int>[];
      final r = await importer().run(
        YouTubeVideosLink(['a', 'b', 'c']),
        onProgress: (d, t) => progress.add(d),
      );
      expect(progress.last, 3);
      expect(r.tracks.map((t) => t.id), ['a', 'b', 'c']);
      expect(r.missed, 0);
      expect(calls, ['videos:3']);
    });

    test('Spotify songs are matched to YouTube; the best match wins, songs not found are counted', () async {
      final progress = <int>[];
      final r =
          await importer(
            results: {
              'Taylor Swift Patient Zero': [
                yt('wrong', 'Patient Zero (Slowed)', 'Fan', secs: 300),
                yt(
                  'ok1',
                  'Taylor Swift - Patient Zero',
                  'TaylorSwiftVEVO',
                  secs: 226,
                ),
              ],
              'KAROL G BbY WOW': [
                yt(
                  'ok2',
                  'KAROL G, Judeline - BbY WOW (Visualizer)',
                  'KAROL G',
                  secs: 226,
                ),
              ],
            },
          ).run(
            SpotifyLink('playlist/37i9dQZF1DXcBWIGoYBM5M'),
            onProgress: (done, total) => progress.add(done),
          );
      expect(r.name, "Today's Top Hits");
      expect(r.tracks.map((t) => t.id), ['ok1', 'ok2']);
      expect(r.missed, 1);
      expect(progress.last, 3);
    });

    test('JioSaavn songs are matched the same way', () async {
      final r = await importer(
        results: {
          'Darshan Raval Saathiya': [
            yt('s1', 'Saathiya | Darshan Raval', 'Darshan Raval', secs: 193),
          ],
        },
      ).run(SaavnLink('playlist', 'I3kvhipIy73uCJW60TJk1Q__'));
      expect(r.name, 'Trending Today');
      expect(r.tracks.single.id, 's1');
      expect(r.missed, 1);
      expect(calls.single, 'get:www.jiosaavn.com');
    });
  });

  test('a long JioSaavn playlist is read page by page, up to 500 songs', () async {
    final pages = <String>[];
    String page(int n) =>
        '{"title":"Big","list":[${[for (var i = 0; i < n; i++) '{"title":"S$i","more_info":{"duration":"200","artistMap":{"primary_artists":[{"name":"A"}]}}}'].join(',')}]}';
    final imp = PlaylistImporter(
      youtubeVideos: (_, _) async => (null, <Track>[]),
      youtubePlaylist: (_) async => (null, <Track>[]),
      getText: (u) async {
        pages.add(u.queryParameters['p']!);
        return page(100); // an endless playlist
      },
      search: (q) async => [yt(q, q, 'A')],
    );
    final r = await imp.run(SaavnLink('playlist', 'tok'));
    expect(r.tracks.length, importLimit);
    expect(pages, ['1', '2', '3', '4', '5']);
  });

  test('a short JioSaavn playlist stops after the last page', () async {
    final pages = <String>[];
    final imp = PlaylistImporter(
      youtubeVideos: (_, _) async => (null, <Track>[]),
      youtubePlaylist: (_) async => (null, <Track>[]),
      getText: (u) async {
        pages.add(u.queryParameters['p']!);
        return saavnJson; // 2 songs
      },
      search: (q) async => const [],
    );
    await imp.run(SaavnLink('playlist', 'tok'));
    expect(pages, ['1']);
  });
}
