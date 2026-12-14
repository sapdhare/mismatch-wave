import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../../core/models.dart';
import '../stream_selector.dart';

Object? jp(Object? o, String path) {
  for (final k in path.split('/')) {
    if (o is Map) {
      o = o[k];
    } else if (o is List) {
      final i = int.tryParse(k);
      o = (i != null && i < o.length) ? o[i] : null;
    } else {
      return null;
    }
  }
  return o;
}

void _collect(Object? o, String key, List<Map> out) {
  if (o is Map) {
    for (final e in o.entries) {
      if (e.key == key && e.value is Map) out.add(e.value as Map);
      _collect(e.value, key, out);
    }
  } else if (o is List) {
    for (final x in o) {
      _collect(x, key, out);
    }
  }
}

Duration? parseClock(String? s) {
  if (s == null || s.isEmpty) return null;
  final parts = s.trim().split(':').map(int.tryParse).toList();
  if (parts.isEmpty || parts.any((p) => p == null)) return null;
  var secs = 0;
  for (final p in parts) {
    secs = secs * 60 + p!;
  }
  return Duration(seconds: secs);
}

Track youtubeTrack({
  required String id,
  required String title,
  required String author,
  Duration? duration,
  int? views,
}) => Track(
  source: SourceId.youtube,
  id: id,
  title: title,
  artist: author,
  url: 'https://www.youtube.com/watch?v=$id',
  artworkUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
  duration: duration,
  views: views,
);

Map<String, dynamic>? extractInitialData(String html) {
  final m = RegExp(
    r'var ytInitialData\s*=\s*(\{.+?\});</script>',
    dotAll: true,
  ).firstMatch(html);
  if (m == null) return null;
  return json.decode(m[1]!) as Map<String, dynamic>;
}

List<Track> tracksFromLockups(Object? initialData) {
  final lockups = <Map>[];
  _collect(initialData, 'lockupViewModel', lockups);
  return [
    for (final l in lockups)
      if (jp(
            l,
            'rendererContext/commandContext/onTap/innertubeCommand/watchEndpoint/videoId',
          )
          case final String id)
        youtubeTrack(
          id: id,
          title:
              jp(l, 'metadata/lockupMetadataViewModel/title/content')
                  as String? ??
              '',
          author:
              jp(
                l,
                'metadata/lockupMetadataViewModel/metadata/contentMetadataViewModel/metadataRows/0/metadataParts/0/text/content',
              ) as String? ??
              '',
          duration: parseClock(
            jp(
                  l,
                  'contentImage/thumbnailViewModel/overlays/0/thumbnailBottomOverlayViewModel/badges/0/thumbnailBadgeViewModel/text',
                ) as String? ??
                jp(
                  l,
                  'contentImage/thumbnailViewModel/overlays/0/thumbnailOverlayBadgeViewModel/thumbnailBadges/0/thumbnailBadgeViewModel/text',
                ) as String?,
          ),
        ),
  ];
}

List<Track> tracksFromMix(Object? nextResponse, {required String seedId}) {
  final items =
      (jp(
        nextResponse,
        'contents/twoColumnWatchNextResults/playlist/playlist/contents',
      ) as List?) ??
      const [];
  return [
    for (final i in items)
      if (i case {'playlistPanelVideoRenderer': final Map v})
        if (v['videoId'] != seedId)
          youtubeTrack(
            id: v['videoId'] as String,
            title: jp(v, 'title/simpleText') as String? ?? '',
            author: jp(v, 'shortBylineText/runs/0/text') as String? ?? '',
            duration: parseClock(jp(v, 'lengthText/simpleText') as String?),
          ),
  ];
}

String _text(Object? o) {
  if (o is Map) {
    if (o['simpleText'] is String) return o['simpleText'] as String;
    if (o['runs'] is List)
      return [
        for (final r in o['runs'] as List)
          if (r is Map && r['text'] is String) r['text'] as String,
      ].join();
  }
  return '';
}

