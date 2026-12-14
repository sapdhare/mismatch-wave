// Diagnostic, not part of the regular suite: plays many real songs one by one and prints what happened.
//   flutter test integration_test/probe_test.dart -d emulator-5554
// Output lines start with "PROBE|" so they can be grepped.

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mismatch_wave/bootstrap.dart';
import 'package:mismatch_wave/core/models.dart';

String _d(Duration? d) => d == null ? '?' : '${d.inSeconds}s';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('probe many songs', (tester) async {
    final s = await bootstrap();
    await tester.runAsync(() async {
      final lists = <String, List<Track>>{};
      const only = String.fromEnvironment('PROBE_YT_QUERY');
      if (only.isNotEmpty) {
        lists['yt'] = (await s.sources[SourceId.youtube]!.search(only)).take(int.fromEnvironment('PROBE_N', defaultValue: 8)).toList();
      } else {
      lists['trending'] = (await s.repo.trending()).tracks.take(12).toList();
      for (final q in ['arijit singh', 'taylor swift', 'punjabi hits', 'lofi', 'edm', 'old hindi songs']) {
        lists[q] = (await s.repo.search(q)).tracks.take(5).toList();
      }
      }
      final p = s.handler;
      var n = 0;
      for (final e in lists.entries) {
        for (final t in e.value) {
          n++;
          // 1) what does the repository say?
          String resolve;
          try {
            final r = await s.repo.resolveAudio(t);
            resolve = 'ok ${r.playedFrom.source.name}${r.isFailover ? '(failover)' : ''} ${r.audio.codec.name} ${r.audio.bitrateKbps}k${r.audio.isHls ? ' HLS' : ''}';
          } catch (err) {
            resolve = 'FAIL ${err.toString().split('\n').first}';
          }
          // 2) does it actually play for a few seconds?
          final noticeBefore = p.value.notice?.id;
          await p.playTracks([t]);
          final sw = Stopwatch()..start();
          while (sw.elapsed < const Duration(seconds: 15) &&
              !(p.player.playing && p.player.position > const Duration(seconds: 2)) &&
              p.value.notice?.id == noticeBefore) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          final ok = p.player.playing && p.player.position > const Duration(seconds: 2);
          // 3) does the song keep going (not cut short)?
          if (ok) await Future<void>.delayed(const Duration(seconds: 3));
          final still = ok && p.player.playing && p.player.position > const Duration(seconds: 4);
          // ignore: avoid_print
          print('PROBE|$n|${e.key}|${t.source.name}|"${t.title}"|listed=${_d(t.duration)}|playerDur=${_d(p.player.duration)}'
              '|resolve=$resolve|play=${still ? 'PLAYING' : 'NOT_PLAYING'}|state=${p.player.processingState.name}|from=${p.value.playedFrom?.source.name}:"${p.value.playedFrom?.title}" by ${p.value.playedFrom?.artist}|newNotice=${p.value.notice?.id == noticeBefore ? '-' : p.value.notice?.text}');
        }
      }
      await p.stop();
    });
  }, timeout: const Timeout(Duration(minutes: 20)));
}
