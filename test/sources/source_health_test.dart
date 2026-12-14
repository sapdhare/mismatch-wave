import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/source_health.dart';

void main() {
  late DateTime now;
  late SourceHealth h;
  setUp(() {
    now = DateTime.utc(2026, 9, 24, 12);
    h = SourceHealth(clock: () => now);
  });
  void later(int minutes, [int seconds = 0]) =>
      now = now.add(Duration(minutes: minutes, seconds: seconds));

  test('3 failures within 5 minutes marks a source down for 10 minutes', () {
    h.recordFailure(SourceId.youtube);
    later(2);
    h.recordFailure(SourceId.youtube);
    expect(h.isAvailable(SourceId.youtube), isTrue);
    later(2);
    h.recordFailure(SourceId.youtube);
    expect(h.isDown(SourceId.youtube), isTrue);
    expect(h.down, {SourceId.youtube});
    expect(
      h.isAvailable(SourceId.soundcloud),
      isTrue,
      reason: 'other sources unaffected',
    );
    later(9, 59);
    expect(h.isDown(SourceId.youtube), isTrue);
    later(0, 1);
    expect(
      h.isAvailable(SourceId.youtube),
      isTrue,
      reason: 'cooldown over → trial allowed',
    );
  });

  test('failures spread over more than 5 minutes do not trip', () {
    h.recordFailure(SourceId.bandcamp);
    later(3);
    h.recordFailure(SourceId.bandcamp);
    later(3);
    h.recordFailure(SourceId.bandcamp);
    expect(h.isAvailable(SourceId.bandcamp), isTrue);
  });

  test('success resets the failure count', () {
    h.recordFailure(SourceId.youtube);
    h.recordFailure(SourceId.youtube);
    h.recordSuccess(SourceId.youtube);
    h.recordFailure(SourceId.youtube);
    expect(h.isAvailable(SourceId.youtube), isTrue);
  });

  test(
    'a failed trial marks the source down for another 10 minutes at once',
    () {
      for (var i = 0; i < 3; i++) {
        h.recordFailure(SourceId.youtube);
      }
      later(10);
      expect(h.isAvailable(SourceId.youtube), isTrue);
      h.recordFailure(SourceId.youtube); // single failure during trial
      expect(h.isDown(SourceId.youtube), isTrue);
      later(10);
      h.recordSuccess(SourceId.youtube);
      expect(h.isAvailable(SourceId.youtube), isTrue);
      h.recordFailure(SourceId.youtube);
      expect(
        h.isAvailable(SourceId.youtube),
        isTrue,
        reason: 'successful trial fully reset the state',
      );
    },
  );

  test('no network is the device, not the sources: an outage never marks anything down', () {
    // Three retries while offline, every source failing each time.
    for (var round = 0; round < 6; round++) {
      for (final s in SourceId.values) {
        h.recordFailure(s, network: true);
        later(0, 1);
      }
      later(0, 8);
    }
    expect(h.down, isEmpty);
  });

  test('one source failing on its own (others fine) still goes down', () {
    for (var i = 0; i < 3; i++) {
      h.recordFailure(SourceId.bandcamp, network: true);
      later(0, 40); // nobody else failed in between
    }
    expect(h.isDown(SourceId.bandcamp), isTrue);
  });

  test(
    'a burst of requests failing at the same moment is one failure, not three',
    () {
      for (var i = 0; i < 6; i++) {
        h.recordFailure(
          SourceId.youtube,
          network: true,
        ); // e.g. six Home shelves loading together while offline
      }
      expect(h.isDown(SourceId.youtube), isFalse);
    },
  );

  test('a source that keeps failing over minutes still goes down', () {
    for (var i = 0; i < 6; i++) {
      h.recordFailure(SourceId.youtube, network: true);
      later(0, 25);
    }
    expect(h.isDown(SourceId.youtube), isTrue);
  });
}
