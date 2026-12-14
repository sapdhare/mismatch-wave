enum Verdict { ok, stalled, healthy }

/// Fed every few seconds with what the player is doing. Says when playback has been stuck too long
/// (a stream that stalls without ever reporting an error) and when it has run cleanly long enough
/// to forget earlier hiccups.
class StallWatch {
  StallWatch({this.stallTicks = 4, this.healthyTicks = 6});

  final int stallTicks;
  final int healthyTicks;

  Duration? _last;
  var _stuck = 0;
  var _healthy = 0;

  Verdict tick({
    required bool wantsToPlay,
    required bool ready,
    required Duration position,
  }) {
    final moved = _last != null && position != _last;
    _last = position;
    if (!wantsToPlay) {
      _stuck = _healthy = 0;
      return Verdict.ok;
    }
    if (ready && moved) {
      _stuck = 0;
      return ++_healthy >= healthyTicks ? Verdict.healthy : Verdict.ok;
    }
    _healthy = 0;
    if (++_stuck < stallTicks) return Verdict.ok;
    _stuck = 0;
    return Verdict.stalled;
  }
}
