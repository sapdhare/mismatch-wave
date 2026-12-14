import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/models.dart';
import '../sources/music_repository.dart';
import 'db.dart';
import 'library_store.dart';

class DriftLibraryStore implements LibraryStore {
  DriftLibraryStore(this.db);
  final AppDatabase db;

  Track _track(TrackRow r) => Track(
    source: SourceId.values.byName(r.source),
    id: r.id,
    title: r.title,
    artist: r.artist,
    url: r.url,
    artworkUrl: r.artworkUrl,
    duration: r.durationMs == null
        ? null
        : Duration(milliseconds: r.durationMs!),
    genre: r.genre,
    tags: (json.decode(r.tags) as List).cast<String>(),
    localPath: r.localPath,
  );

  /// Inserts or refreshes a song. A null localPath never wipes an existing download.
  Future<void> _upsert(Track t) => db
      .into(db.tracks)
      .insertOnConflictUpdate(
        TracksCompanion.insert(
          id: t.id,
          source: t.source.name,
          title: t.title,
          artist: t.artist,
          url: t.url,
          artworkUrl: Value(t.artworkUrl),
          durationMs: Value(t.duration?.inMilliseconds),
          genre: Value(t.genre),
          tags: Value(json.encode(t.tags)),
          localPath: t.localPath == null
              ? const Value.absent()
              : Value(t.localPath),
        ),
      );

  Expression<bool> _isTrack(Expression<String> id, Expression<String> source) =>
      db.tracks.id.equalsExp(id) & db.tracks.source.equalsExp(source);

  // ---- history ----

  @override
  Stream<List<Track>> watchRecent({int limit = 12}) {
    final q = db.select(db.history).join([
      innerJoin(
        db.tracks,
        _isTrack(db.history.trackId, db.history.trackSource),
      ),
    ])..orderBy([OrderingTerm.desc(db.history.id)]);
    return q.watch().map((rows) {
      final seen = <String>{};
      final out = <Track>[];
      for (final r in rows) {
        final t = _track(r.readTable(db.tracks));
        if (seen.add(t.key)) out.add(t);
        if (out.length >= limit) break;
      }
      return out;
    });
  }

  @override
  Future<void> addHistory(Track t) => db.transaction(() async {
    await _upsert(t);
    await db
        .into(db.history)
        .insert(
          HistoryCompanion.insert(trackId: t.id, trackSource: t.source.name),
        );
    final maxId = db.history.id.max();
    final newest = await (db.selectOnly(
      db.history,
    )..addColumns([maxId])).map((r) => r.read(maxId)).getSingle();
    if (newest != null) {
      await (db.delete(db.history)..where(
            (h) =>
                h.id.isSmallerOrEqualValue(newest - LibraryStore.historyLimit),
          ))
          .go();
    }
  });

  // ---- favorites ----

  @override
  Stream<List<Track>> watchFavorites() {
    final q = db.select(db.favorites).join([
      innerJoin(
        db.tracks,
        _isTrack(db.favorites.trackId, db.favorites.trackSource),
      ),
    ])..orderBy([OrderingTerm.desc(db.favorites.addedAt)]);
    return q.watch().map(
      (rows) => [for (final r in rows) _track(r.readTable(db.tracks))],
    );
  }

  @override
  Stream<bool> watchIsFavorite(String key) {
    final k = splitTrackKey(key);
    return (db.select(db.favorites)..where(
          (f) => f.trackId.equals(k.id) & f.trackSource.equals(k.source),
        ))
        .watch()
        .map((rows) => rows.isNotEmpty);
  }

  @override
  Future<void> setFavorite(Track t, bool on) async {
    if (on) {
      await _upsert(t);
      await db
          .into(db.favorites)
          .insertOnConflictUpdate(
            FavoritesCompanion.insert(
              trackId: t.id,
              trackSource: t.source.name,
            ),
          );
    } else {
      await (db.delete(db.favorites)..where(
            (f) => f.trackId.equals(t.id) & f.trackSource.equals(t.source.name),
          ))
          .go();
    }
  }

  // ---- playlists ----

