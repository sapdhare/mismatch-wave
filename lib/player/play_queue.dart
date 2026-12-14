import 'dart:math' as math;

import '../core/models.dart';

enum RepeatMode { off, all, one }

/// Pure queue state. `_items` is the original order; `_order` is play order (indices into _items).
class PlayQueue {
  PlayQueue({int? seed}) : _random = math.Random(seed);

  final math.Random _random;
  final _items = <Track>[];
  var _order = <int>[];
  var _pos = 0;
  var shuffle = false;
  var repeat = RepeatMode.off;

  List<Track> get ordered => [for (final i in _order) _items[i]];
  int get position => _pos;
  Track? get current => _order.isEmpty ? null : _items[_order[_pos]];
  List<Track> get upNext => _order.isEmpty
      ? const []
      : [for (final i in _order.skip(_pos + 1)) _items[i]];
  bool contains(Track t) => _items.contains(t);
  bool get needsRelatedFill =>
      repeat == RepeatMode.off &&
      _order.isNotEmpty &&
      _pos == _order.length - 1;

  void replace(List<Track> tracks, {int startIndex = 0}) {
    _items
      ..clear()
      ..addAll(tracks);
    _order = List.generate(tracks.length, (i) => i);
    _pos = tracks.isEmpty ? 0 : startIndex.clamp(0, tracks.length - 1);
    if (shuffle) setShuffle(true);
  }

  int? _nextPos({required bool userInitiated}) {
    if (_order.isEmpty) return null;
    if (repeat == RepeatMode.one && !userInitiated) return _pos;
    if (_pos + 1 < _order.length) return _pos + 1;
    return repeat == RepeatMode.off ? null : 0;
  }

  Track? peekNext() {
    final p = _nextPos(userInitiated: false);
    return p == null ? null : _items[_order[p]];
  }

  Track? next({bool userInitiated = false}) {
    final p = _nextPos(userInitiated: userInitiated);
    if (p == null) return null;
    _pos = p;
    return current;
  }

  Track? previous() {
    if (_order.isEmpty) return null;
    if (_pos > 0) _pos--;
    return current;
  }

  void jumpTo(int orderPos) {
    if (_order.isNotEmpty) _pos = orderPos.clamp(0, _order.length - 1);
  }

  void addAll(List<Track> tracks) {
    for (final t in tracks) {
      _items.add(t);
      _order.add(_items.length - 1);
    }
  }

  void playNext(Track t) {
    _items.add(t);
    _order.insert(_order.isEmpty ? 0 : _pos + 1, _items.length - 1);
  }

  void move(int from, int to) {
    final cur = _order[_pos];
    final v = _order.removeAt(from);
    _order.insert(to, v);
    _pos = _order.indexOf(cur);
  }

  void removeAt(int orderPos) {
    if (orderPos == _pos)
      return; // the playing track is removed by skipping, not here
    final cur = _order[_pos];
    _order.removeAt(orderPos);
    _pos = _order.indexOf(cur);
  }

  Map<String, Object?> toJson() => {
    'items': [for (final t in _items) t.toJson()],
    'order': _order,
    'pos': _pos,
    'shuffle': shuffle,
    'repeat': repeat.name,
  };

  /// Brings back a queue saved with [toJson]. Anything unreadable leaves the queue empty.
  void restore(Map<String, Object?> j) {
    try {
      final items = [
        for (final m in j['items']! as List)
          Track.fromJson((m as Map).cast<String, Object?>()),
      ];
      final order = (j['order']! as List).cast<int>();
      final pos = j['pos']! as int;
      if (order.any((i) => i < 0 || i >= items.length) ||
          pos < 0 ||
          pos >= order.length)
        return;
      _items
        ..clear()
        ..addAll(items);
      _order = [...order];
      _pos = pos;
      shuffle = j['shuffle'] == true;
      repeat = RepeatMode.values.asNameMap()[j['repeat']] ?? RepeatMode.off;
    } catch (_) {
      // an old or damaged save: start with an empty queue
    }
  }

  void setShuffle(bool on) {
    shuffle = on;
    if (_order.isEmpty) return;
    final cur = _order[_pos];
    if (on) {
      final rest = [
        for (var i = 0; i < _items.length; i++)
          if (i != cur) i,
      ]..shuffle(_random);
      _order = [cur, ...rest];
      _pos = 0;
    } else {
      _order = List.generate(_items.length, (i) => i);
      _pos = cur;
    }
  }
}
