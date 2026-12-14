import 'package:flutter/foundation.dart';

enum SourceId {
  youtube('YouTube'),
  soundcloud('SoundCloud'),
  bandcamp('Bandcamp');

  const SourceId(this.label);
  final String label;
}

enum AudioQuality { best, dataSaver }

@immutable
class Track {
  const Track({
    required this.source,
    required this.id,
    required this.title,
    required this.artist,
    required this.url,
    this.artworkUrl,
    this.duration,
    this.genre,
    this.tags = const [],
    this.localPath,
    this.views,
  });

  final SourceId source;

  /// Plays on the source when known (only to sort by popularity; not saved).
  final int? views;

  /// YouTube: the 11-character video id. SoundCloud/Bandcamp: the canonical track URL.
  final String id;
  final String title;
  final String artist;
  final String url;
  final String? artworkUrl;
  final Duration? duration;
  final String? genre;
  final List<String> tags;
  final String? localPath;

  String get key => '${source.name}:$id';

  Track copyWith({
    String? title,
    String? artist,
    String? artworkUrl,
    Duration? duration,
    String? genre,
    List<String>? tags,
    String? localPath,
  }) => Track(
    source: source,
    id: id,
    url: url,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    artworkUrl: artworkUrl ?? this.artworkUrl,
    duration: duration ?? this.duration,
    genre: genre ?? this.genre,
    tags: tags ?? this.tags,
    localPath: localPath ?? this.localPath,
    views: views,
  );

  Map<String, Object?> toJson() => {
    'source': source.name,
    'id': id,
    'title': title,
    'artist': artist,
    'url': url,
    'artworkUrl': artworkUrl,
    'durationMs': duration?.inMilliseconds,
    'genre': genre,
    'tags': tags,
    'localPath': localPath,
  };

  factory Track.fromJson(Map<String, Object?> j) => Track(
    source: SourceId.values.byName(j['source']! as String),
    id: j['id']! as String,
    title: j['title']! as String,
    artist: j['artist']! as String,
    url: j['url']! as String,
    artworkUrl: j['artworkUrl'] as String?,
    duration: j['durationMs'] == null
        ? null
        : Duration(milliseconds: j['durationMs']! as int),
    genre: j['genre'] as String?,
    tags: (j['tags'] as List?)?.cast<String>() ?? const [],
    localPath: j['localPath'] as String?,
  );

  @override
  bool operator ==(Object other) => other is Track && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'Track($key, $artist - $title)';
}

enum AudioCodec { opus, aac, mp3, other }

@immutable
class AudioCandidate {
  const AudioCandidate({
    required this.url,
    required this.codec,
    required this.bitrateKbps,
    this.isHls = false,
    this.headers = const {},
    this.expiresAt,
  });

  final Uri url;
  final AudioCodec codec;
  final int bitrateKbps;
  final bool isHls;
  final Map<String, String> headers;
  final DateTime? expiresAt;

  String get fileExtension => switch (codec) {
    AudioCodec.aac => 'm4a',
    AudioCodec.mp3 => 'mp3',
    AudioCodec.opus => 'webm',
    AudioCodec.other => 'bin',
  };

  /// YouTube stream URLs carry `expire=<epoch seconds>`.
  static DateTime? expiryFromUrl(Uri url) {
    final s = int.tryParse(url.queryParameters['expire'] ?? '');
    return s == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true);
  }
}

enum SourceErrorKind { unavailable, network, extractor }

class SourceException implements Exception {
  const SourceException(this.source, this.kind, this.message);

  final SourceId source;
  final SourceErrorKind kind;
  final String message;

  /// "This one song is gone" says nothing about whether the site is up.
  bool get countsAgainstHealth => kind != SourceErrorKind.unavailable;

  @override
  String toString() =>
      'SourceException(${source.name}, ${kind.name}): $message';
}

class TrackUnavailableException implements Exception {
  const TrackUnavailableException(this.track, this.causes);

  final Track track;
  final List<SourceException> causes;

  @override
  String toString() =>
      'TrackUnavailableException(${track.key}): ${causes.join('; ')}';
}