  @override
  Stream<List<PlaylistSummary>> watchPlaylists() => db
      .customSelect(
        'SELECT p.id AS id, p.name AS name, '
        '(SELECT COUNT(*) FROM playlist_items i WHERE i.playlist_id = p.id) AS n '
        'FROM playlists p ORDER BY p.id DESC',
        readsFrom: {db.playlists, db.playlistItems},
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            PlaylistSummary(
              r.read<int>('id'),
              r.read<String>('name'),
              r.read<int>('n'),
            ),
        ],
      );

  @override
  Future<int> createPlaylist(String name) =>
      db.into(db.playlists).insert(PlaylistsCompanion.insert(name: name));

  @override
  Future<void> renamePlaylist(int id, String name) =>
      (db.update(db.playlists)..where((p) => p.id.equals(id))).write(
        PlaylistsCompanion(name: Value(name)),
      );

  @override
  Future<void> deletePlaylist(int id) =>
      (db.delete(db.playlists)..where((p) => p.id.equals(id))).go();

  Future<List<PlaylistItem>> _items(int id) =>
      (db.select(db.playlistItems)
            ..where((i) => i.playlistId.equals(id))
            ..orderBy([(i) => OrderingTerm.asc(i.position)]))
          .get();

  /// Positions are the primary key, so reordering deletes and reinserts the whole list.
  Future<void> _rewrite(int id, List<PlaylistItem> items) =>
      db.transaction(() async {
        await (db.delete(
          db.playlistItems,
        )..where((i) => i.playlistId.equals(id))).go();
        for (var p = 0; p < items.length; p++) {
          await db
              .into(db.playlistItems)
              .insert(
                PlaylistItemsCompanion.insert(
                  playlistId: id,
                  trackId: items[p].trackId,
                  trackSource: items[p].trackSource,
                  position: p,
                ),
              );
        }
      });

  @override
  Future<void> addToPlaylist(int id, Track t) => db.transaction(() async {
    await _upsert(t);
    final n = (await _items(id)).length;
    await db
        .into(db.playlistItems)
        .insert(
          PlaylistItemsCompanion.insert(
            playlistId: id,
            trackId: t.id,
            trackSource: t.source.name,
            position: n,
          ),
        );
  });

  @override
  Stream<List<Track>> watchPlaylistTracks(int id) {
    final q =
        db.select(db.playlistItems).join([
            innerJoin(
              db.tracks,
              _isTrack(db.playlistItems.trackId, db.playlistItems.trackSource),
            ),
          ])
          ..where(db.playlistItems.playlistId.equals(id))
          ..orderBy([OrderingTerm.asc(db.playlistItems.position)]);
    return q.watch().map(
      (rows) => [for (final r in rows) _track(r.readTable(db.tracks))],
    );
  }

  @override
  Future<void> movePlaylistItem(int id, int from, int to) async {
    final items = await _items(id);
    if (from < 0 || from >= items.length) return;
    items.insert(to.clamp(0, items.length - 1), items.removeAt(from));
    await _rewrite(id, items);
  }

  @override
  Future<void> removeFromPlaylist(int id, int index) async {
    final items = await _items(id);
    if (index < 0 || index >= items.length) return;
    items.removeAt(index);
    await _rewrite(id, items);
  }

  // ---- downloads ----

  @override
  Stream<List<Track>> watchDownloaded() =>
      (db.select(db.tracks)..where((t) => t.localPath.isNotNull())).watch().map(
        (rows) => [for (final r in rows) _track(r)],
      );

  @override
  Future<void> setLocalPath(Track t, String? path) async {
    await _upsert(t);
    await (db.update(db.tracks)
          ..where((r) => r.id.equals(t.id) & r.source.equals(t.source.name)))
        .write(TracksCompanion(localPath: Value(path)));
  }

  // ---- failover alternates ----

  @override
  Future<List<MatchResult>> alternatesFor(Track original) async {
    final q =
        db.select(db.trackAlternates).join([
            innerJoin(
              db.tracks,
              _isTrack(db.trackAlternates.altId, db.trackAlternates.altSource),
            ),
          ])
          ..where(
            db.trackAlternates.trackId.equals(original.id) &
                db.trackAlternates.trackSource.equals(original.source.name),
          )
          ..orderBy([OrderingTerm.desc(db.trackAlternates.score)]);
    return [
      for (final r in await q.get())
        MatchResult(
          _track(r.readTable(db.tracks)),
          r.readTable(db.trackAlternates).score,
        ),
    ];
  }

  @override
  Future<void> saveAlternate(Track original, MatchResult alternate) =>
      db.transaction(() async {
        await _upsert(original);
        await _upsert(alternate.track);
        await db
            .into(db.trackAlternates)
            .insertOnConflictUpdate(
              TrackAlternatesCompanion.insert(
                trackId: original.id,
                trackSource: original.source.name,
                altId: alternate.track.id,
                altSource: alternate.track.source.name,
                score: alternate.score,
              ),
            );
      });

  // ---- backup ----

  Future<Track> _byRef(String source, String id) async => _track(
    await (db.select(
      db.tracks,
    )..where((t) => t.id.equals(id) & t.source.equals(source))).getSingle(),
  );

  @override
  Future<Map<String, Object?>> exportJson() async {
    final favs = await (db.select(
      db.favorites,
    )..orderBy([(f) => OrderingTerm.asc(f.addedAt)])).get();
    final lists = await (db.select(
      db.playlists,
    )..orderBy([(p) => OrderingTerm.asc(p.id)])).get();
    final hist = await (db.select(
      db.history,
    )..orderBy([(h) => OrderingTerm.asc(h.id)])).get();
    return {
      'app': 'mismatch-wave',
      'version': 1,
      'favorites': [
        for (final f in favs) (await _byRef(f.trackSource, f.trackId)).toJson(),
      ],
      'playlists': [
        for (final p in lists)
          {
            'name': p.name,
            'tracks': [
              for (final i in await _items(p.id))
                (await _byRef(i.trackSource, i.trackId)).toJson(),
            ],
          },
      ],
      'history': [
        for (final h in hist) (await _byRef(h.trackSource, h.trackId)).toJson(),
      ],
    };
  }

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
      final existing = await (db.select(
        db.playlists,
      )..where((r) => r.name.equals(name))).getSingleOrNull();
      final id = existing?.id ?? await createPlaylist(name);
      final have = {
        for (final i in await _items(id)) '${i.trackSource}:${i.trackId}',
      };
      for (final t in (m['tracks'] as List).map(parse)) {
        if (!have.contains(t.key)) await addToPlaylist(id, t);
      }
    }
    final known = {
      for (final t in await watchRecent(limit: LibraryStore.historyLimit).first)
        t.key,
    };
    for (final t in (data['history'] as List? ?? const []).map(parse)) {
      if (known.add(t.key)) await addHistory(t);
    }
  }
}
