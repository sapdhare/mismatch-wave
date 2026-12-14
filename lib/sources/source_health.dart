import '../core/models.dart';

/// Spec 5.3. In-memory only; resets on app restart.
class SourceHealth {
  SourceHealth({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  static const failureThreshold = 3;
  static const window = Duration(minutes: 5);
  static const cooldown = Duration(minutes: 10);
  static const outageWindow = Duration(seconds: 20);

  final DateTime Function() _now;
  final _failures = <SourceId, List<DateTime>>{};
  final _downUntil = <SourceId, DateTime>{};
  final _lastNetwork = <SourceId, DateTime>{};
  final _lastCounted = <SourceId, DateTime>{};

  bool isDown(SourceId s) {
    final until = _downUntil[s];
    return until != null && _now().isBefore(until);
  }

  bool isAvailable(SourceId s) => !isDown(s);

  Set<SourceId> get down => {
    for (final s in SourceId.values)
      if (isDown(s)) s,
  };

  void recordSuccess(SourceId s) {
    _failures.remove(s);
    _downUntil.remove(s);
  }

  /// [network]: the failure was "could not connect / timed out". If another source failed that way moments ago the
  /// device has no connection, which is not any source's fault, so it must not mark sources down
  /// (a short tunnel would otherwise silence every source for 10 minutes).
  void recordFailure(SourceId s, {bool network = false}) {
    final now = _now();
    if (network) {
      final deviceOffline = _lastNetwork.entries.any(
        (e) => e.key != s && now.difference(e.value) <= outageWindow,
      );
      _lastNetwork[s] = now;
      if (deviceOffline) return;
      // Requests that fail together (six shelves loading at once) are one failure, not six.
      final counted = _lastCounted[s];
      if (counted != null && now.difference(counted) <= outageWindow) return;
      _lastCounted[s] = now;
    }
    if (_downUntil.containsKey(s)) {
      // Either still down (ignore) or a failed trial (re-arm the cooldown).
      if (!now.isBefore(_downUntil[s]!)) _downUntil[s] = now.add(cooldown);
      return;
    }
    final list = _failures.putIfAbsent(s, () => [])..add(now);
    list.removeWhere((t) => now.difference(t) > window);
    if (list.length >= failureThreshold) {
      _downUntil[s] = now.add(cooldown);
      _failures.remove(s);
    }
  }
}
