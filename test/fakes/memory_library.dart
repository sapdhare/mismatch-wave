import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/library/library_store.dart';
import 'package:mismatch_wave/sources/music_repository.dart';
import 'package:rxdart/rxdart.dart';

/// In-memory LibraryStore for widget tests (drift's query streams leave timers pending in widget tests).
class MemoryLibrary implements LibraryStore {
  final _tick = BehaviorSubject<int>.seeded(0);
  final _tracks = <String, Track>{};
  final _history = <String>[]; // oldest first
  final _favorites = <String>[];

  /// For tests: is [t] a favourite right now?
  bool isFavoriteNow(Track t) => _favorites.contains(t.key);
  final _playlists = <int, ({String name, List<String> keys})>{};
  var _nextPlaylist = 1;
  final _alternates = <String, Map<String, MatchResult>>{};

  void _changed() => _tick.add(_tick.value + 1);
  Stream<T> _watch<T>(T Function() read) => _tick.stream.map((_) => read());

  Track _remember(Track t) {
    final old = _tracks[t.key];
    return _tracks[t.key] = old?.localPath != null && t.localPath == null
        ? t.copyWith(localPath: old!.localPath)
        : t;
  }

  @override
  Stream<List<Track>> watchRecent({int limit = 12}) => _watch(() {
    final seen = <String>{};
    return [
      for (final k in _history.reversed)
        if (seen.add(k)) _tracks[k]!,
    ].take(limit).toList();
  });

  @override
  Future<void> addHistory(Track t) async {
    _remember(t);
    _history.add(t.key);
    while (_history.length > LibraryStore.historyLimit) {
      _history.removeAt(0);
    }
    _changed();
  }

  @override
  Stream<List<Track>> watchFavorites() =>
      _watch(() => [for (final k in _favorites.reversed) _tracks[k]!]);

  @override
  Stream<bool> watchIsFavorite(String key) =>
      _watch(() => _favorites.contains(key));

  @override
  Future<void> setFavorite(Track t, bool on) async {
    _remember(t);
    _favorites.remove(t.key);
    if (on) _favorites.add(t.key);
    _changed();
  }

  @override
  Stream<List<PlaylistSummary>> watchPlaylists() => _watch(
    () => [
      for (final e in _playlists.entries.toList().reversed)
        PlaylistSummary(e.key, e.value.name, e.value.keys.length),
    ],
  );

  @override
  Future<int> createPlaylist(String name) async {
    final id = _nextPlaylist++;
    _playlists[id] = (name: name, keys: []);
    _changed();
    return id;
  }

  @override
  Future<void> renamePlaylist(int id, String name) async {
    _playlists[id] = (name: name, keys: _playlists[id]!.keys);
    _changed();
  }

  @override
  Future<void> deletePlaylist(int id) async {
    _playlists.remove(id);
    _changed();
  }

  @override
  Future<void> addToPlaylist(int id, Track t) async {
    _remember(t);
    _playlists[id]!.keys.add(t.key);
    _changed();
  }

  @override
  Stream<List<Track>> watchPlaylistTracks(int id) => _watch(
    () => [for (final k in _playlists[id]?.keys ?? <String>[]) _tracks[k]!],
  );

  @override
  Future<void> movePlaylistItem(int id, int from, int to) async {
    final l = _playlists[id]!.keys;
    l.insert(to.clamp(0, l.length - 1), l.removeAt(from));
    _changed();
  }

  @override
  Future<void> removeFromPlaylist(int id, int index) async {
    _playlists[id]!.keys.removeAt(index);
    _changed();
  }

  @override
  Stream<List<Track>> watchDownloaded() => _watch(
    () => [
      for (final t in _tracks.values)
        if (t.localPath != null) t,
    ],
  );

  @override
  Future<void> setLocalPath(Track t, String? path) async {
    _remember(t);
    final base = _tracks[t.key]!;
    _tracks[t.key] = Track(
      source: base.source,
      id: base.id,
      title: base.title,
      artist: base.artist,
      url: base.url,
      artworkUrl: base.artworkUrl,
      duration: base.duration,
      genre: base.genre,
      tags: base.tags,
      localPath: path,
    );
    _changed();
  }

  @override
  Future<List<MatchResult>> alternatesFor(Track original) async =>
      (_alternates[original.key]?.values.toList() ?? [])
        ..sort((a, b) => b.score.compareTo(a.score));

  @override
  Future<void> saveAlternate(Track original, MatchResult alternate) async {
    _remember(original);
    _remember(alternate.track);
    (_alternates[original.key] ??= {})[alternate.track.key] = alternate;
  }

  @override
  Future<Map<String, Object?>> exportJson() async => {
    'app': 'mismatch-wave',
    'version': 1,
    'favorites': [for (final k in _favorites) _tracks[k]!.toJson()],
    'playlists': [
      for (final p in _playlists.values)
        {
          'name': p.name,
          'tracks': [for (final k in p.keys) _tracks[k]!.toJson()],
        },
    ],
    'history': [for (final k in _history) _tracks[k]!.toJson()],
  };

  @override
  Future<void> importJson(Map<String, Object?> data) async {
    if (data['app'] != 'mismatch-wave')
      throw const FormatException('not a MisMatch Wave library');
    Track parse(Object? o) =>
        Track.fromJson((o! as Map).cast<String, Object?>());
    for (final f in (data['favorites'] as List? ?? const [])) {
      await setFavorite(parse(f), true);
    }
    for (final p in (data['playlists'] as List? ?? const [])) {
      final m = (p as Map).cast<String, Object?>();
      final name = m['name']! as String;
      final id =
          _playlists.entries
              .where((e) => e.value.name == name)
              .map((e) => e.key)
              .firstOrNull ??
          await createPlaylist(name);
      for (final t in (m['tracks'] as List).map(parse)) {
        if (!_playlists[id]!.keys.contains(t.key)) await addToPlaylist(id, t);
      }
    }
    for (final t in (data['history'] as List? ?? const []).map(parse)) {
      if (!_history.contains(t.key)) await addHistory(t);
    }
  }
}
