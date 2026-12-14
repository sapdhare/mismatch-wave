import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../music_source.dart';

/// SoundCloud and Bandcamp through NewPipeExtractor (Kotlin side: ExtractorBridge).
/// One class, two instances; the channel takes the service name.
class ExtractorSource implements MusicSource {
  ExtractorSource(this.id, {MethodChannel? channel, DateTime Function()? clock})
    : _ch = channel ?? const MethodChannel('mismatch_wave/extractor'),
      _now = clock ?? DateTime.now;

  @override
  final SourceId id;
  final MethodChannel _ch;
  final DateTime Function() _now;

  // Measured 2026-09-24: SoundCloud stream URLs live ~2 h, Bandcamp's ~24 h.
  Duration get _urlLife => id == SourceId.soundcloud
      ? const Duration(minutes: 100)
      : const Duration(hours: 20);

  Future<T> _call<T>(
    String method, [
    Map<String, Object?> args = const {},
  ]) async {
    try {
      final r = await _ch.invokeMethod<T>(method, {
        'service': id.name,
        ...args,
      });
      return r as T;
    } on PlatformException catch (e) {
      final kind = switch (e.code) {
        'unavailable' => SourceErrorKind.unavailable,
        'network' => SourceErrorKind.network,
        _ => SourceErrorKind.extractor,
      };
      throw SourceException(id, kind, e.message ?? e.code);
    }
  }

  Track _track(Map<Object?, Object?> m) {
    final url = m['url']! as String;
    final secs = m['durationSec'] as int?;
    return Track(
      source: id,
      id: url,
      url: url,
      title: m['title'] as String? ?? '',
      artist: m['artist'] as String? ?? '',
      artworkUrl: m['artworkUrl'] as String?,
      duration: secs != null && secs > 0
          ? Duration(seconds: secs)
          : null, // Bandcamp search reports -1
      genre: m['genre'] as String?,
      tags: (m['tags'] as List?)?.cast<String>() ?? const [],
    );
  }

  Future<List<Track>> _tracks(
    String method, [
    Map<String, Object?> args = const {},
  ]) async {
    final raw = await _call<List<Object?>>(method, args);
    return [for (final m in raw) _track(m! as Map)];
  }

  @override
  Future<List<Track>> search(String query, {int pages = 1}) =>
      _tracks('search', {'query': query});

  @override
  Future<List<Track>> trending() => _tracks('trending');

  @override
  Future<List<Track>> related(Track track) =>
      _tracks('related', {'url': track.url});

  @override
  Future<List<AudioCandidate>> audioCandidates(Track track) async {
    final m = await _call<Map<Object?, Object?>>('streams', {'url': track.url});
    AudioCodec codec(Object? f) => switch (f) {
      'm4a' || 'mp4' => AudioCodec.aac,
      'mp3' => AudioCodec.mp3,
      'opus' || 'webm' => AudioCodec.opus,
      _ => AudioCodec.other,
    };
    final all = [
      for (final a
          in (m['audio'] as List? ?? const []).cast<Map<Object?, Object?>>())
        if (a['isUrl'] != false)
          AudioCandidate(
            url: Uri.parse(a['url']! as String),
            codec: codec(a['format']),
            bitrateKbps: (a['bitrate'] as int?)?.clamp(0, 100000) ?? 0,
            isHls: a['delivery'] == 'HLS',
            expiresAt: _now().add(_urlLife),
          ),
    ];
    // Progressive first: it is the path proven with ExoPlayer. HLS only when nothing else is offered
    // (SoundCloud is retiring its MP3 files).
    final progressive = all.where((c) => !c.isHls).toList();
    return progressive.isNotEmpty ? progressive : all;
  }

  /// SoundCloud scrapes a client id on first use (seen taking 23 s); do it in the background at startup.
  Future<void> warmUp() async {
    try {
      await search('music');
    } catch (_) {}
  }
}
