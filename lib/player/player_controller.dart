import 'package:flutter/foundation.dart';

import '../core/models.dart';
import 'play_queue.dart';

@immutable
class PlayerNotice {
  const PlayerNotice(this.id, this.kind, this.text);
  final int id; // increases; the UI shows each id once
  final NoticeKind kind;
  final String text;
}

enum NoticeKind { unavailable, offline, error }

@immutable
class PlayerUiState {
  const PlayerUiState({
    this.current,
    this.playedFrom,
    this.upNext = const [],
    this.playing = false,
    this.loading = false,
    this.duration,
    this.shuffle = false,
    this.repeat = RepeatMode.off,
    this.notice,
  });

  static const idle = PlayerUiState();

  /// The track the user chose (identity for history/favorites).
  final Track? current;

  /// Where the audio actually comes from; differs from [current] after a failover.
  final Track? playedFrom;
  final List<Track> upNext;
  final bool playing;
  final bool loading;
  final Duration? duration;
  final bool shuffle;
  final RepeatMode repeat;
  final PlayerNotice? notice;
}

abstract class PlayerController {
  Stream<PlayerUiState> get state;
  PlayerUiState get value;
  Stream<Duration> get position;
  Future<void> playTracks(List<Track> tracks, {int startIndex = 0});
  Future<void> togglePlay();

  /// Stops the music and empties the queue: the player closes and the next launch starts fresh.
  Future<void> close();

  /// Plays [t] and keeps going with songs like it (repeat is switched off, autoplay only runs without it).
  Future<void> startRadio(Track t);
  Future<void> seekTo(Duration d);
  Future<void> skipNext();
  Future<void> skipPrevious();
  Future<void> jumpToUpNext(int index); // index into upNext
  void playNext(Track t);
  void addToQueue(Track t);
  void moveUpNext(
    int from,
    int to,
  ); // indices into upNext, `to` already adjusted (onReorderItem)
  void removeUpNext(int index);
  void toggleShuffle();
  void cycleRepeat();
}
