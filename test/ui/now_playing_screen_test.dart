import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/player/player_controller.dart';
import 'package:mismatch_wave/ui/now_playing_screen.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  Future<TestEnv> open(WidgetTester tester, PlayerUiState s) async {
    final env = await pumpTestApp(tester);
    env.player.emit(s);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-material')));
    await tester.pumpAndSettle();
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    return env;
  }

  testWidgets('YouTube track: controls, no Video option, no Buy button', (
    tester,
  ) async {
    final t = track(SourceId.youtube, 'Get Lucky', 'Daft Punk', secs: 248);
    final env = await open(
      tester,
      PlayerUiState(
        current: t,
        playedFrom: t,
        playing: true,
        duration: const Duration(seconds: 248),
      ),
    );
    expect(find.text('Get Lucky'), findsWidgets);
    expect(
      find.textContaining('YouTube'),
      findsNothing,
      reason: 'no source names in the player',
    );
    expect(find.text('Video'), findsNothing);
    expect(find.widgetWithText(ActionChip, 'Buy on Bandcamp'), findsNothing);
    await tester.tap(find.byTooltip('Next'));
    await tester.tap(find.byTooltip('Shuffle'));
    expect(env.player.calls, containsAll(['next', 'shuffle']));
  });

  testWidgets(
    'no source name in the player; a Bandcamp song shows Buy',
    (tester) async {
      final t = track(SourceId.youtube, 'Indie Song', 'Band');
      final alt = track(SourceId.bandcamp, 'Indie Song', 'Band');
      await open(
        tester,
        PlayerUiState(current: t, playedFrom: alt, playing: true),
      );
      expect(find.textContaining('Bandcamp'), findsNothing);
      expect(find.textContaining('YouTube'), findsNothing);
      expect(find.widgetWithText(ActionChip, 'Buy this song'), findsOneWidget);
    },
  );

  testWidgets('favorite toggles in the library', (tester) async {
    final t = track(SourceId.soundcloud, 'Night Drive', 'Lofi Girl');
    final env = await open(
      tester,
      PlayerUiState(current: t, playedFrom: t, playing: true),
    );
    await tester.tap(find.byTooltip('Favorite'));
    await tester.pumpAndSettle();
    expect(
      (await tester.runAsync(() => env.library.watchIsFavorite(t.key).first))!,
      isTrue,
    );
  });

  testWidgets('seek slider seeks', (tester) async {
    final t = track(SourceId.youtube, 'Get Lucky', 'Daft Punk', secs: 200);
    final env = await open(
      tester,
      PlayerUiState(
        current: t,
        playedFrom: t,
        playing: true,
        duration: const Duration(seconds: 200),
      ),
    );
    final slider = find.byKey(const Key('seek-slider'));
    await tester.tapAt(tester.getCenter(slider));
    await tester.pumpAndSettle();
    expect(env.player.calls.where((c) => c.startsWith('seek:')), isNotEmpty);
  });

  testWidgets('up next sheet lists the queue', (tester) async {
    final t = track(SourceId.youtube, 'A', 'x');
    final env = await open(
      tester,
      PlayerUiState(
        current: t,
        playedFrom: t,
        upNext: [
          track(SourceId.youtube, 'B', 'y'),
          track(SourceId.youtube, 'C', 'z'),
        ],
      ),
    );
    await tester.tap(find.text('Up next'));
    await tester.pumpAndSettle();
    expect(find.text('B'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    await tester.tap(find.text('C'));
    expect(env.player.calls, contains('jump:1'));
  });
}
