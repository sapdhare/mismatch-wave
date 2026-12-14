import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/player/transition.dart';

void main() {
  Duration s(num x) => Duration(milliseconds: (x * 1000).round());

  test(
    'full volume until the last 4 s, then down to near silence at the end',
    () {
      expect(endFadeVolume(s(100), s(200)), 1.0);
      expect(endFadeVolume(s(196), s(200)), 1.0);
      expect(endFadeVolume(s(198), s(200)), closeTo(0.5, 0.01));
      expect(
        endFadeVolume(s(199.9), s(200)),
        closeTo(0.05, 0.01),
        reason: 'never fully silent (a click-free floor)',
      );
      expect(endFadeVolume(s(210), s(200)), closeTo(0.05, 0.01));
    },
  );

  test('very short or unknown songs are not faded', () {
    expect(
      endFadeVolume(s(9), s(10)),
      1.0,
      reason: 'a 10 s clip would be mostly fade',
    );
    expect(endFadeVolume(s(9), null), 1.0);
  });

  test('fade-in steps rise from quiet to full', () {
    final v = fadeInSteps().toList();
    expect(v.first, lessThan(0.5));
    expect(v.last, 1.0);
    expect(v, [...v]..sort());
  });
}
