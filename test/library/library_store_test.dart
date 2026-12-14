import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/library/db.dart';
import 'package:mismatch_wave/library/drift_library_store.dart';
import 'package:mismatch_wave/library/library_store.dart';
import 'package:mismatch_wave/sources/music_repository.dart';

import '../fakes/memory_library.dart';

Track t(
  String title, {
  SourceId s = SourceId.youtube,
  String artist = 'Artist',
}) => Track(
  source: s,
  id: '$s-$title',
  title: title,
  artist: artist,
  url: 'https://x/$title',
  duration: const Duration(seconds: 200),
  tags: const ['a'],
);

/// The same behaviour is required from the SQLite store and from the in-memory fake the widget tests use.
void runContract(
  String name,
  LibraryStore Function() make,
  Future<void> Function() dispose,
) {
  group(name, () {
    late LibraryStore lib;
    setUp(() => lib = make());
    tearDown(dispose);

    test(
      'history: most recent first, one row per song, limit respected',
      () async {
        await lib.addHistory(t('a'));
        await lib.addHistory(t('b'));
        await lib.addHistory(t('a'));
        expect((await lib.watchRecent().first).map((e) => e.title), ['a', 'b']);
        expect(await lib.watchRecent(limit: 1).first, hasLength(1));
      },
    );

    test('history is capped at 500 rows', () async {
      for (var i = 0; i < 520; i++) {
        await lib.addHistory(t('song$i'));
      }
      final recent = await lib.watchRecent(limit: 1000).first;
      expect(recent.length, LibraryStore.historyLimit);
      expect(recent.first.title, 'song519');
      expect(recent.last.title, 'song20');
    });

    test('favorites toggle and list newest first', () async {
      await lib.setFavorite(t('a'), true);
      await lib.setFavorite(t('b'), true);
      expect(await lib.watchIsFavorite(t('a').key).first, isTrue);
      expect((await lib.watchFavorites().first).length, 2);
      await lib.setFavorite(t('a'), false);
      expect(await lib.watchIsFavorite(t('a').key).first, isFalse);
      expect((await lib.watchFavorites().first).single.title, 'b');
    });

    test('playlist create, add, reorder, remove, rename, delete', () async {
      final id = await lib.createPlaylist('Road Trip');
      for (final n in ['a', 'b', 'c']) {
        await lib.addToPlaylist(id, t(n));
      }
      expect((await lib.watchPlaylists().first).single.trackCount, 3);
      await lib.movePlaylistItem(id, 2, 0);
      expect((await lib.watchPlaylistTracks(id).first).map((e) => e.title), [
        'c',
        'a',
        'b',
      ]);
      await lib.removeFromPlaylist(id, 1);
      expect((await lib.watchPlaylistTracks(id).first).map((e) => e.title), [
        'c',
        'b',
      ]);
      await lib.renamePlaylist(id, 'Trip');
      expect((await lib.watchPlaylists().first).single.name, 'Trip');
      await lib.deletePlaylist(id);
      expect(await lib.watchPlaylists().first, isEmpty);
    });

    test('downloads: localPath set, survives a metadata refresh, cleared on delete', () async {
      await lib.setLocalPath(t('a'), 'content://media/1');
      expect(
        (await lib.watchDownloaded().first).single.localPath,
        'content://media/1',
      );
      await lib.addHistory(
        t('a'),
      ); // plain track (no localPath) must not wipe the download
      expect(
        (await lib.watchDownloaded().first).single.localPath,
        'content://media/1',
      );
      await lib.setLocalPath(t('a'), null);
      expect(await lib.watchDownloaded().first, isEmpty);
    });

    test('failover alternates: saved, best score first', () async {
      final yt = t('Halo');
      final sc = t('Halo', s: SourceId.soundcloud);
      final bc = t('Halo', s: SourceId.bandcamp);
      await lib.saveAlternate(yt, MatchResult(bc, 0.8));
      await lib.saveAlternate(yt, MatchResult(sc, 0.95));
      final alts = await lib.alternatesFor(yt);
      expect(alts.map((a) => a.track.source), [
        SourceId.soundcloud,
        SourceId.bandcamp,
      ]);
      expect(alts.first.score, closeTo(0.95, 1e-9));
      expect(await lib.alternatesFor(sc), isEmpty);
    });

    test('export then import into an empty library restores everything; import twice does not duplicate', () async {
      await lib.setFavorite(t('fav'), true);
      final pl = await lib.createPlaylist('Mix');
      await lib.addToPlaylist(pl, t('p1'));
      await lib.addToPlaylist(pl, t('p2'));
      await lib.addHistory(t('h1'));
      final data = await lib.exportJson();
      expect(data['app'], 'mismatch-wave');

      final other = make();
      await other.importJson(data);
      await other.importJson(data);
      expect((await other.watchFavorites().first).single.title, 'fav');
      final lists = await other.watchPlaylists().first;
      expect(lists.single.name, 'Mix');
      expect(lists.single.trackCount, 2);
      expect((await other.watchRecent().first).map((e) => e.title), ['h1']);
    });

    test('import rejects files that are not a library', () async {
      await expectLater(lib.importJson({'hello': 1}), throwsFormatException);
    });
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases =
      true; // the export/import test opens two on purpose
  late AppDatabase db;
  runContract('DriftLibraryStore', () {
    db = AppDatabase(NativeDatabase.memory());
    return DriftLibraryStore(db);
  }, () => db.close());
  runContract('MemoryLibrary', MemoryLibrary.new, () async {});

  test(
    'deleting a playlist cascades to its items (foreign keys are on)',
    () async {
      final d = AppDatabase(NativeDatabase.memory());
      final lib = DriftLibraryStore(d);
      final id = await lib.createPlaylist('x');
      await lib.addToPlaylist(id, t('a'));
      await lib.deletePlaylist(id);
      expect(await d.select(d.playlistItems).get(), isEmpty);
      await d.close();
    },
  );
}
