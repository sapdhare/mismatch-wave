import 'dart:async';

/// Whether an earbud key may start music. Only a cold start is ever refused: nothing played yet in this run and no app
/// window exists (the app was not open, not even in recents) and the user switched "Earbud wake-up" off.
bool earbudsMayWake({
  required bool wakeUpOn,
  required bool playedThisRun,
  required bool appOpen,
}) => wakeUpOn || playedThisRun || appOpen;

/// Wired earbuds send the same "hook" key for every tap, and audio_service passes each one through unchanged.
/// This turns quick taps into the usual headset convention: 1 = play/pause, 2 = next, 3 = previous.
class HeadsetClicks {
  HeadsetClicks({
    required this.onSingle,
    required this.onDouble,
    required this.onTriple,
    this.window = const Duration(milliseconds: 350),
  });

  final void Function() onSingle;
  final void Function() onDouble;
  final void Function() onTriple;

  /// How long to wait for another tap before deciding.
  final Duration window;

  var _taps = 0;
  Timer? _timer;

  void click() {
    _taps++;
    _timer?.cancel();
    if (_taps >= 3) {
      _decide(); // nothing more to wait for
    } else {
      _timer = Timer(window, _decide);
    }
  }

  void _decide() {
    _timer?.cancel();
    final n = _taps;
    _taps = 0;
    switch (n) {
      case 1:
        onSingle();
      case 2:
        onDouble();
      default:
        onTriple();
    }
  }

  void dispose() => _timer?.cancel();
}
