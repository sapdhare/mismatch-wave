import 'dart:convert';

import '../core/models.dart';
import '../sources/track_matcher.dart';
import '../taste/recommender.dart';

/// The most songs one import brings in. Spotify's public page shows only its first 100.
const importLimit = 500;

/// A link to a list of songs on another service.
sealed class PlaylistLink {}

/// Songs given by YouTube id: a `watch_videos?video_ids=a,b,c` link, or a pasted list of song links (one per line).
class YouTubeVideosLink extends PlaylistLink {
  YouTubeVideosLink(this.ids);
  final List<String> ids;
}

/// YouTube / YouTube Music playlist or album (`list=`).
class YouTubePlaylistLink extends PlaylistLink {
  YouTubePlaylistLink(this.listId);
  final String listId;
}

/// `playlist/<id>` or `album/<id>` on open.spotify.com.
class SpotifyLink extends PlaylistLink {
  SpotifyLink(this.path);
  final String path;
}

class SaavnLink extends PlaylistLink {
  SaavnLink(this.type, this.token);
  final String type; // playlist | album
  final String token;
}

final _url = RegExp(r'https?://\S+');
final _spotifyPath = RegExp(
  r'/(?:intl-[a-z-]+/)?(playlist|album)/([A-Za-z0-9]+)',
);
final _videoIdShape = RegExp(r'^[A-Za-z0-9_-]{11}$');

String? _videoId(Uri u, String host) {
  final id = switch (u.pathSegments) {
    _ when host == 'youtu.be' => u.pathSegments.firstOrNull,
    ['watch'] => u.queryParameters['v'],
    ['shorts' || 'live', final id, ...] => id,
    _ => null,
  };
  return id != null && _videoIdShape.hasMatch(id) ? id : null;
}

/// Finds a playlist link anywhere in [text] (shared text often wraps the link in words), or a list of 2+ YouTube
/// song links (in order, no duplicates, up to [importLimit]). null if there is neither.
PlaylistLink? parsePlaylistLink(String text) {
  final songIds = <String>{};
  for (final m in _url.allMatches(text)) {
    final u = Uri.tryParse(m.group(0)!);
    if (u == null) continue;
    final host = u.host.replaceFirst(RegExp(r'^(www|m)\.'), '');
    if (host == 'youtube.com' ||
        host == 'music.youtube.com' ||
        host == 'youtu.be') {
      final ids = u.queryParameters['video_ids'];
      if (u.path == '/watch_videos' && ids != null && ids.isNotEmpty)
        return YouTubeVideosLink(ids.split(','));
      final list = u.queryParameters['list'];
      if (list != null && list.isNotEmpty) return YouTubePlaylistLink(list);
      final id = _videoId(u, host);
      if (id != null) songIds.add(id);
    } else if (host == 'open.spotify.com') {
      final s = _spotifyPath.firstMatch(u.path);
      if (s != null) return SpotifyLink('${s.group(1)}/${s.group(2)}');
    } else if (host == 'jiosaavn.com' && u.pathSegments.length >= 2) {
      final type = u.pathSegments.first == 'album' ? 'album' : 'playlist';
      return SaavnLink(type, u.pathSegments.last);
    }
  }
  return songIds.length >= 2
      ? YouTubeVideosLink(songIds.take(importLimit).toList())
      : null;
}

/// A song known only by name (Spotify, JioSaavn); it is found on YouTube to be played.
class SongRef {
  const SongRef(this.title, this.artist, this.duration);
  final String title;
  final String artist;
  final Duration? duration;
}

Iterable<Object?> _find(Object? o, String key) sync* {
  if (o is Map) {
    for (final e in o.entries) {
      if (e.key == key) yield e.value;
      yield* _find(e.value, key);
    }
  } else if (o is List) {
    for (final x in o) {
      yield* _find(x, key);
    }
  }
}

String _firstArtist(String s) => s.split(',').first.trim();

/// The songs on a Spotify embed page (`open.spotify.com/embed/playlist/<id>`), no account needed.
(String?, List<SongRef>) spotifyEmbedSongs(String html) {
  try {
    final json = RegExp(
      r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
      dotAll: true,
    ).firstMatch(html)!.group(1)!;
    final data = jsonDecode(json);
    final entity = _find(data, 'entity').whereType<Map>().first;
    return (
      entity['name'] as String?,
      [
        for (final t
            in (entity['trackList'] as List? ?? const []).whereType<Map>())
          if (t['title'] is String)
            SongRef(
              t['title'] as String,
              _firstArtist(t['subtitle'] as String? ?? ''),
              t['duration'] is int
                  ? Duration(milliseconds: t['duration'] as int)
                  : null,
            ),
      ],
    );
  } catch (_) {
    return (null, const []);
  }
}