/// Songs from a YouTube search response. Read defensively: anything that is not a plain video with a length
/// (live streams, premieres, channels, ads, odd shapes) is skipped instead of failing the whole search.
List<Track> tracksFromSearch(Object? searchResponse) {
  final renderers = <Map>[];
  _collect(searchResponse, 'videoRenderer', renderers);
  final out = <Track>[];
  for (final v in renderers) {
    final id = v['videoId'];
    final length = parseClock(_text(v['lengthText']));
    if (id is! String || id.isEmpty || length == null) continue;
    final author = _text(v['ownerText']).isNotEmpty
        ? _text(v['ownerText'])
        : _text(v['longBylineText']);
    final views = int.tryParse(
      _text(v['viewCountText']).replaceAll(RegExp(r'[^0-9]'), ''),
    );
    out.add(
      youtubeTrack(
        id: id,
        title: _text(v['title']),
        author: author,
        duration: length,
        views: views,
      ),
    );
  }
  return out;
}

/// Adds one window of a playlist (songs from position [start] on, as the watch-page panel shows them) to [into]
/// (video id -> (position, song)). Windows overlap; returns how many songs were new.
int addPlaylistWindow(
  Map<String, (int, Track)> into,
  int start,
  List<Track> items,
) {
  var added = 0;
  for (var i = 0; i < items.length; i++) {
    if (into.containsKey(items[i].id)) continue;
    into[items[i].id] = (start + i, items[i]);
    added++;
  }
  return added;
}

List<Track> playlistInOrder(Map<String, (int, Track)> songs) => [
  for (final e in songs.values.toList()..sort((a, b) => a.$1.compareTo(b.$1)))
    e.$2,
];

/// The token for the next page of a YouTube search response, if there is one.
String? searchContinuation(Object? searchResponse) {
  final found = <Map>[];
  _collect(searchResponse, 'continuationCommand', found);
  return found.map((c) => c['token']).whereType<String>().firstOrNull;
}

/// YouTube's search suggestions (`["query", ["suggestion", ...]]`). Anything else gives none.
List<String> parseSuggestions(String body) {
  try {
    return [
      for (final s in (jsonDecode(body) as List)[1] as List)
        if (s is String) s,
    ];
  } catch (_) {
    return const [];
  }
}

SourceException mapYoutubeError(Object e) {
  const s = SourceId.youtube;
  if (e is SourceException) return e;
  if (e is VideoUnplayableException)
    return SourceException(s, SourceErrorKind.unavailable, e.toString());
  if (e is YoutubeExplodeException ||
      e is TimeoutException ||
      e is SocketException ||
      e is http.ClientException) {
    return SourceException(s, SourceErrorKind.network, e.toString());
  }
  return SourceException(s, SourceErrorKind.extractor, e.toString());
}

typedef CandidateLoader = Future<List<AudioCandidate>> Function();

/// YouTube randomly answers 403 for the audio-only link of one client or the other (seen on device: about 1 song
/// in 4 skipped). So a link is only handed out after it has been seen to serve bytes: try each source of links
/// in order, probe the one the player would pick, keep the first that works.
/// If none works, the first error is rethrown so the caller can tell "video unavailable" from "network".
Future<List<AudioCandidate>> firstServable(
  List<CandidateLoader> loaders,
  Future<bool> Function(Uri url) serves,
) async {
  Object? firstError;
  StackTrace? firstStack;
  for (final load in loaders) {
    try {
      final list = await load();
      final best = StreamSelector.forPlayback(list, AudioQuality.best);
      if (best != null && await serves(best.url)) return list;
    } catch (e, st) {
      if (firstError == null) {
        firstError = e;
        firstStack = st;
      }
    }
  }
  if (firstError != null) Error.throwWithStackTrace(firstError, firstStack!);
  throw StateError('no stream of this video serves bytes');
}
