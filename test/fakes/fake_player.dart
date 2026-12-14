import 'dart:async';

import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/player/play_queue.dart';
import 'package:mismatch_wave/player/player_controller.dart';

class FakePlayer implements PlayerController {
  final _state = StreamController<PlayerUiState>.broadcast();
  final _pos = StreamController<Duration>.broadcast();
  PlayerUiState _value = PlayerUiState.idle;
  final calls = <String>[];

  void emit(PlayerUiState s) {
    _value = s;
    _state.add(s);
  }

  void emitPosition(Duration d) => _pos.add(d);

  @override
  Stream<PlayerUiState> get state async* {
    yield _value;
    yield* _state.stream;
  }

  @override
  PlayerUiState get value => _value;
  @override
  Stream<Duration> get position => _pos.stream;

  @override
  Future<void> playTracks(List<Track> tracks, {int startIndex = 0}) async {
    calls.add('playTracks:${tracks[startIndex].id}');
    emit(
      PlayerUiState(
        current: tracks[startIndex],
        playedFrom: tracks[startIndex],
        upNext: tracks.skip(startIndex + 1).toList(),
        playing: true,
      ),
    );
  }

  @override
  Future<void> startRadio(Track t) async {
    calls.add('radio:${t.id}');
    await playTracks([t]);
  }

  @override
  Future<void> togglePlay() async => calls.add('togglePlay');
  @override
  Future<void> seekTo(Duration d) async => calls.add('seek:${d.inSeconds}');
  @override
  Future<void> skipNext() async => calls.add('next');
  @override
  Future<void> skipPrevious() async => calls.add('previous');
  @override
  Future<void> jumpToUpNext(int index) async => calls.add('jump:$index');
  @override
  void playNext(Track t) => calls.add('playNext:${t.id}');
  @override
  void addToQueue(Track t) => calls.add('addToQueue:${t.id}');
  @override
  void moveUpNext(int from, int to) => calls.add('move:$from>$to');
  @override
  void removeUpNext(int index) => calls.add('remove:$index');
  @override
  void toggleShuffle() => calls.add('shuffle');
  @override
  void cycleRepeat() => calls.add(
    'repeat:${RepeatMode.values[(_value.repeat.index + 1) % 3].name}',
  );
  @override
  Future<void> close() async {
    calls.add('close');
    emit(PlayerUiState.idle);
  }
}
