import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/player/equalizer.dart';

void main() {
  test('a 5-point preset spreads over any number of phone bands and stays in range', () {
    expect(presetGains(eqPresets['Bass boost']!, 5, -15, 15), [6, 4, 0, 0, 0]);
    expect(presetGains(eqPresets['Bass boost']!, 3, -15, 15), [6, 0, 0]);
    expect(presetGains(const [20, 0, 0, 0, -20], 5, -15, 15), [
      15,
      0,
      0,
      0,
      -15,
    ]);
    expect(
      presetGains(eqPresets['Flat']!, 10, -15, 15).every((g) => g == 0),
      isTrue,
    );
  });
}
