import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/player/headset_clicks.dart';

void main() {
  earbudWakeTests();
  late List<String> events;
  late HeadsetClicks clicks;

  setUp(() {
    events = [];
    clicks = HeadsetClicks(
      onSingle: () => events.add('play/pause'),
      onDouble: () => events.add('next'),
      onTriple: () => events.add('previous'),
    );
  });
  tearDown(() => clicks.dispose());

  testWidgets('one tap toggles play/pause, after the multi-tap window', (
    tester,
  ) async {
    clicks.click();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      events,
      isEmpty,
      reason: 'still waiting to see whether a second tap follows',
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(events, ['play/pause']);
  });

  testWidgets(
    'two quick taps skip to the next song (and do not also toggle play/pause)',
    (tester) async {
      clicks.click();
      await tester.pump(const Duration(milliseconds: 120));
      clicks.click();
      await tester.pump(const Duration(milliseconds: 500));
      expect(events, ['next']);
    },
  );

  testWidgets('three quick taps go to the previous song, immediately', (
    tester,
  ) async {
    clicks.click();
    await tester.pump(const Duration(milliseconds: 100));
    clicks.click();
    await tester.pump(const Duration(milliseconds: 100));
    clicks.click();
    expect(events, [
      'previous',
    ], reason: 'no need to wait once the third tap arrived');
    await tester.pump(const Duration(milliseconds: 600));
    expect(events, ['previous']);
  });

  testWidgets('slow taps are separate presses', (tester) async {
    clicks.click();
    await tester.pump(const Duration(seconds: 1));
    clicks.click();
    await tester.pump(const Duration(seconds: 1));
    expect(events, ['play/pause', 'play/pause']);
  });

  testWidgets('a fourth tap starts a new count', (tester) async {
    for (var i = 0; i < 4; i++) {
      clicks.click();
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(events, ['previous', 'play/pause']);
  });
}

void earbudWakeTests() {
  test('earbuds wake a closed app only while Earbud wake-up is on', () {
    bool may({bool on = true, bool played = false, bool open = false}) =>
        earbudsMayWake(wakeUpOn: on, playedThisRun: played, appOpen: open);
    expect(may(), isTrue, reason: 'default: the feature people like');
    expect(may(on: false), isFalse, reason: 'off + cold start: ignored');
    expect(
      may(on: false, open: true),
      isTrue,
      reason: 'app open or in recents',
    );
    expect(
      may(on: false, played: true),
      isTrue,
      reason: 'already played this run: pause/resume still works',
    );
  });
}
