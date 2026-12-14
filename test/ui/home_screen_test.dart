import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/taste/languages.dart';
import 'package:mismatch_wave/ui/discover_screen.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/taste/taste_profile.dart';
import 'package:mismatch_wave/ui/artist_screen.dart';
import 'package:mismatch_wave/ui/home_widgets.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  testWidgets(
    'first launch asks for languages; the choice becomes the Home tabs',
    (tester) async {
      await pumpTestApp(tester, prefs: const {});
      await tester.pumpAndSettle();
      expect(find.text('What do you listen to?'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Pick at least one language.'), findsOneWidget);
      await tester.tap(find.textContaining('Punjabi'));
      await tester.tap(find.textContaining('Hindi'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Tab, 'For you'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Punjabi'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Hindi'), findsOneWidget);
    },
  );

  testWidgets(
    'For you: a mix for the moment plays, moods and Discover are there, no trending list',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      expect(find.text('Trending music'), findsNothing);
      expect(find.text('Romance'), findsOneWidget);
      expect(find.textContaining('Discover'), findsWidgets);
      await tester.tap(find.byTooltip('Play mix'));
      await tester.pump();
      expect(env.player.calls.single, 'playTracks:youtube-Kesariya');
    },
  );

  testWidgets(
    'a language tab: stations, top list and artists; tapping a song plays it',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Hindi'));
      await tester.pumpAndSettle();
      expect(find.text('Hindi radio'), findsOneWidget);
      expect(find.text('Top Hindi'), findsOneWidget);
      expect(env.yt.calls, contains('search:top hindi songs'));
      expect(find.text('Hindi artists'), findsOneWidget);
      await tester.tap(find.text('Kesariya').first);
      await tester.pump();
      expect(env.player.calls.last, 'playTracks:youtube-Kesariya');
    },
  );

  testWidgets('compilations and 30 s previews never reach a shelf', (
    tester,
  ) async {
    final env = TestEnv();
    env.yt.searchResults = [
      track(
        SourceId.youtube,
        'Best of Arijit | Jukebox',
        'T-Series',
        secs: 3600,
      ),
      track(SourceId.youtube, 'Preview', 'Someone', secs: 30),
    ];
    await pumpTestApp(tester, env: env);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Hindi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jukebox'), findsNothing);
    expect(find.text('Preview'), findsNothing);
  });

  testWidgets('no network anywhere: shelves hide, Home still works', (
    tester,
  ) async {
    final env = TestEnv();
    for (final s in [env.yt, env.sc, env.bc]) {
      s.searchError = const SourceException(
        SourceId.youtube,
        SourceErrorKind.network,
        'x',
      );
    }
    await pumpTestApp(tester, env: env);
    await tester.pumpAndSettle();
    expect(find.text('Romance'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Hindi'));
    await tester.pumpAndSettle();
    expect(find.text('Hindi radio'), findsOneWidget);
  });

  testWidgets(
    'your artists come from listening; the artist page plays and follows',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [track(SourceId.youtube, 'Tu Hai Kahan', 'AUR')];
      final taste = TasteProfile()
        ..played(track(SourceId.youtube, 'Old song', 'AUR'));
      await pumpTestApp(
        tester,
        env: env,
        extra: [tasteProvider.overrideWithValue(taste)],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('AUR').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Follow'));
      await tester.pump();
      expect(taste.follows('AUR'), isTrue);
      await tester.tap(find.text('Play all'));
      await tester.pump();
      expect(env.player.calls.last, 'playTracks:youtube-Tu Hai Kahan');
    },
  );

  testWidgets(
    'Discover: keep (swipe right) likes the song, skip teaches the profile',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Song A', 'Artist A'),
        track(SourceId.youtube, 'Song B', 'Artist B'),
      ];
      final taste = TasteProfile();
      await pumpTestApp(
        tester,
        env: env,
        extra: [tasteProvider.overrideWithValue(taste)],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Discover 10'));
      await tester.pumpAndSettle();
      expect(
        env.player.calls.first,
        startsWith('playTracks:'),
        reason: 'the top card plays',
      );
      await tester.drag(
        find.descendant(
          of: find.byType(DiscoverScreen),
          matching: find.byType(Dismissible),
        ),
        const Offset(600, 0),
      );
      await tester.pumpAndSettle();
      expect(taste.topArtists(5), hasLength(1), reason: 'liked');
      expect(
        env.library.isFavoriteNow(env.yt.searchResults.first) ||
            env.library.isFavoriteNow(env.yt.searchResults.last),
        isTrue,
      );
      await tester.tap(find.byTooltip('Skip'));
      await tester.pumpAndSettle();
      expect(env.yt.searchResults.any((t) => taste.wasSkipped(t.key)), isTrue);
    },
  );

  testWidgets('jump back in appears only with history', (tester) async {
    final env = TestEnv();
    await pumpTestApp(tester, env: env);
    await tester.pumpAndSettle();
    expect(find.text('Jump back in'), findsNothing);
    await env.library.addHistory(track(SourceId.youtube, 'Halo', 'Beyonce'));
    await tester.pumpAndSettle();
    expect(find.text('Jump back in'), findsOneWidget);
  });

  testWidgets(
    'leaving the tab while a radio loads still plays it (the tap must not be lost)',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Hindi'));
      await tester.pumpAndSettle();
      env.yt.searchGate = Completer<void>();
      await tester.tap(
        find.text('Retro Hindi'),
      ); // its query is new, so it has to load
      await tester.pump();
      await tester.tap(
        find.widgetWithText(Tab, 'For you'),
      ); // the Hindi tab is gone while loading
      await tester.pumpAndSettle();
      env.yt.searchGate!.complete();
      await tester.pumpAndSettle();
      expect(env.player.calls, contains('playTracks:youtube-Kesariya'));
    },
  );

  testWidgets(
    'a language tab lists the artists you play in that language, not only the built-in ones',
    (tester) async {
      final env = TestEnv();
      final mine = Track(
        source: SourceId.youtube,
        id: 'x',
        title: 'Gaddi',
        artist: 'Sukh Deep',
        url: 'u',
        tags: const ['lang:punjabi'],
      );
      final taste = TasteProfile()..played(mine);
      await pumpTestApp(
        tester,
        env: env,
        prefs: const {
          'languages': <String>['punjabi'],
        },
        extra: [tasteProvider.overrideWithValue(taste)],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Punjabi'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(TabBarView),
          matching: find.text('Sukh Deep'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a shelf that came back empty (offline) is tried again when you come back to the tab',
    (tester) async {
      final env = TestEnv();
      for (final s in [env.yt, env.sc, env.bc]) {
        s.searchError = const SourceException(
          SourceId.youtube,
          SourceErrorKind.network,
          'x',
        );
      }
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Hindi'));
      await tester.pumpAndSettle();
      expect(find.text('Top Hindi'), findsNothing);
      for (final s in [env.yt, env.sc, env.bc]) {
        s.searchError = null;
      }
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await tester.tap(find.widgetWithText(Tab, 'For you'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Hindi'));
      await tester.pumpAndSettle();
      expect(find.text('Top Hindi'), findsOneWidget);
    },
  );

  testWidgets(
    'Start radio turns repeat off and starts the song (autoplay needs it)',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Tab, 'Hindi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start radio'));
      await tester.pumpAndSettle();
      expect(env.player.calls, contains('radio:youtube-Kesariya'));
    },
  );

  testWidgets(
    'Discover: after the last card the music stops, and one card is one card',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [track(SourceId.youtube, 'Only One', 'Artist A')];
      await pumpTestApp(tester, env: env);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Discover 10'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Skip'));
      await tester.pumpAndSettle();
      expect(find.text("That's all for now."), findsOneWidget);
      expect(
        env.player.calls.last,
        'togglePlay',
        reason: 'the song the user just turned down must not keep playing',
      );
      expect(
        env.player.calls.where((c) => c.startsWith('playTracks')).length,
        1,
      );
    },
  );

  testWidgets('artist page can shuffle', (tester) async {
    final env = TestEnv();
    env.yt.searchResults = [
      track(SourceId.youtube, 'One', 'AUR'),
      track(SourceId.youtube, 'Two', 'AUR'),
    ];
    final taste = TasteProfile()
      ..played(track(SourceId.youtube, 'Old song', 'AUR'));
    await pumpTestApp(
      tester,
      env: env,
      extra: [tasteProvider.overrideWithValue(taste)],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('AUR').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Shuffle'));
    await tester.pump();
    expect(env.player.calls.last, startsWith('playTracks:'));
  });

  testWidgets(
    'an artist page shows songs while slower searches are still loading',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [track(SourceId.youtube, 'Tu Hai Kahan', 'AUR')];
      final taste = TasteProfile()
        ..played(track(SourceId.youtube, 'Old song', 'AUR'));
      await pumpTestApp(
        tester,
        env: env,
        extra: [tasteProvider.overrideWithValue(taste)],
      );
      await tester.pumpAndSettle();
      env.yt.hangWhen = (q) =>
          q.startsWith('AUR ') &&
          q != 'AUR songs'; // one artist search answers, the rest hang
      await tester.tap(
        find.descendant(
          of: find.byType(ArtistsRow),
          matching: find.text('AUR'),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(
          const Duration(milliseconds: 300),
        ); // not pumpAndSettle: the hanging searches never settle
      }
      // The hanging searches keep the route transition from settling, so look past the offstage flag.
      expect(
        find.descendant(
          of: find.byType(ArtistScreen, skipOffstage: false),
          matching: find.text('Tu Hai Kahan', skipOffstage: false),
        ),
        findsOneWidget,
      );
      await tester.pump(
        const Duration(seconds: 20),
      ); // let the hanging searches time out (as they would on a phone)
    },
  );

  testWidgets(
    'an artist page does not say "No songs" while searches are still coming in',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Someone else', 'Other Singer'),
      ];
      final taste = TasteProfile()
        ..played(track(SourceId.youtube, 'Old song', 'AUR'));
      await pumpTestApp(
        tester,
        env: env,
        extra: [tasteProvider.overrideWithValue(taste)],
      );
      await tester.pumpAndSettle();
      env.yt.hangWhen = (q) =>
          q.startsWith('AUR ') &&
          q != 'AUR songs'; // the one answer has none of AUR's songs
      await tester.tap(
        find.descendant(
          of: find.byType(ArtistsRow),
          matching: find.text('AUR'),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(
        find.text('No songs to show right now.', skipOffstage: false),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 20));
    },
  );

  testWidgets('Popular and Top shelves read the weekly chart, not a fixed search', (
    tester,
  ) async {
    final asked = <String>[];
    final env = TestEnv();
    await pumpTestApp(
      tester,
      env: env,
      extra: [
        youtubePlaylistProvider.overrideWithValue((id) async {
          asked.add(id);
          return ('Chart', [track(SourceId.youtube, 'Chart Hit', 'Star')]);
        }),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Chart Hit'), findsWidgets);
    expect(asked, contains(languageById('hindi')!.chart));
    expect(env.yt.calls.where((c) => c.startsWith('search:top hindi')), isEmpty);
  });

  testWidgets('a station searches one of its own queries and starts shuffled songs', (
    tester,
  ) async {
    final env = TestEnv();
    env.yt.searchResults = [
      track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      track(SourceId.youtube, 'Tum Hi Ho', 'Arijit Singh'),
    ];
    await pumpTestApp(tester, env: env);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Hindi'));
    await tester.pumpAndSettle();
    env.yt.calls.clear();
    await tester.tap(find.text('Retro Hindi'));
    await tester.pumpAndSettle();
    final retro = stationsOf(languageById('hindi')!)[1].$2;
    expect(env.yt.calls.where((c) => c.startsWith('search:')).map((c) => c.substring(7)), everyElement(isIn(retro)));
    expect(env.player.calls.last, startsWith('playTracks:'));
  });
}
