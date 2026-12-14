import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/player/player_controller.dart';
import 'package:mismatch_wave/theme/palettes.dart';
import 'package:mismatch_wave/ui/mini_player.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  testWidgets('three tabs: Home, Search, Library', (tester) async {
    await pumpTestApp(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Downloads'), findsWidgets);
  });

  testWidgets('mini player hidden when idle, shown with the current track', (
    tester,
  ) async {
    final env = await pumpTestApp(tester);
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(find.byKey(const Key('mini-player-body')), findsNothing);
    final t = track(SourceId.youtube, 'Take Five', 'Dave Brubeck');
    env.player.emit(PlayerUiState(current: t, playedFrom: t, playing: true));
    await tester.pumpAndSettle();
    expect(find.text('Take Five'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    expect(env.player.calls, contains('togglePlay'));
  });

  testWidgets(
    'swiping the mini player left skips to next and keeps it on screen',
    (tester) async {
      final env = await pumpTestApp(tester);
      final t = track(SourceId.youtube, 'Take Five', 'Dave Brubeck');
      env.player.emit(PlayerUiState(current: t, playedFrom: t, playing: true));
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const Key('mini-player-body')),
        const Offset(-400, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(env.player.calls, contains('next'));
      expect(find.text('Take Five'), findsOneWidget);
    },
  );

  testWidgets(
    'mini player takes the genre palette (jazz → Ember), the app stays Violet',
    (tester) async {
      final env = await pumpTestApp(tester);
      final t = track(
        SourceId.soundcloud,
        'Take Five',
        'Dave Brubeck',
      ).copyWith(genre: 'Jazz');
      env.player.emit(PlayerUiState(current: t, playedFrom: t, playing: true));
      await tester.pumpAndSettle();
      final mini = tester.widget<Material>(
        find.byKey(const Key('mini-player-material')),
      );
      expect(
        mini.color!.withValues(alpha: 1),
        Palettes.of(PaletteId.ember, Brightness.dark).surface,
        reason: 'frosted glass: the genre colour, see-through',
      );
      final scaffold = tester.widget<Scaffold>(
        find.byKey(const Key('shell-scaffold')),
      );
      expect(
        scaffold.backgroundColor ??
            Theme.of(tester.element(find.byKey(const Key('shell-scaffold'))))
                .scaffoldBackgroundColor,
        Palettes.of(PaletteId.violet, Brightness.dark).background,
      );
    },
  );

  testWidgets('a player notice shows as a snackbar once', (tester) async {
    final env = await pumpTestApp(tester);
    final t = track(SourceId.youtube, 'Halo', 'Beyonce');
    final alt = track(SourceId.soundcloud, 'Halo', 'Beyonce');
    env.player.emit(
      PlayerUiState(
        current: t,
        playedFrom: alt,
        playing: true,
        notice: const PlayerNotice(
          1,
          NoticeKind.unavailable,
          'Skipped "Halo" (unavailable right now).',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Skipped "Halo" (unavailable right now).'),
      findsOneWidget,
    );
  });

  void play(TestEnv env) {
    final t = track(SourceId.youtube, 'Take Five', 'Dave Brubeck');
    env.player.emit(PlayerUiState(current: t, playedFrom: t, playing: true));
  }

  testWidgets('the mini player stays on pages opened from a tab', (
    tester,
  ) async {
    final env = await pumpTestApp(tester);
    play(env);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);
    expect(find.byKey(const Key('mini-player-body')), findsOneWidget);
  });

  testWidgets('Android back closes a page opened from a tab', (tester) async {
    await pumpTestApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsNothing);
  });

  testWidgets('tapping the current tab again returns to its first page', (
    tester,
  ) async {
    await pumpTestApp(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.home_rounded));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Settings'), findsNothing);
  });

  testWidgets('the close button stops the music and closes the player', (
    tester,
  ) async {
    final env = await pumpTestApp(tester);
    play(env);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close player'));
    expect(env.player.calls, contains('close'));
  });
}
