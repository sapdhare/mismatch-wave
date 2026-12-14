import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

import '../core/models.dart';
import '../library/library_store.dart';
import '../sources/music_repository.dart';
import '../taste/languages.dart';
import '../taste/recommender.dart';
import '../taste/taste_profile.dart';
import 'headset_clicks.dart';
import 'play_queue.dart';
import 'player_controller.dart';
import 'stall_watch.dart';
import 'transition.dart';

/// The one object that plays music. It is the audio_service handler (notification, lock screen, headset buttons)
/// and, at the same time, the [PlayerController] the UI talks to.
///
/// Design (verified on the emulator, see the playback research):
/// - the handler owns the queue; just_audio holds at most [current, preloaded next]
/// - the next song is resolved ~15 s before the end and appended, so the switch has no gap
/// - a 403/404 (expired URL, dead source) is invisible to Dart except as PlayerException(code 0): refresh the URL
///   once, then fail over to another source, then skip
class WaveHandler extends BaseAudioHandler
    with SeekHandler
    implements PlayerController {
  WaveHandler({
    required this.repo,
    required this.library,
    required this.quality,
    this.saveQueue,
    this.taste,
    this.smooth,
    this.earbudWake,
    this.appOpen,
    AudioPipeline? pipeline,
    AudioPlayer? player,
  }) : player =
           player ??
           AudioPlayer(
             useProxyForRequestHeaders: false,
             audioPipeline: pipeline,
           ) {
    _wire();
  }

  final MusicRepository repo;
  final LibraryStore library;
  final AudioQuality Function() quality;

  /// Where the queue is kept so it comes back after Android kills the app.
  final void Function(String)? saveQueue;

  /// Learns from full plays and early skips, and ranks autoplay. null in tests that don't care.
  final TasteProfile? taste;

  /// Smooth transitions (Settings). null = off.
  final bool Function()? smooth;

  /// "Earbud wake-up" (Settings). null = on. Off: earbud keys can't start music in an app that was not open.
  final bool Function()? earbudWake;

  /// Whether the app has a window (open, or in recents). null = yes.
  final bool Function()? appOpen;
  var _playedThisRun = false;
  bool get _earbudsAsleep => !earbudsMayWake(
    wakeUpOn: earbudWake?.call() ?? true,
    playedThisRun: _playedThisRun,
    appOpen: appOpen?.call() ?? true,
  );
  var _fadeToken = 0; // a newer fade cancels an older one
  var _endFading = false;
  String? _saved;
  final AudioPlayer player;

  static const _preloadAt = Duration(seconds: 15);
  static const _watchEvery = Duration(seconds: 5);
  static const _offlineRetryEvery = Duration(seconds: 10);
  static const _offlineRetries =
      60; // ~10 minutes of waiting for the network, then it is up to the user

  // Earbud taps: 1 = play/pause, 2 = next, 3 = previous (audio_service sends every tap as the same button).
  late final _headset = HeadsetClicks(
    onSingle: () => super.click(MediaButton.media),
    onDouble: () => skipNext(),
    onTriple: () => skipPrevious(),
  );

  final _q = PlayQueue();
  final _ui = BehaviorSubject<PlayerUiState>.seeded(PlayerUiState.idle);

  var _epoch =
      0; // bumps on every (re)start; results from older starts are dropped
  var _starting = false;
  var _loading = false;
  var _errors = 0; // player errors on the current song
  var _skipStreak = 0; // songs given up on in a row
  var _noticeId = 0;
  PlayerNotice? _notice;
  Track? _playedFrom;
  var _nextQueued = false;
  var _preloading = false;
  PlayableAudio? _nextAudio;
  String? _preloadFailedFor;
  final _watch = StallWatch();
  Timer? _offlineRetry;
  var _started = false; // the current song really began playing (not still loading, not failed)
  String? _historied;
  var _lastPos = Duration.zero; // last position seen while playing; after an error the player itself reports 0
  var _offlineTries = 0;

  // ---- PlayerController ----

  @override
  Stream<PlayerUiState> get state => _ui.stream;
  @override
  PlayerUiState get value => _ui.value;
  @override
  Stream<Duration> get position => player.positionStream;

  @override
  Future<void> playTracks(List<Track> tracks, {int startIndex = 0}) {
    if (tracks.isEmpty) return Future.value();
    _leaving();
    _q.replace(tracks, startIndex: startIndex);
    return _playFresh();
  }

  @override
  Future<void> startRadio(Track t) {
    _q.repeat = RepeatMode.off;
    return playTracks([t]);
  }

  @override
  Future<void> togglePlay() async {
    if (_q.current == null) return;
    final s = player.processingState;
    final dead = s == ProcessingState.idle || s == ProcessingState.completed;
    if (player.playing && !dead) return player.pause();
    if (dead) {
      _errors = 0;
      return _start(
        position: s == ProcessingState.completed ? Duration.zero : _lastPos,
      );
    }
    unawaited(player.play());
  }

  @override
  Future<void> seekTo(Duration d) => player.seek(d);

  @override
  Future<void> skipNext() {
    final was = _q.current;
    if (_q.next(userInitiated: true) == null) return Future.value();
    if (was != null) _left(was);
    return _playFresh();
  }

  @override
  Future<void> skipPrevious() {
    if (player.position > const Duration(seconds: 3) || _q.position == 0)
      return player.seek(Duration.zero);
    _leaving();
    _q.previous();
    return _playFresh();
  }

  @override
  Future<void> jumpToUpNext(int index) {
    _leaving();
    _q.jumpTo(_q.position + 1 + index);
    return _playFresh();
  }

  @override
  void playNext(Track t) {
    _q.playNext(t);
    _queueChanged();
  }

  @override
  void addToQueue(Track t) {
    if (_q.current == null) {
      unawaited(playTracks([t]));
      return;
    }
    _q.addAll([t]);
    _queueChanged();
  }

  @override
  void moveUpNext(int from, int to) {
    _q.move(_q.position + 1 + from, _q.position + 1 + to);
    _queueChanged();
  }

  @override
  void removeUpNext(int index) {
    _q.removeAt(_q.position + 1 + index);
    _queueChanged();
  }

  @override
  void toggleShuffle() {
    _q.setShuffle(!_q.shuffle);
    _queueChanged();
  }

  @override
  void cycleRepeat() {
    _q.repeat =
        RepeatMode.values[(_q.repeat.index + 1) % RepeatMode.values.length];
    _queueChanged();
  }

  // ---- audio_service (notification, lock screen, headset) ----

  @override
  Future<void> play() async {
    if (_earbudsAsleep) return;
    final s = player.processingState;
    if (_q.current != null &&
        (s == ProcessingState.idle || s == ProcessingState.completed))
      return togglePlay();
    unawaited(player.play());
  }

  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    if (_earbudsAsleep) return;
    if (button == MediaButton.media) {
      _headset.click();
      return;
    }
    return super.click(button); // dedicated next/previous keys (most Bluetooth earbuds) go straight through
  }

  @override
  Future<void> pause() {
    _offlineRetry
        ?.cancel(); // the user wants it quiet: stop waiting for the network
    return player.pause();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);
  @override
  Future<void> skipToNext() => _earbudsAsleep ? Future.value() : skipNext();
  @override
  Future<void> skipToPrevious() =>
      _earbudsAsleep ? Future.value() : skipPrevious();

  // ---- the car (Android Auto browses and controls the app through this same service) ----

  MediaItem _folder(String id, String title) => MediaItem(id: id, title: title, playable: false);

  /// The songs behind a car folder: 'recent', 'favorites' or 'playlist:<id>'.
  Future<List<Track>> _carSongs(String folder) async {
    try {
      if (folder == 'recent') return await library.watchRecent(limit: 50).first;
      if (folder == 'favorites') return await library.watchFavorites().first;
      if (folder.startsWith('playlist:')) {
        return await library.watchPlaylistTracks(int.parse(folder.substring(9))).first;
      }
    } catch (_) {
      // an unreadable folder is an empty one; the car must never see an error
    }
    return const [];
  }

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    switch (parentMediaId) {
      case AudioService.browsableRootId:
        return [_folder('recent', 'Recently played'), _folder('favorites', 'Favorites'), _folder('playlists', 'Playlists')];
      case AudioService.recentRootId: // the "pick up where you left off" tile
        final c = _q.current;
        return c == null ? const [] : [_item(c, c.duration)];
      case 'playlists':
        try {
          return [for (final p in await library.watchPlaylists().first) _folder('playlist:${p.id}', p.name)];
        } catch (_) {
          return const [];
        }
    }
    // A song's id carries its folder, so playing it can queue the rest of that folder.
    return [for (final t in await _carSongs(parentMediaId)) _item(t, t.duration).copyWith(id: '$parentMediaId|${t.key}')];
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    final bar = mediaId.indexOf('|');
    if (bar < 0) return;
    final songs = await _carSongs(mediaId.substring(0, bar));
    if (songs.isEmpty) return;
    final at = songs.indexWhere((t) => t.key == mediaId.substring(bar + 1));
    await playTracks(songs, startIndex: at < 0 ? 0 : at);
  }

  /// "Play <something> on MisMatch Wave" by voice; plain "play music" plays what was played last.
  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    if (query.trim().isEmpty) {
      final songs = await _carSongs('recent');
      if (songs.isNotEmpty) await playTracks(songs);
      return;
    }
    final found = cleanShelf(await repo.searchPreferring(query));
    if (found.isNotEmpty) await startRadio(found.first);
  }

  @override
  Future<void> stop() async {
    _epoch++;
    _offlineRetry?.cancel();
    await player.stop();
    return super.stop();
  }

  @override
  Future<void> close() async {
    await stop();
    _starting = false; // stop() orphans an in-flight start, which would leave these set and the notification up
    _loading = false;
    _q.replace(const []);
    _playedFrom = null;
    _saved = null;
    saveQueue?.call(
      '',
    ); // restoreQueue can't read '', so the next launch starts with no player
    mediaItem.add(null);
    _queueChanged();
  }

  /// Swiping the app away from recents closes the player instead of leaving the music playing.
  @override
  Future<void> onTaskRemoved() => close();

  // ---- internals ----

  void _wire() {
    player.playerEventStream.listen((_) => _emit());
    player.errorStream.listen(_onPlayerError);
    player.currentIndexStream.listen(_onIndex);
    player.positionStream.listen((p) {
      if (player.processingState == ProcessingState.ready) _lastPos = p;
      _maybePreload(p);
      _endFade(p);
    });
    player.durationStream.listen((d) {
      final c = _q.current;
      if (c != null && d != null) mediaItem.add(_item(c, d));
    });
    player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) _onCompleted();
    });
    Timer.periodic(_watchEvery, (_) => _watchdog());
  }

  MediaItem _item(Track t, Duration? d) => MediaItem(
    id: t.key,
    title: t.title,
    artist: t.artist,
    artUri: t.artworkUrl == null ? null : Uri.tryParse(t.artworkUrl!),
    duration: d ?? t.duration,
  );

  void _emit() {
    if (player.playing) _playedThisRun = true;
    final cur = _q.current;
    _ui.add(
      PlayerUiState(
        current: cur,
        playedFrom: cur == null ? null : (_playedFrom ?? cur),
        upNext: _q.upNext,
        playing: player.playing,
        loading: _loading,
        duration: player.duration ?? cur?.duration,
        shuffle: _q.shuffle,
        repeat: _q.repeat,
        notice: _notice,
      ),
    );
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _loading
            ? AudioProcessingState.loading
            : const {
                ProcessingState.idle: AudioProcessingState.idle,
                ProcessingState.loading: AudioProcessingState.loading,
                ProcessingState.buffering: AudioProcessingState.buffering,
                ProcessingState.ready: AudioProcessingState.ready,
                ProcessingState.completed: AudioProcessingState.completed,
              }[player.processingState]!,
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: _q.position,
      ),
    );
  }

  void _postNotice(NoticeKind kind, String text) =>
      _notice = PlayerNotice(++_noticeId, kind, text);

  void _queueChanged() {
    _dropPreload();
    _emit();
  }

  void _dropPreload() {
    if (!_nextQueued) return;
    _nextQueued = false;
    _nextAudio = null;
    unawaited(player.removeAudioSourceAt(1).catchError((_) {}));
  }

  Future<void> _playFresh() async {
    _errors = 0;
    _offlineTries = 0;
    _playedFrom = null;
    _emit(); // the new song shows at once
    final epoch = _epoch;
    await _fadeOut();
    if (epoch != _epoch)
      return; // stopped (or another change started) during the fade
    return _start();
  }

  /// A short fade instead of a hard cut (and its click) when the song changes by hand.
  Future<void> _fadeOut() async {
    _fadeToken++;
    if (!player.playing || player.processingState != ProcessingState.ready)
      return; // silent already (ended, loading)
    for (final v in [0.6, 0.3, 0.1]) {
      await player.setVolume(v);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    // Silence the old song and give the volume back right away, so no path (stop, video, failure) stays quiet.
    await player.pause();
    await player.setVolume(1);
  }

  /// Fetch the next song's link now, so Next (or the switch at the end) starts at once.
  void _prefetchNext() {
    final next = _q.peekNext();
    if (next != null)
      unawaited(
        repo
            .resolveAudio(next, quality: quality())
            .then<void>((_) {}, onError: (_) {}),
      );
  }

  AudioSource _source(AudioCandidate a) =>
      AudioSource.uri(a.url, headers: a.headers.isEmpty ? null : a.headers);

  /// Resolve (with failover) and play the queue's current song.
  Future<void> _start({
    Duration position = Duration.zero,
    bool refreshFirst = false,
    Set<SourceId> exclude = const {},
  }) async {
    final track = _q.current;
    if (track == null) return;
    final epoch = ++_epoch;
    _offlineRetry?.cancel();
    _lastPos = position;
    _started = false;
    _starting = true;
    _loading = true;
    _nextQueued = false;
    _preloading = false;
    _preloadFailedFor = null;
    mediaItem.add(_item(track, track.duration));
    _emit();

    var refresh = refreshFirst;
    var excluded = {...exclude};
    SourceId? lastSource;
    var offline = false;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final p = await repo.resolveAudio(
            track,
            quality: quality(),
            exclude: excluded,
            forceRefresh: refresh,
          );
          if (epoch != _epoch) return;
          lastSource = p.playedFrom.source;
          await player.setAudioSource(
            _source(p.audio),
            initialPosition: position == Duration.zero ? null : position,
          );
          if (epoch != _epoch) return;
          _loading = false;
          _volumeUp();
          unawaited(player.play());
          _onTrackStarted(track, p);
          return;
        } on PlayerInterruptedException {
          return; // a newer load replaced this one
        } on PlayerException catch (e) {
          debugPrint(
            '[wave] player error on ${track.key} attempt=$attempt src=$lastSource code=${e.code} msg=${e.message}',
          );
          if (epoch != _epoch) return;
          if (!refresh && attempt == 0) {
            refresh = true; // the URL may just have expired
          } else if (lastSource != null) {
            excluded = {
              ...excluded,
              lastSource,
            }; // that source's stream is dead: fail over
            refresh = true;
          }
        } on TrackUnavailableException catch (e) {
          debugPrint(
            '[wave] unavailable ${track.key}: ${e.causes.join(' | ')}',
          );
          offline =
              e.causes.isNotEmpty &&
              e.causes.every((c) => c.kind == SourceErrorKind.network);
          break;
        } catch (e, st) {
          debugPrint('[wave] unexpected error on ${track.key}: $e $st');
          break;
        }
      }
      if (epoch == _epoch) await _giveUp(track, offline: offline, at: position);
    } finally {
      if (epoch == _epoch) {
        _starting = false;
        _loading = false;
        _emit();
      }
    }
  }

  Future<void> _giveUp(
    Track track, {
    required bool offline,
    required Duration at,
  }) async {
    debugPrint(
      '[wave] giving up on ${track.key} "${track.title}" offline=$offline',
    );
    // Whatever was playing before this song must not keep going under a screen that shows the failed one.
    if (offline) {
      if (_offlineTries == 0)
        _postNotice(
          NoticeKind.offline,
          "You're offline. It will carry on when you're back online.",
        );
      await player.stop();
      // No network is not the song's fault: keep it and its place, and try again until the network is back.
      if (_offlineTries++ < _offlineRetries) {
        _offlineRetry = Timer(_offlineRetryEvery, () {
          if (_q.current?.key == track.key) unawaited(_start(position: at));
        });
      }
      return;
    }
    if (++_skipStreak >= 5) {
      _skipStreak = 0;
      _postNotice(NoticeKind.error, "Couldn't play these songs right now.");
      await player.stop();
      return;
    }
    _postNotice(
      NoticeKind.unavailable,
      'Skipped "${track.title}" (unavailable right now).',
    );
    if (_q.next(userInitiated: true) == null) {
      await player.stop();
      return;
    }
    _errors = 0;
    _playedFrom = null;
    await _start();
  }

  void _onTrackStarted(Track track, PlayableAudio? audio) {
    _skipStreak = 0;
    _offlineTries = 0;
    _started = true;
    _playedFrom = audio?.playedFrom ?? track;
    mediaItem.add(_item(track, player.duration));
    _prefetchNext();
    unawaited(_fillRelated(track));
    _emit();
  }

  /// The user moved on from [t]: in the first 30 s that is a skip, past the middle it counts as heard.
  void _left(Track t) {
    if (!_started)
      return; // it never played (still loading, or failed): nothing was heard
    _maybeHistory();
    taste?.left(t, heard: _lastPos, length: player.duration ?? t.duration);
  }

  void _leaving() {
    final c = _q.current;
    if (c != null) _left(c);
  }

  /// A song counts as listened to ("Jump back in") after 30 s, so browsing previews does not fill the history.
  void _maybeHistory() {
    final c = _q.current;
    if (c == null ||
        !_started ||
        _lastPos < const Duration(seconds: 30) ||
        _historied == c.key)
      return;
    _historied = c.key;
    unawaited(library.addHistory(c).catchError((_) {}));
  }

  /// Autoplay: when the queue is about to run out, append the best next songs (spec: approach C).
  Future<void> _fillRelated(Track track) async {
    if (!_q.needsRelatedFill) return;
    final t = taste ?? TasteProfile();
    final candidates = <Track>[];
    try {
      candidates.addAll(await repo.related(track));
      // Songs of an artist the user loves keep the mix personal and give sources without "related" something to follow.
      final own = (artistOf(track) ?? track.artist).toLowerCase();
      final favs = t.topArtists(3).where((a) => a.toLowerCase() != own).toList()
        ..shuffle();
      if (favs.isNotEmpty || candidates.length < 5) {
        candidates.addAll(
          await repo.searchPreferring(
            '${favs.isNotEmpty ? favs.first : own} songs',
          ),
        );
      }
    } catch (_) {
      // suggestions are a bonus; never let them disturb playback
    }
    if (_q.current?.key != track.key || !_q.needsRelatedFill) return;
    final fresh = rankNext(
      current: track,
      candidates: candidates,
      taste: t,
      queued: _q.ordered,
    );
    if (fresh.isEmpty) return;
    _q.addAll(fresh);
    _prefetchNext();
    _emit();
  }

  void _onIndex(int? i) {
    if (i != 1 || !_nextQueued) return; // auto-advanced into the preloaded slot
    _nextQueued = false;
    final audio = _nextAudio;
    _nextAudio = null;
    _lastPos = Duration.zero;
    final prev = _q.current;
    if (prev != null) taste?.played(prev);
    final t = _q.next();
    unawaited(
      player.removeAudioSourceAt(0).catchError((_) {}),
    ); // slot 1 becomes slot 0, playback continues
    _volumeUp();
    if (t == null) return;
    _errors = 0;
    _onTrackStarted(t, audio);
  }

  bool get _smooth => smooth?.call() ?? false;

  /// The last seconds of a song fade down (Smooth transitions). Seeking back out of them restores the volume.
  void _endFade(Duration pos) {
    final v =
        _smooth &&
            !_starting &&
            _q.repeat != RepeatMode.one &&
            player.processingState == ProcessingState.ready
        ? endFadeVolume(pos, player.duration)
        : 1.0;
    if (v < 1) {
      _endFading = true;
      _fadeToken++;
      unawaited(player.setVolume(v));
    } else if (_endFading && pos > const Duration(seconds: 2)) {
      _endFading = false;
      unawaited(player.setVolume(1));
    }
  }

  /// A new song starts: fade in when Smooth transitions is on, else straight to full volume.
  void _volumeUp() {
    _endFading = false;
    final token = ++_fadeToken;
    if (!_smooth) {
      unawaited(player.setVolume(1));
      return;
    }
    unawaited(() async {
      for (final v in fadeInSteps()) {
        if (token != _fadeToken) return;
        await player.setVolume(v);
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }());
  }

  void _maybePreload(Duration pos) {
    if (_nextQueued || _preloading || _starting || _q.repeat == RepeatMode.one)
      return;
    final d = player.duration;
    if (d == null || d - pos > _preloadAt) return;
    final next = _q.peekNext();
    if (next == null || next.key == _preloadFailedFor) return;
    unawaited(_preload(next));
  }

  Future<void> _preload(Track next) async {
    _preloading = true;
    final epoch = _epoch;
    try {
      final p = await repo.resolveAudio(next, quality: quality());
      if (epoch != _epoch || _starting) return;
      await player.addAudioSource(_source(p.audio));
      _nextQueued = true;
      _nextAudio = p;
    } catch (_) {
      _preloadFailedFor = next
          .key; // the normal (gapped) start will handle failover when it is due
    } finally {
      _preloading = false;
    }
  }

  void _onCompleted() {
    debugPrint(
      '[wave] completed ${_q.current?.key} at ${player.position} of ${player.duration}',
    );
    if (_starting || _q.current == null) return;
    taste?.played(_q.current!);
    if (_q.repeat == RepeatMode.one) {
      unawaited(player.seek(Duration.zero));
      unawaited(player.play());
      return;
    }
    if (_q.next() == null) {
      unawaited(player.pause());
      _emit();
      return;
    }
    unawaited(_playFresh());
  }

  void _onPlayerError(PlayerException e) {
    if (_starting || _q.current == null) return;
    debugPrint(
      '[wave] mid-play error on ${_q.current!.key} at ${player.position} code=${e.code} msg=${e.message}',
    );
    _recover();
  }

  /// Something is wrong with the running stream: 1st time refresh the URL, later use another source, then give up.
  void _recover() {
    _errors++;
    if (_errors > 4) {
      unawaited(_giveUp(_q.current!, offline: false, at: _lastPos));
      return;
    }
    unawaited(
      _start(
        position: _lastPos,
        refreshFirst: true,
        exclude: _errors >= 2 && _playedFrom != null
            ? {_playedFrom!.source}
            : const {},
      ),
    );
  }

  /// Shows the queue saved by [saveQueue] (paused, at the same place); play carries on from there.
  void restoreQueue(String? saved) {
    if (saved == null || _q.current != null) return;
    try {
      final j = jsonDecode(saved) as Map<String, Object?>;
      _q.restore((j['queue']! as Map).cast<String, Object?>());
      _lastPos = Duration(milliseconds: j['atMs'] as int? ?? 0);
    } catch (_) {
      return; // unreadable save: start empty
    }
    final c = _q.current;
    if (c != null) mediaItem.add(_item(c, c.duration));
    _saved = saved;
    _emit();
  }

  // ponytail: one small prefs write per 5 s while playing (position changes); fine for a few hundred songs.
  void _save() {
    final save = saveQueue;
    if (save == null || _q.current == null) return;
    final s = jsonEncode({
      'queue': _q.toJson(),
      'atMs': _lastPos.inMilliseconds,
    });
    if (s == _saved) return;
    _saved = s;
    save(s);
  }

  /// A stream can stall without ever reporting an error; without this the music would just stop.
  void _watchdog() {
    _save();
    _maybeHistory();
    if (_starting || _q.current == null) return;
    final s = player.processingState;
    final v = _watch.tick(
      wantsToPlay:
          player.playing &&
          s != ProcessingState.idle &&
          s != ProcessingState.completed,
      ready: s == ProcessingState.ready,
      position: player.position,
    );
    if (v == Verdict.healthy)
      _errors = 0; // it ran cleanly for a while: earlier hiccups are forgiven
    if (v == Verdict.stalled) {
      debugPrint(
        '[wave] stalled ${_q.current!.key} at ${player.position} state=$s',
      );
      _recover();
    }
  }
}