String _unescape(String s) => s
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

/// The songs in a JioSaavn API answer (`api.php?__call=webapi.get`).
(String?, List<SongRef>) saavnSongs(String body) {
  try {
    final d = jsonDecode(body) as Map;
    return (
      d['title'] is String ? _unescape(d['title'] as String) : null,
      [
        for (final s in (d['list'] as List? ?? const []).whereType<Map>())
          if (s['title'] is String)
            SongRef(
              _unescape(s['title'] as String),
              _unescape(
                ((((s['more_info'] as Map?)?['artistMap']
                                        as Map?)?['primary_artists']
                                    as List?)
                                ?.firstOrNull
                            as Map?)?['name']
                        as String? ??
                    '',
              ),
              switch (int.tryParse(
                '${(s['more_info'] as Map?)?['duration']}',
              )) {
                final int secs => Duration(seconds: secs),
                _ => null,
              },
            ),
      ],
    );
  } catch (_) {
    return (null, const []);
  }
}

class ImportResult {
  const ImportResult(this.name, this.tracks, this.missed);
  final String? name;
  final List<Track> tracks;

  /// Songs that could not be found on YouTube.
  final int missed;
}

/// Turns a [PlaylistLink] into playable songs. The network calls are passed in, so this is testable without them.
class PlaylistImporter {
  PlaylistImporter({
    required this.youtubeVideos,
    required this.youtubePlaylist,
    required this.getText,
    required this.search,
  });

  final Future<(String?, List<Track>)> Function(
    List<String> ids,
    void Function(int done, int total)? onProgress,
  )
  youtubeVideos;
  final Future<(String?, List<Track>)> Function(String listId) youtubePlaylist;
  final Future<String> Function(Uri url) getText;
  final Future<List<Track>> Function(String query) search;

  Future<ImportResult> run(
    PlaylistLink link, {
    void Function(int done, int total)? onProgress,
  }) async {
    switch (link) {
      case YouTubeVideosLink(:final ids):
        final (name, tracks) = await youtubeVideos(ids, onProgress);
        return ImportResult(name, tracks, ids.length - tracks.length);
      case YouTubePlaylistLink(:final listId):
        final (name, tracks) = await youtubePlaylist(listId);
        return ImportResult(name, tracks, 0);
      case SpotifyLink(:final path):
        final (name, songs) = spotifyEmbedSongs(
          await getText(Uri.parse('https://open.spotify.com/embed/$path')),
        );
        return _match(name, songs, onProgress);
      case SaavnLink(:final type, :final token):
        // Pages of 100 until a short page (the end) or the import limit.
        String? name;
        final songs = <SongRef>[];
        for (var page = 1; songs.length < importLimit; page++) {
          final (n, got) = saavnSongs(
            await getText(
              Uri.https('www.jiosaavn.com', '/api.php', {
                '__call': 'webapi.get',
                'token': token,
                'type': type,
                'p': '$page',
                'n': '100',
                'includeMetaTags': '0',
                'ctx': 'web6dot0',
                'api_version': '4',
                '_format': 'json',
                '_marker': '0',
              }),
            ),
          );
          name ??= n;
          songs.addAll(got);
          if (got.length < 100) break;
        }
        return _match(name, songs.take(importLimit).toList(), onProgress);
    }
  }

  Future<ImportResult> _match(
    String? name,
    List<SongRef> songs,
    void Function(int, int)? onProgress,
  ) async {
    final found = List<Track?>.filled(songs.length, null);
    var done = 0;
    // A few searches at a time: fast enough for 100 songs without hammering YouTube.
    for (var start = 0; start < songs.length; start += 5) {
      await Future.wait([
        for (var i = start; i < start + 5 && i < songs.length; i++)
          () async {
            found[i] = await _find1(songs[i]);
            onProgress?.call(++done, songs.length);
          }(),
      ]);
    }
    final tracks = found.nonNulls.toList();
    return ImportResult(name, tracks, songs.length - tracks.length);
  }

  Future<Track?> _find1(SongRef s) async {
    final List<Track> results;
    try {
      results = await search('${s.artist} ${s.title}'.trim());
    } catch (_) {
      return null; // one failed search skips one song, not the import
    }
    final wanted = Track(
      source: SourceId.soundcloud,
      id: 'import',
      title: s.title,
      artist: s.artist,
      url: '',
      duration: s.duration,
    );
    // ponytail: best name+length match, else YouTube's first real song of about the right length.
    return TrackMatcher.bestMatch(wanted, results)?.track ??
        results
            .where(
              (t) =>
                  isSong(t) &&
                  (t.duration == null ||
                      s.duration == null ||
                      (t.duration! - s.duration!).abs() <
                          const Duration(seconds: 20)),
            )
            .firstOrNull;
  }
}
