import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../../core/models.dart';
import '../music_source.dart';
import 'youtube_parsing.dart';

class YouTubeSource implements MusicSource {
  YouTubeSource({YoutubeHttpClient? http})
    : _http = http ?? YoutubeHttpClient() {
    _yt = YoutubeExplode(httpClient: _http);
  }

  static const chartPlaylistId = 'PL4fGSI1pDJn6puJdseH2Rt9sMvt9E2M4i';
  static const _timeout = Duration(seconds: 10);

  final YoutubeHttpClient _http;
  late final YoutubeExplode _yt;
  final _probe = http.Client();

  // Since late 2026 YouTube answers 403 on the stream links of the Android clients. The visionOS client, sent with a
  // visitor id as the website does, still serves (youtube_explode_dart PR #390, not released yet).
  static const _visionUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  Future<String>? _visitor; // one per app run; dropped when it stops working

  Future<YoutubeApiClient> _visionClient() async {
    final visitor = await (_visitor ??= _fetchVisitorId());
    return YoutubeApiClient({
      'context': {
        'client': {
          'clientName': 'VISIONOS',
          'clientVersion': '1.02',
          'deviceMake': 'Apple',
          'deviceModel': 'RealityDevice17,1',
          'userAgent': _visionUa,
          'osName': 'visionOS',
          'osVersion': '26.5.23O471',
          'hl': 'en',
          'timeZone': 'UTC',
          'utcOffsetMinutes': 0,
          'visitorData': visitor,
        },
      },
    }, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false');
  }

  /// Fetched ahead at app start, so the first song does not wait for it.
  Future<void> warmUp() async {
    try {
      await (_visitor ??= _fetchVisitorId());
    } catch (_) {
      _visitor = null; // the first song tries again
    }
  }

  // The website's own token, read from its front page: the lighter visitor_id endpoint gives tokens that YouTube
  // refused for 4 of 12 songs, the front page's for none.
  Future<String> _fetchVisitorId() async {
    final page = await _probe
        .get(Uri.parse('https://www.youtube.com/'), headers: {'User-Agent': _visionUa, 'Accept-Language': 'en'})
        .timeout(const Duration(seconds: 8));
    final id = RegExp(r'"(?:VISITOR_DATA|visitorData)":"([^"]+)"').firstMatch(page.body)?.group(1);
    if (id == null) throw const FormatException('no visitor id on youtube.com');
    return id;
  }

  @override
  SourceId get id => SourceId.youtube;

  void close() {
    _yt.close();
    _probe.close();
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(_timeout);
    } catch (e) {
      throw mapYoutubeError(e);
    }
  }

  @override
  Future<List<Track>> search(String query, {int pages = 1}) => _guard(() async {
    // The library crashes on live streams (every "lofi" or radio search has one), so ask YouTube's search
    // ourselves and read the answer tolerantly; the library stays as the fallback if that ever changes.
    try {
      var r = await _http.sendPost('search', {
        'query': query,
        'params': 'EgIQAQ==',
      });
      final tracks = tracksFromSearch(r);
      for (var p = 1; p < pages && tracks.isNotEmpty; p++) {
        final next = searchContinuation(r);
        if (next == null) break;
        try {
          r = await _http.sendPost('search', {'continuation': next});
        } catch (_) {
          break; // the first page is enough to show
        }
        tracks.addAll(tracksFromSearch(r));
      }
      if (tracks.isNotEmpty) return tracks;
    } catch (_) {}
    final page = await _yt.search.searchContent(
      query,
      filter: TypeFilters.video,
    );
    return [
      for (final v in page.whereType<SearchVideo>())
        if (!v.isLive)
          youtubeTrack(
            id: v.id.value,
            title: v.title,
            author: v.author,
            duration: parseClock(v.duration),
          ),
    ];
  });

  @override
  Future<List<Track>> trending() => _guard(() async {
    final html = await _http.getString(
      'https://www.youtube.com/playlist?list=$chartPlaylistId&hl=en&persist_hl=1',
    );
    final chart = tracksFromLockups(extractInitialData(html));
    return chart.isNotEmpty ? chart : await search('top hits');
  });

  /// A YouTube playlist (also albums and YouTube Music playlists): its name and up to [max] songs, in order.
  /// The watch-page panel shows a window of ~200-350 songs around a position; stepping through it and merging the
  /// windows reaches the rest (YouTube's own browse paging stops at 200).
  Future<(String?, List<Track>)> playlist(
    String listId, {
    String? firstVideo,
    int max = 500,
  }) async {
    final songs = <String, (int, Track)>{};
    String? title;
    // Ask for the window around the last song read: a bare position is ignored past ~350.
    var video = firstVideo;
    var index = 0;
    while (songs.length < max) {
      final r = await _guard(
        () => _http.sendPost('next', {
          'videoId': ?video,
          'playlistId': listId,
          'playlistIndex': index,
        }),
      );
      final p = jp(r, 'contents/twoColumnWatchNextResults/playlist/playlist');
      title ??= jp(p, 'title') as String?;
      final current = jp(p, 'currentIndex');
      final selected = ((jp(p, 'contents') as List?) ?? const []).indexWhere(
        (c) => jp(c, 'playlistPanelVideoRenderer/selected') == true,
      );
      final start =
          (current is int ? current : index) - (selected < 0 ? 0 : selected);
      if (addPlaylistWindow(songs, start, tracksFromMix(r, seedId: '')) == 0)
        break; // nothing new: the end
      final last = playlistInOrder(songs).last;
      video = last.id;
      index = songs[last.id]!.$1;
    }
    return (title, playlistInOrder(songs).take(max).toList());
  }

