import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/player/stall_watch.dart';

void main() {
  Duration s(int n) => Duration(seconds: n);

  test('a buffer that never moves is reported as stalled after 4 ticks', () {
    final w = StallWatch();
    final v = [
      for (var i = 0; i < 4; i++)
        w.tick(wantsToPlay: true, ready: false, position: s(10)),
    ];
    expect(v, [Verdict.ok, Verdict.ok, Verdict.ok, Verdict.stalled]);
  });

  test('moving playback is never a stall, and is healthy after 6 ticks', () {
    final w = StallWatch();
    final v = [
      for (var i = 0; i < 7; i++)
        w.tick(wantsToPlay: true, ready: true, position: s(i * 5)),
    ];
    expect(v.contains(Verdict.stalled), isFalse);
    expect(v.last, Verdict.healthy);
  });

  test('a paused player is left alone', () {
    final w = StallWatch();
    expect(
      {
        for (var i = 0; i < 10; i++)
          w.tick(wantsToPlay: false, ready: true, position: s(3)),
      },
      {Verdict.ok},
    );
  });

  test('a hiccup restarts the healthy count', () {
    final w = StallWatch();
    for (var i = 0; i < 5; i++) {
      w.tick(wantsToPlay: true, ready: true, position: s(i * 5));
    }
    w.tick(wantsToPlay: true, ready: false, position: s(20)); // stuck once
    expect(w.tick(wantsToPlay: true, ready: true, position: s(25)), Verdict.ok);
  });
}
