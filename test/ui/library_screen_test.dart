import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/library/playlist_import.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/ui/widgets/track_tile.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  Future<TestEnv> openLibrary(WidgetTester tester, [TestEnv? e]) async {
    final env = await pumpTestApp(tester, env: e);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    return env;
  }

  testWidgets('four sections', (tester) async {
    await openLibrary(tester);
    for (final s in ['Downloads', 'Favorites', 'Playlists', 'History']) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('favorites list plays from the tapped song', (tester) async {
    final env = TestEnv();
    await env.library.setFavorite(
      track(SourceId.youtube, 'Halo', 'Beyonce'),
      true,
    );
    await env.library.setFavorite(
      track(SourceId.youtube, 'Crazy In Love', 'Beyonce'),
      true,
    );
    await openLibrary(tester, env);
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Halo'));
    expect(env.player.calls.single, startsWith('playTracks:'));
  });

  testWidgets('create a playlist and see it listed', (tester) async {
    final env = await openLibrary(tester);
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Road Trip');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Road Trip'), findsOneWidget);
    expect(
      ((await tester.runAsync(() => env.library.watchPlaylists().first))!)
          .single
          .name,
      'Road Trip',
    );
  });

  testWidgets('empty history shows a friendly message', (tester) async {
    await openLibrary(tester);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Songs you play will show up here.'), findsOneWidget);
  });

  Future<void> openPlaylists(WidgetTester tester) async {
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
  }

  PlaylistImporter fakeImporter() => PlaylistImporter(
    youtubeVideos: (ids, _) async => (
      null,
      [
        for (final id in ids)
          track(SourceId.youtube, 'Song $id', 'Artist', id: id),
      ],
    ),
    youtubePlaylist: (_) async => (
      'Road Songs',
      [
        track(SourceId.youtube, 'One', 'A'),
        track(SourceId.youtube, 'Two', 'B'),
      ],
    ),
    getText: (_) async => '',
    search: (_) async => const [],
  );

  testWidgets(
    'import a playlist from a link: it becomes a playlist with its own name',
    (tester) async {
      final env = await pumpTestApp(
        tester,
        extra: [playlistImporterProvider.overrideWithValue(fakeImporter())],
      );
      await openPlaylists(tester);
      await tester.tap(find.byTooltip('Import from link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'https://www.youtube.com/playlist?list=PLabc',
      );
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      final lists = (await tester.runAsync(
        () => env.library.watchPlaylists().first,
      ))!;
      expect(lists.single.name, 'Road Songs');
      expect(lists.single.trackCount, 2);
      expect(find.text('Imported 2 songs into "Road Songs"'), findsOneWidget);
    },
  );

  testWidgets('a link that is not a playlist says so and creates nothing', (
    tester,
  ) async {
    final env = await pumpTestApp(
      tester,
      extra: [playlistImporterProvider.overrideWithValue(fakeImporter())],
    );
    await openPlaylists(tester);
    await tester.tap(find.byTooltip('Import from link'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'https://example.com/hello');
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text("That isn't a playlist link."), findsOneWidget);
    expect(
      (await tester.runAsync(() => env.library.watchPlaylists().first))!,
      isEmpty,
    );
  });

  testWidgets('pasting a list of song links (several lines) imports them all', (
    tester,
  ) async {
    final env = await pumpTestApp(
      tester,
      extra: [playlistImporterProvider.overrideWithValue(fakeImporter())],
    );
    await openPlaylists(tester);
    await tester.tap(find.byTooltip('Import from link'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'https://www.youtube.com/watch?v=NmGQuqTJhyc\nhttps://www.youtube.com/watch?v=Ez1KGQqGFUU\nhttps://www.youtube.com/watch?v=rVYbguORmT4',
    );
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    final lists = (await tester.runAsync(
      () => env.library.watchPlaylists().first,
    ))!;
    expect(lists.single.trackCount, 3);
  });

  testWidgets('history has Play all, which plays from the top', (tester) async {
    final env = TestEnv();
    await env.library.addHistory(track(SourceId.youtube, 'Halo', 'Beyonce'));
    await env.library.addHistory(
      track(SourceId.youtube, 'Crazy In Love', 'Beyonce'),
    );
    await openLibrary(tester, env);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    final top = tester
        .widgetList<TrackTile>(find.byType(TrackTile))
        .first
        .track;
    await tester.tap(find.text('Play all'));
    expect(env.player.calls.single, 'playTracks:${top.id}');
  });

  Future<(TestEnv, int)> openRoadTrip(WidgetTester tester) async {
    final env = TestEnv();
    final id = await env.library.createPlaylist('Road Trip');
    await env.library.addToPlaylist(id, track(SourceId.youtube, 'One', 'A'));
    await env.library.addToPlaylist(id, track(SourceId.youtube, 'Two', 'B'));
    await pumpTestApp(tester, env: env);
    await openPlaylists(tester);
    await tester.tap(find.text('Road Trip'));
    await tester.pumpAndSettle();
    return (env, id);
  }

  testWidgets('a playlist has Play all, which plays from the first song', (
    tester,
  ) async {
    final (env, _) = await openRoadTrip(tester);
    await tester.tap(find.text('Play all'));
    expect(env.player.calls.single, 'playTracks:youtube-One');
  });

  testWidgets('swiping a playlist song does not remove it', (tester) async {
    final (env, id) = await openRoadTrip(tester);
    await tester.fling(find.text('One'), const Offset(-500, 0), 1500);
    await tester.pumpAndSettle();
    final left = await tester.runAsync(
      () => env.library.watchPlaylistTracks(id).first,
    );
    expect(left!.map((t) => t.title), ['One', 'Two']);
  });

  testWidgets('a playlist song is removed from its menu', (tester) async {
    final (env, id) = await openRoadTrip(tester);
    await tester.tap(find.byTooltip('More options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from playlist'));
    await tester.pumpAndSettle();
    final left = await tester.runAsync(
      () => env.library.watchPlaylistTracks(id).first,
    );
    expect(left!.map((t) => t.title), ['Two']);
  });
}
