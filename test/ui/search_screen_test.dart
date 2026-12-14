import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  Future<TestEnv> openSearch(WidgetTester tester, TestEnv env) async {
    await pumpTestApp(tester, env: env);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    return env;
  }

  testWidgets('submitting a query shows merged results once each', (
    tester,
  ) async {
    final env = TestEnv();
    env.yt.searchResults = [
      track(SourceId.youtube, 'Halo', 'Beyonce', secs: 261),
    ];
    env.sc.searchResults = [
      track(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 262),
    ];
    await openSearch(tester, env);
    await tester.enterText(find.byKey(const Key('search-field')), 'halo');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Halo'), findsOneWidget, reason: 'duplicate merged');
    await tester.tap(find.text('Halo'));
    expect(
      env.player.calls.first,
      startsWith('radio:'),
      reason: 'a search tap plays that song, then similar songs',
    );
    expect(
      find.textContaining('YouTube'),
      findsNothing,
      reason: 'no source names anywhere',
    );
  });

  testWidgets('empty results say so', (tester) async {
    final env = await openSearch(tester, TestEnv());
    await tester.enterText(find.byKey(const Key('search-field')), 'zzzz');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('No songs found for "zzzz".'), findsOneWidget);
    expect(env.player.calls, isEmpty);
  });

  testWidgets('before searching, a hint is shown', (tester) async {
    await openSearch(tester, TestEnv());
    expect(find.text('Search songs and artists.'), findsOneWidget);
  });

  testWidgets(
    'typing shows suggestions; tapping one searches it and remembers it',
    (tester) async {
      final env = TestEnv();
      env.yt.searchResults = [
        track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      ];
      await pumpTestApp(
        tester,
        env: env,
        extra: [
          suggestionsProvider.overrideWith(
            (ref, q) async => ['$q song', '$q lofi'],
          ),
        ],
      );
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search-field')), 'kesariya');
      await tester.pumpAndSettle();
      await tester.tap(find.text('kesariya song'));
      await tester.pumpAndSettle();
      expect(env.yt.calls, contains('search:kesariya song'));
      expect(find.text('Kesariya'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(
        find.text('kesariya song'),
        findsOneWidget,
        reason: 'recent searches show when the box is empty',
      );
    },
  );

  testWidgets('search shows songs only: a two-hour movie is left out', (tester) async {
    final env = TestEnv();
    env.yt.searchResults = [
      track(SourceId.youtube, 'Kesariya', 'Arijit Singh'),
      track(SourceId.youtube, 'Brahmastra Full Movie', 'Movies', secs: 9000),
    ];
    await openSearch(tester, env);
    await tester.enterText(find.byKey(const Key('search-field')), 'kesariya');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Kesariya'), findsOneWidget);
    expect(find.textContaining('Full Movie'), findsNothing);
  });

  testWidgets('a cross removes one search from the history', (tester) async {
    await pumpTestApp(
      tester,
      prefs: const {
        'languages': <String>['hindi'],
        'recentSearches': <String>['kesariya', 'tum hi ho'],
      },
    );
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('tum hi ho'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();
    expect(find.text('kesariya'), findsNothing);
    expect(find.text('tum hi ho'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getStringList('recentSearches'), ['tum hi ho']);
  });
}
