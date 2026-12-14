import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/player/play_queue.dart';

Track t(String id) =>
    Track(source: SourceId.youtube, id: id, title: id, artist: 'a', url: 'u');

void main() {
  late PlayQueue q;
  setUp(
    () =>
        q = PlayQueue(seed: 42)
          ..replace([t('a'), t('b'), t('c'), t('d')], startIndex: 1),
  );

  test('replace starts at the given index', () {
    expect(q.current, t('b'));
    expect(q.upNext, [t('c'), t('d')]);
  });

  test('next and previous move through the queue', () {
    expect(q.next(), t('c'));
    expect(q.previous(), t('b'));
    expect(q.previous(), t('a'));
    expect(
      q.previous(),
      t('a'),
      reason: 'previous at start stays on first track',
    );
  });

  test('repeat off: end of queue returns null', () {
    q.jumpTo(3);
    expect(q.peekNext(), isNull);
    expect(q.next(), isNull);
    expect(q.current, t('d'));
  });

  test('repeat all wraps around', () {
    q.repeat = RepeatMode.all;
    q.jumpTo(3);
    expect(q.next(), t('a'));
  });

  test('repeat one repeats on auto-advance but a user skip moves on', () {
    q.repeat = RepeatMode.one;
    expect(q.peekNext(), t('b'));
    expect(q.next(), t('b'));
    expect(q.next(userInitiated: true), t('c'));
  });

  test('shuffle keeps current first and every track exactly once', () {
    q.setShuffle(true);
    expect(q.current, t('b'));
    expect(q.position, 0);
    expect(q.ordered.toSet(), {t('a'), t('b'), t('c'), t('d')});
    expect(q.ordered.length, 4);
    q.setShuffle(false);
    expect(q.ordered, [t('a'), t('b'), t('c'), t('d')]);
    expect(q.current, t('b'));
  });

  test('playNext inserts right after current; addAll appends', () {
    q.playNext(t('x'));
    q.addAll([t('y')]);
    expect(q.upNext, [t('x'), t('c'), t('d'), t('y')]);
  });

  test('move reorders and keeps current', () {
    q.move(3, 2); // d before c
    expect(q.ordered, [t('a'), t('b'), t('d'), t('c')]);
    expect(q.current, t('b'));
    q.move(1, 3); // move the current track to the end
    expect(q.current, t('b'));
    expect(q.position, 3);
  });

  test('removeAt keeps current and adjusts position', () {
    q.removeAt(0);
    expect(q.current, t('b'));
    expect(q.position, 0);
  });

  test('needsRelatedFill only on the last track with repeat off', () {
    expect(q.needsRelatedFill, isFalse);
    q.jumpTo(3);
    expect(q.needsRelatedFill, isTrue);
    q.repeat = RepeatMode.all;
    expect(q.needsRelatedFill, isFalse);
  });

  test('contains checks by track key', () {
    expect(q.contains(t('c')), isTrue);
    expect(q.contains(t('z')), isFalse);
  });

  test('empty queue is safe', () {
    final e = PlayQueue();
    expect(e.current, isNull);
    expect(e.next(), isNull);
    expect(e.previous(), isNull);
    expect(e.upNext, isEmpty);
  });

  test('survives being saved and restored (the app was killed): same songs, order, place, modes', () {
    q
      ..setShuffle(true)
      ..repeat = RepeatMode.all
      ..next();
    final r = PlayQueue()..restore(q.toJson());
    expect(r.ordered, q.ordered);
    expect(r.current, q.current);
    expect(r.shuffle, isTrue);
    expect(r.repeat, RepeatMode.all);
    r.setShuffle(false);
    expect(r.ordered, [
      t('a'),
      t('b'),
      t('c'),
      t('d'),
    ], reason: 'original order is kept for un-shuffling');
  });

  test('damaged saved data leaves an empty queue instead of crashing', () {
    final r = PlayQueue()..restore({'items': 'junk', 'pos': 7});
    expect(r.current, isNull);
  });
}
