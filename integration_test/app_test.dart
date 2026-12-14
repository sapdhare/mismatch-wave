// Runs on a device/emulator against the real sites:
//   flutter test integration_test/app_test.dart -d emulator-5554
// Before the first run grant the notification permission so the download test is not blocked by a system dialog:
//   adb shell pm grant net.mismatchwave.mismatch_wave android.permission.POST_NOTIFICATIONS
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mismatch_wave/app/app.dart';
import 'package:mismatch_wave/bootstrap.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/downloads/download_controller.dart';
import 'package:mismatch_wave/player/player_controller.dart';

const _long = Timeout(Duration(minutes: 4));

Future<void> waitUntil(FutureOr<bool> Function() cond, {required String what, Duration timeout = const Duration(seconds: 60)}) async {
  final sw = Stopwatch()..start();
  while (!await cond()) {
    if (sw.elapsed > timeout) fail('Timed out after ${timeout.inSeconds}s waiting for: $what');
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

/// Like [waitUntil] for UI conditions: keeps drawing frames so the screen can actually update.
Future<void> pumpUntil(WidgetTester tester, bool Function() cond, {required String what, Duration timeout = const Duration(seconds: 60)}) async {
  final sw = Stopwatch()..start();
  while (!cond()) {
    if (sw.elapsed > timeout) fail('Timed out after ${timeout.inSeconds}s waiting for: $what');
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late AppServices s;

  setUpAll(() async {
    s = await bootstrap();
  });

  PlayerController p() => s.handler;

  /// Real proof of sound: the player is playing and its position really advances.
  Future<void> expectMusicPlaying({String? from}) async {
    await waitUntil(() => s.handler.player.playing && s.handler.player.position > const Duration(seconds: 3),
        what: 'playing and position > 3 s (state: ${p().value.current?.title}, loading=${p().value.loading}, notice=${p().value.notice?.text})');
    final t0 = s.handler.player.position;
    await Future<void>.delayed(const Duration(seconds: 6));
    final advanced = s.handler.player.position - t0;
    expect(advanced, greaterThan(const Duration(seconds: 4)), reason: 'position must keep advancing while playing');
    expect(s.handler.player.playing, isTrue);
    if (from != null) expect(p().value.playedFrom?.source.name, from);
  }

  testWidgets('YouTube: search in the UI, tap a result, music plays', (tester) async {
    await tester.pumpWidget(ProviderScope(retry: (_, _) => null, overrides: s.overrides, child: const MismatchApp()));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search-field')), 'daft punk get lucky');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await pumpUntil(tester, () => find.byType(ListTile).evaluate().isNotEmpty, what: 'search results on screen');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(ListTile).first);
    await tester.runAsync(() => expectMusicPlaying());
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('mini-player-material')), findsOneWidget, reason: 'mini player appears while playing');
    // pause / resume from the player
    await tester.runAsync(() async {
      await p().togglePlay();
      await waitUntil(() => !s.handler.player.playing, what: 'paused');
      await p().togglePlay();
      await waitUntil(() => s.handler.player.playing, what: 'resumed');
    });
  }, timeout: _long);

  testWidgets('SoundCloud plays (unplayable Go+ tracks are skipped automatically)', (tester) async {
    await tester.runAsync(() async {
      final tracks = await s.sources[SourceId.soundcloud]!.search('lofi hip hop');
      expect(tracks, isNotEmpty);
      await p().playTracks(tracks);
      await expectMusicPlaying(from: 'soundcloud');
      // seeking works
      final before = s.handler.player.position;
      await p().seekTo(before + const Duration(seconds: 60));
      await waitUntil(() => s.handler.player.position >= before + const Duration(seconds: 58), what: 'seek +60 s');
      await expectMusicPlaying();
    });
  }, timeout: _long);

  testWidgets('Bandcamp plays', (tester) async {
    await tester.runAsync(() async {
      final tracks = await s.sources[SourceId.bandcamp]!.search('synthwave');
      expect(tracks, isNotEmpty);
      await p().playTracks(tracks);
      await expectMusicPlaying(from: 'bandcamp');
    });
  }, timeout: _long);

  testWidgets('skip next moves to the next song and keeps playing', (tester) async {
    await tester.runAsync(() async {
      final found = await s.repo.search('lofi beats');
      expect(found.tracks.length, greaterThan(2));
      await p().playTracks(found.tracks);
      await expectMusicPlaying();
      final first = p().value.current;
      await p().skipNext();
      await waitUntil(() => p().value.current != first, what: 'current song changes');
      await expectMusicPlaying();
      // "Previous" more than 3 s into a song restarts it (like every music app); at the start it goes back.
      await p().skipPrevious();
      expect(p().value.current, isNot(first));
      await waitUntil(() => s.handler.player.position < const Duration(seconds: 3), what: 'restarted from the top');
      await p().skipPrevious();
      await waitUntil(() => p().value.current == first, what: 'back to the first song');
      await expectMusicPlaying();
    });
  }, timeout: _long);

  testWidgets('failover: a dead YouTube link plays the same song from SoundCloud', (tester) async {
    await tester.runAsync(() async {
      final sc = s.sources[SourceId.soundcloud]!;
      // A real, playable SoundCloud song...
      Track? real;
      for (final t in await sc.search('lofi hip hop')) {
        try {
          if ((await sc.audioCandidates(t)).isNotEmpty && t.duration != null) {
            real = t;
            break;
          }
        } catch (_) {}
      }
      expect(real, isNotNull, reason: 'need a playable SoundCloud song to imitate');
      // ...announced as a YouTube video that does not exist.
      final dead = Track(
        source: SourceId.youtube,
        id: 'aaaaaaaaaaa',
        title: real!.title,
        artist: real.artist,
        url: 'https://www.youtube.com/watch?v=aaaaaaaaaaa',
        duration: real.duration,
      );
      await p().playTracks([dead]);
      await expectMusicPlaying(from: 'soundcloud');
      expect(p().value.current, dead, reason: 'the queue keeps the original identity');
    });
  }, timeout: _long);

  testWidgets('download: saved to Music/MisMatch Wave, then plays offline from the file', (tester) async {
    await tester.runAsync(() async {
      final bc = s.sources[SourceId.bandcamp]!;
      final track = (await bc.search('synthwave')).first;
      await s.downloads.download(track, DownloadKind.audio);
      await waitUntil(
        () async => (await s.library.watchDownloaded().first).any((t) => t.key == track.key),
        what: 'download to finish',
        timeout: const Duration(minutes: 3),
      );
      final saved = (await s.library.watchDownloaded().first).firstWhere((t) => t.key == track.key);
      expect(saved.localPath, startsWith('content://'), reason: 'stored in MediaStore under Music/MisMatch Wave');
      await p().playTracks([saved]);
      await expectMusicPlaying();
      expect(p().value.playedFrom?.localPath, isNotNull);
      await s.downloads.delete(saved);
      expect(await s.library.watchDownloaded().first, isEmpty);
    });
  }, timeout: _long);
}