  /// The songs of a "watch_videos?video_ids=…" link, in order. YouTube's temporary playlist for such a link is tied
  /// to the browser that made it, so each id is looked up on its own (oEmbed: tiny, no key). Deleted or private
  /// videos are left out.
  Future<(String?, List<Track>)> videos(
    List<String> ids, [
    void Function(int done, int total)? onProgress,
  ]) async {
    final found = List<Track?>.filled(ids.length, null);
    var done = 0;
    for (var start = 0; start < ids.length; start += 10) {
      await Future.wait([
        for (var i = start; i < start + 10 && i < ids.length; i++)
          () async {
            try {
              final r = await _probe
                  .get(
                    Uri.https('www.youtube.com', '/oembed', {
                      'url': 'https://www.youtube.com/watch?v=${ids[i]}',
                      'format': 'json',
                    }),
                  )
                  .timeout(_timeout);
              if (r.statusCode != 200) return;
              final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
              found[i] = youtubeTrack(
                id: ids[i],
                title: j['title'] as String? ?? '',
                author: j['author_name'] as String? ?? '',
              );
            } catch (_) {
              // that one song is skipped
            } finally {
              onProgress?.call(++done, ids.length);
            }
          }(),
      ]);
    }
    return (null, found.nonNulls.where((t) => t.title.isNotEmpty).toList());
  }

  @override
  Future<List<Track>> related(Track track) => _guard(() async {
    final r = await _http.sendPost('next', {
      'videoId': track.id,
      'playlistId': 'RD${track.id}',
    });
    return tracksFromMix(r, seedId: track.id);
  });

  static AudioCodec _codec(String c) => c.startsWith('opus')
      ? AudioCodec.opus
      : (c.startsWith('mp4a') ? AudioCodec.aac : AudioCodec.other);

  /// Does this URL really serve audio right now? Asks the way the player does (open-ended range).
  /// A tiny range is not enough: YouTube answers 206 to "bytes=0-1" for links it then refuses with 403 for the
  /// full request. Only the status is read; the body is dropped so the song is not downloaded twice.
  Future<bool> _serves(Uri url) async {
    try {
      final res = await _probe
          .send(http.Request('GET', url)..headers['Range'] = 'bytes=0-')
          .timeout(const Duration(seconds: 6));
      unawaited(res.stream.listen((_) {}).cancel());
      final ok = res.statusCode == 200 || res.statusCode == 206;
      debugPrint(
        '[wave] yt link check ${url.host} itag=${url.queryParameters['itag']} c=${url.queryParameters['c']} -> ${res.statusCode}',
      );
      return ok;
    } catch (e) {
      debugPrint(
        '[wave] yt link check ${url.host} itag=${url.queryParameters['itag']} failed: ${e.runtimeType} $e',
      );
      return false;
    }
  }

  Future<StreamManifest> _manifestFrom(YoutubeApiClient client, String id) =>
      _yt.videos.streams
          .getManifest(id, ytClients: [client], requireWatchPage: false)
          .timeout(_timeout);

  List<AudioCandidate> _adaptiveAudio(StreamManifest m) => [
    for (final s in m.audioOnly)
      AudioCandidate(
        url: s.url,
        codec: _codec(s.audioCodec),
        bitrateKbps: s.bitrate.kiloBitsPerSecond.round(),
        expiresAt: AudioCandidate.expiryFromUrl(s.url),
      ),
  ];

  /// The combined 360p stream (AAC audio inside). Measured: it served bytes for every video, every time, even
  /// when both clients' audio-only links got 403. It carries video data too, so it is the last resort.
  List<AudioCandidate> _muxedAudio(StreamManifest m) => [
    for (final s in m.muxed.take(1))
      AudioCandidate(
        url: s.url,
        codec: AudioCodec.aac,
        bitrateKbps: 96,
        expiresAt: AudioCandidate.expiryFromUrl(s.url),
      ),
  ];

  @override
  Future<List<AudioCandidate>> audioCandidates(Track track) => _guard(() async {
    // Manifests are fetched lazily and shared, so the common case (first client works) costs one manifest.
    final manifests = <YoutubeApiClient, Future<StreamManifest>>{};
    Future<StreamManifest> manifest(YoutubeApiClient c) =>
        manifests.putIfAbsent(c, () => _manifestFrom(c, track.id));
    return firstServable([
      () async {
        try {
          return _adaptiveAudio(await manifest(await _visionClient()));
        } catch (_) {
          _visitor = null; // the id may have expired (or the page fetch failed): a new one next time
          rethrow;
        }
      },
      () async =>
          _adaptiveAudio(await manifest(YoutubeApiClient.androidSdkless)),
      () async => _adaptiveAudio(await manifest(YoutubeApiClient.android)),
      () async => _muxedAudio(await manifest(YoutubeApiClient.android)),
      () async => _muxedAudio(await manifest(YoutubeApiClient.androidSdkless)),
    ], _serves);
  });
}
