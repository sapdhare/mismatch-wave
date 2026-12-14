/// Smooth transitions: a song fades out over its last seconds and the next one fades in.
/// ponytail: fade out, then fade in (no overlap). True crossfade needs a second player; add it as its own step.
const endFade = Duration(seconds: 4);
const _floor = 0.05; // never fully silent: no click when the next song starts

/// The volume at [pos] of a song [dur] long: full, then down over the last [endFade]. Songs under 20 s are left alone.
double endFadeVolume(Duration pos, Duration? dur) {
  if (dur == null || dur < const Duration(seconds: 20)) return 1;
  final left = dur - pos;
  if (left >= endFade) return 1;
  return (left.inMilliseconds / endFade.inMilliseconds).clamp(_floor, 1.0);
}

/// Volumes for the first ~1.4 s of a song (one step every 200 ms).
Iterable<double> fadeInSteps() => const [0.2, 0.35, 0.5, 0.65, 0.8, 0.9, 1.0];
