import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/player/player_controller.dart';
import 'package:mismatch_wave/ui/now_playing_screen.dart';
import 'package:mismatch_wave/ui/widgets/motion.dart';

import '../fakes/fake_source.dart';
import '../fakes/test_app.dart';

void main() {
  testWidgets('a pressed control shrinks a little and springs back', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: Bounce(
            child: IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
          ),
        ),
      ),
    );
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    expect(scale(), 1);
    final g = await tester.startGesture(
      tester.getCenter(find.byType(IconButton)),
    );
    await tester.pump();
    expect(scale(), lessThan(1));
    await g.up();
    await tester.pump();
    expect(scale(), 1);
  });

  testWidgets('list rows fade and slide in, then sit still', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FadeSlideIn(index: 2, child: Text('row'))),
    );
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, lessThan(1));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('a loading placeholder shimmers', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Shimmer(child: SkeletonBox(width: 100, height: 20)),
      ),
    );
    expect(find.byType(ShaderMask), findsOneWidget);
    await tester.pump(
      const Duration(milliseconds: 600),
    ); // the shine moves without errors
    expect(tester.takeException(), isNull);
  });

  group('player', () {
    Future<TestEnv> open(WidgetTester tester, PlayerUiState s) async {
      final env = await pumpTestApp(tester);
      env.player.emit(s);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mini-player-material')));
      await tester.pumpAndSettle();
      expect(find.byType(NowPlayingScreen), findsOneWidget);
      return env;
    }

    testWidgets(
      'the artwork breathes: smaller when paused, full size when playing',
      (tester) async {
        final t = track(SourceId.youtube, 'Halo', 'Beyonce');
        final env = await open(
          tester,
          PlayerUiState(current: t, playedFrom: t, playing: false),
        );
        double scale() => tester
            .widget<AnimatedScale>(find.byKey(const Key('player-artwork')))
            .scale;
        expect(scale(), lessThan(1));
        env.player.emit(
          PlayerUiState(current: t, playedFrom: t, playing: true),
        );
        await tester.pumpAndSettle();
        expect(scale(), 1);
      },
    );

    testWidgets('play/pause morphs, and controls give a haptic tap', (
      tester,
    ) async {
      final buzz = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'HapticFeedback.vibrate')
            buzz.add(c.arguments as String);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final t = track(SourceId.youtube, 'Halo', 'Beyonce');
      final env = await open(
        tester,
        PlayerUiState(current: t, playedFrom: t, playing: true),
      );
      expect(find.byType(AnimatedIcon), findsWidgets);
      await tester.tap(find.byTooltip('Next'));
      await tester.pump();
      expect(env.player.calls, contains('next'));
      expect(buzz, isNotEmpty);
    });
  });

  testWidgets('the mini player is frosted glass', (tester) async {
    final env = await pumpTestApp(tester);
    final t = track(SourceId.youtube, 'Halo', 'Beyonce');
    env.player.emit(PlayerUiState(current: t, playedFrom: t, playing: true));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('shell-bottom')),
        matching: find.byType(BackdropFilter),
      ),
      findsWidgets,
    );
  });
}
