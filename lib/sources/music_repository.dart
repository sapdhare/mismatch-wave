import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

import '../core/models.dart';
import 'music_source.dart';
import 'source_health.dart';
import 'stream_selector.dart';
import 'track_matcher.dart';

export 'track_matcher.dart' show MatchResult, TrackGroup;

abstract class AlternatesStore {
  Future<List<MatchResult>> alternatesFor(Track original);
  Future<void> saveAlternate(Track original, MatchResult alternate);
}

class MemoryAlternatesStore implements AlternatesStore {
  final _map = <String, Map<String, MatchResult>>{};

  @override
  Future<List<MatchResult>> alternatesFor(Track original) async =>
      (_map[original.key]?.values.toList() ?? [])
        ..sort((a, b) => b.score.compareTo(a.score));

  @override
  Future<void> saveAlternate(Track original, MatchResult alternate) async =>
      (_map[original.key] ??= {})[alternate.track.key] = alternate;
}

class SearchOutcome {
  const SearchOutcome(this.groups, this.failed);
  final List<TrackGroup> groups;
  final Set<SourceId> failed;
  List<Track> get tracks => [for (final g in groups) g.primary];
}

class PlayableAudio {
  const PlayableAudio({
    required this.requested,
    required this.playedFrom,
    required this.audio,
  });
  final Track requested;
  final Track playedFrom;
  final AudioCandidate audio;
  bool get isFailover => playedFrom.key != requested.key;
  bool get isLocal =>
      audio.url.scheme == 'file' || audio.url.scheme == 'content';
}

class MusicRepository {
  MusicRepository({
    required List<MusicSource> sources,
    required this.health,
    required this.alternates,
    this.timeout = const Duration(seconds: 10),
    this.failoverSearchTimeout = const Duration(seconds: 8),
    DateTime Function()? clock,
  }) : _sources = {for (final s in sources) s.id: s},
       _now = clock ?? DateTime.now;

  final Map<SourceId, MusicSource> _sources;
  final SourceHealth health;
  final AlternatesStore alternates;
  final Duration timeout;
  final Duration failoverSearchTimeout;
  final DateTime Function() _now;
  final _cache = <String, (PlayableAudio, DateTime)>{};

  static const _defaultUrlLife = Duration(minutes: 30);
  static const _expirySafety = Duration(minutes: 5);

  Iterable<MusicSource> get _healthy =>
      _sources.values.where((s) => health.isAvailable(s.id));

  /// Runs [body] with a timeout, maps stray errors, and records health.
  Future<T> _call<T>(
    MusicSource s,
    Future<T> Function() body, {
    Duration? limit,
  }) async {
    try {
      final r = await body().timeout(limit ?? timeout);
      health.recordSuccess(s.id);
      return r;
    } on SourceException catch (e) {
      if (e.countsAgainstHealth) {
        health.recordFailure(s.id, network: e.kind == SourceErrorKind.network);
        debugPrint(
          '[wave] ${s.id.name} failure counted: ${e.kind.name} ${e.message}${health.isDown(s.id) ? ' -> SOURCE NOW DOWN' : ''}',
        );
      }
      rethrow;
    } on TimeoutException {
      health.recordFailure(s.id, network: true);
      throw SourceException(s.id, SourceErrorKind.network, 'timed out');
    } catch (e) {
      health.recordFailure(s.id);
      throw SourceException(s.id, SourceErrorKind.extractor, e.toString());
    }
  }

  Future<SearchOutcome> _fanOut(
    Future<List<Track>> Function(MusicSource) op,
  ) async {
    final failed = <SourceId>{};
    final results = <SourceId, List<Track>>{};
    await Future.wait(
      _healthy.map((s) async {
        try {
          results[s.id] = await _call(s, () => op(s));
        } on SourceException {
          failed.add(s.id);
        }
      }),
    );
    final groups = TrackMatcher.group(results);
    for (final g in groups) {
      for (final alt in g.alternates) {
        unawaited(alternates.saveAlternate(g.primary, alt));
      }
    }
    return SearchOutcome(groups, failed);
  }

  Future<SearchOutcome> search(String query) => _fanOut((s) => s.search(query));

  Future<SearchOutcome> trending() => _fanOut((s) => s.trending());

