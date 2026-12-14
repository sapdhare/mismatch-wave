import 'dart:async';

import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/music_source.dart';

class FakeSource implements MusicSource {
  FakeSource(this.id);

  @override
  final SourceId id;

  List<Track> searchResults = [];
  List<Track> trendingResults = [];
  List<Track> relatedResults = [];
  Map<String, List<AudioCandidate>> audio = {};
  SourceException? searchError;
  SourceException? audioError;
  bool hang = false;
  final calls = <String>[];

  /// While set, searches wait for it (to test what happens when the user leaves a screen while results load).
  Completer<void>? searchGate;

  /// Searches for which this returns true never answer (a slow network).
  bool Function(String query)? hangWhen;

  Future<T> _run<T>(
    String name,
    T Function() body, [
    SourceException? error,
  ]) async {
    calls.add(name);
    if (hang) return Completer<T>().future;
    if (error != null) throw error;
    return body();
  }

  @override
  Future<List<Track>> search(String query, {int pages = 1}) async {
    await searchGate?.future;
    if (hangWhen?.call(query) ?? false) return Completer<List<Track>>().future;
    return _run('search:$query', () => searchResults, searchError);
  }

  @override
  Future<List<Track>> trending() =>
      _run('trending', () => trendingResults, searchError);
  @override
  Future<List<Track>> related(Track track) =>
      _run('related', () => relatedResults, searchError);
  @override
  Future<List<AudioCandidate>> audioCandidates(Track track) =>
      _run('audio:${track.id}', () => audio[track.id] ?? const [], audioError);
}

Track track(
  SourceId s,
  String title,
  String artist, {
  int secs = 200,
  String? id,
}) => Track(
  source: s,
  id: id ?? '${s.name}-$title',
  title: title,
  artist: artist,
  url: 'https://example/${s.name}/$title',
  duration: Duration(seconds: secs),
);

AudioCandidate cand(
  String url, {
  AudioCodec codec = AudioCodec.aac,
  int kbps = 128,
  DateTime? expiresAt,
}) => AudioCandidate(
  url: Uri.parse(url),
  codec: codec,
  bitrateKbps: kbps,
  expiresAt: expiresAt,
);