  /// For Home shelves and suggestions: one request to [prefer] (YouTube has the widest catalogue),
  /// and every healthy source only when that fails or finds nothing.
  Future<List<Track>> searchPreferring(
    String query, {
    SourceId prefer = SourceId.youtube,
    int pages = 1,
  }) async {
    final s = _sources[prefer];
    if (s != null && health.isAvailable(prefer)) {
      try {
        final r = await _call(s, () => s.search(query, pages: pages));
        if (r.isNotEmpty) return r;
      } on SourceException {
        // fall through to the others
      }
    }
    return (await search(query)).tracks;
  }

  Future<List<Track>> related(Track track) async {
    final s = _sources[track.source];
    if (s == null || !health.isAvailable(s.id)) return const [];
    try {
      return await _call(s, () => s.related(track));
    } on SourceException {
      return const [];
    }
  }

  Future<List<AudioCandidate>> audioCandidatesFor(Track track) {
    final s = _sources[track.source]!;
    return _call(s, () => s.audioCandidates(track));
  }

  void invalidate(Track track) => _cache.remove(track.key);

  Future<PlayableAudio> resolveAudio(
    Track track, {
    AudioQuality quality = AudioQuality.best,
    Set<SourceId> exclude = const {},
    bool forceRefresh = false,
  }) async {
    final local = track.localPath;
    if (local != null) {
      final uri = local.contains('://') ? Uri.parse(local) : Uri.file(local);
      return PlayableAudio(
        requested: track,
        playedFrom: track,
        audio: AudioCandidate(
          url: uri,
          codec: AudioCodec.other,
          bitrateKbps: 0,
        ),
      );
    }

    final cached = _cache[track.key];
    if (!forceRefresh &&
        cached != null &&
        _now().isBefore(cached.$2) &&
        !exclude.contains(cached.$1.playedFrom.source) &&
        health.isAvailable(cached.$1.playedFrom.source)) {
      return cached.$1;
    }

    final causes = <SourceException>[];
    bool usable(SourceId s) =>
        !exclude.contains(s) &&
        health.isAvailable(s) &&
        _sources.containsKey(s);

    Future<PlayableAudio?> attempt(Track from) async {
      try {
        final s = _sources[from.source]!;
        final pick = StreamSelector.forPlayback(
          await _call(s, () => s.audioCandidates(from)),
          quality,
        );
        if (pick == null)
          throw SourceException(
            from.source,
            SourceErrorKind.unavailable,
            'no audio stream',
          );
        final p = PlayableAudio(
          requested: track,
          playedFrom: from,
          audio: pick,
        );
        _cache[track.key] = (
          p,
          (pick.expiresAt ?? _now().add(_defaultUrlLife)).subtract(
            _expirySafety,
          ),
        );
        return p;
      } on SourceException catch (e) {
        causes.add(e);
        return null;
      }
    }

    // 1. The track's own source.
    if (usable(track.source)) {
      final p = await attempt(track);
      if (p != null) return p;
    }

    // 2. Saved alternates (best score first).
    for (final alt in await alternates.alternatesFor(track)) {
      if (alt.track.source == track.source || !usable(alt.track.source))
        continue;
      final p = await attempt(alt.track);
      if (p != null) return p;
    }

    // 3. Search the other healthy sources, try the top 3 matches.
    final n = TrackMatcher.normalize(track.title, track.artist);
    final query = '${n.artist} ${n.title}'.trim();
    final found = <Track>[];
    await Future.wait(
      _sources.values.where((s) => s.id != track.source && usable(s.id)).map((
        s,
      ) async {
        try {
          found.addAll(
            await _call(s, () => s.search(query), limit: failoverSearchTimeout),
          );
        } on SourceException catch (e) {
          causes.add(e);
        }
      }),
    );
    final ranked = [
      for (final c in found)
        if (TrackMatcher.matchScore(track, c) case final score?)
          MatchResult(c, score),
    ]..sort((a, b) => b.score.compareTo(a.score));
    for (final m in ranked.take(3)) {
      final p = await attempt(m.track);
      if (p != null) {
        debugPrint(
          '[wave] failover ${track.key} "${track.title}" by ${track.artist} -> ${m.track.key} "${m.track.title}" by ${m.track.artist} score=${m.score.toStringAsFixed(2)}',
        );
        unawaited(alternates.saveAlternate(track, m));
        return p;
      }
    }

    throw TrackUnavailableException(track, causes);
  }
}
