import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:rxdart/rxdart.dart';

import '../core/models.dart';
import '../library/library_store.dart';
import '../sources/music_repository.dart';
import '../sources/stream_selector.dart';
import 'download_controller.dart';

/// Downloads a song to Music/MisMatch Wave:
/// background_downloader fetches the file, the Kotlin MediaBridge remuxes DASH m4a and writes tags + cover,
/// then the file is moved into shared storage and its content URI is stored in the library.
///
/// ponytail: progressive streams only (YouTube m4a, Bandcamp mp3, SoundCloud mp3). An HLS-only song reports
/// "can't be downloaded yet"; segment joining is the upgrade path (see the storage research report).
class WaveDownloads implements DownloadController {
  WaveDownloads({
    required this.repo,
    required this.library,
    required this.quality,
    MethodChannel? media,
    http.Client? client,
    FileDownloader? downloader,
  }) : _media = media ?? const MethodChannel('mismatch_wave/media'),
       _http = client ?? http.Client(),
       _fd = downloader ?? FileDownloader();

  final MusicRepository repo;
  final LibraryStore library;
  final AudioQuality Function() quality;
  final MethodChannel _media;
  final http.Client _http;
  final FileDownloader _fd;

  final _jobs = BehaviorSubject<List<DownloadJob>>.seeded(const []);
  final _byKey = <String, DownloadJob>{};
  final _tasks = <String, DownloadTask>{}; // track key -> task
  final _trackOf = <String, Track>{}; // task id -> track

  @override
  Stream<List<DownloadJob>> get jobs => _jobs.stream;

  Future<void> init() async {
    _fd.configureNotification(
      running: const TaskNotification('Downloading', '{displayName}'),
      complete: const TaskNotification('Saved', '{displayName}'),
      error: const TaskNotification('Download failed', '{displayName}'),
      paused: const TaskNotification('Paused', '{displayName}'),
      progressBar: true,
    );
    _fd.updates.listen(_onUpdate);
    await _fd.start();
  }

  void _set(
    Track t,
    DownloadStatus s, {
    double? progress,
    String? error,
    bool remove = false,
  }) {
    if (remove) {
      _byKey.remove(t.key);
    } else {
      _byKey[t.key] = (_byKey[t.key] ?? DownloadJob(t, s)).copyWith(
        status: s,
        progress: progress,
        error: error,
      );
    }
    _jobs.add(_byKey.values.toList());
  }

  static String _safe(String s) =>
      s.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();

  @override
  Future<void> download(Track track, DownloadKind kind) async {
    final existing = _byKey[track.key]?.status;
    if (existing == DownloadStatus.queued ||
        existing == DownloadStatus.running ||
        existing == DownloadStatus.paused)
      return;
    if (track.localPath != null) return;
    _set(track, DownloadStatus.queued, progress: 0);
    try {
      // Only for the progress notification: ask, but never make the download wait for the answer
      // (the request can hang, e.g. when the dialog is dismissed or the permission was just granted).
      unawaited(
        _fd.permissions
            .request(PermissionType.notifications)
            .then<void>((_) {}, onError: (_) {}),
      );
      final pick = StreamSelector.forDownload(
        await repo.audioCandidatesFor(track),
        quality(),
      );
      if (pick == null || pick.isHls) {
        throw const FormatException("This song can't be downloaded yet.");
      }
      final task = DownloadTask(
        url: pick.url.toString(),
        headers: pick.headers,
        filename:
            '${_safe(track.artist)} - ${_safe(track.title)}.${pick.fileExtension}',
        directory: 'downloads/${track.key.hashCode.toUnsigned(32)}',
        baseDirectory: BaseDirectory.applicationSupport,
        updates: Updates.statusAndProgress,
        retries: 3,
        allowPause: true,
        displayName: '${track.artist} - ${track.title}',
      );
      _tasks[track.key] = task;
      _trackOf[task.taskId] = track;
      if (!await _fd.enqueue(task))
        throw const FormatException("Couldn't start the download.");
    } catch (e) {
      _set(
        track,
        DownloadStatus.failed,
        error: e is FormatException ? e.message : e.toString(),
      );
    }
  }

  void _onUpdate(TaskUpdate u) {
    final track = _trackOf[u.task.taskId];
    if (track == null) return;
    switch (u) {
      case TaskProgressUpdate():
        if (u.progress >= 0)
          _set(track, DownloadStatus.running, progress: u.progress);
      case TaskStatusUpdate():
        switch (u.status) {
          case TaskStatus.enqueued || TaskStatus.waitingToRetry:
            _set(track, DownloadStatus.queued);
          case TaskStatus.running:
            _set(track, DownloadStatus.running);
          case TaskStatus.paused:
            _set(track, DownloadStatus.paused);
          case TaskStatus.complete:
            unawaited(_finish(track, u.task as DownloadTask));
          case TaskStatus.failed || TaskStatus.notFound || TaskStatus.canceled:
            _set(
              track,
              DownloadStatus.failed,
              error: u.exception?.description ?? 'Download failed',
            );
        }
    }
  }

  Future<void> _finish(Track track, DownloadTask task) async {
    try {
      var path = await task.filePath();
      if (path.endsWith('.m4a')) {
        // YouTube serves DASH (fragmented) m4a; remux into a plain file so tags and duration are right.
        final out = '${path.substring(0, path.length - 4)}.remux.m4a';
        await _media.invokeMethod<bool>('remuxToM4a', {
          'src': path,
          'dst': out,
        });
        await File(path).delete();
        await File(out).rename(path);
      }
      try {
        await _media.invokeMethod<bool>('tag', {
          'path': path,
          'title': track.title,
          'artist': track.artist,
          'cover': await _cover(track),
        });
      } on PlatformException {
        // An untagged song is still a saved song.
      }
      final uri = await _fd.uri.moveFileToSharedStorage(
        Uri.file(path),
        SharedStorage.audio,
        directory: 'MisMatch Wave',
      );
      if (uri == null)
        throw const FormatException(
          "Couldn't save the file to your music folder.",
        );
      await library.setLocalPath(track, uri.toString());
      _set(track, DownloadStatus.complete, remove: true);
    } catch (e) {
      _set(
        track,
        DownloadStatus.failed,
        error: e is FormatException ? e.message : e.toString(),
      );
    }
  }

  Future<Uint8List?> _cover(Track t) async {
    final url = t.artworkUrl;
    if (url == null) return null;
    try {
      final r = await _http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      return r.statusCode == 200 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> pause(DownloadJob job) async {
    final t = _tasks[job.track.key];
    if (t != null) await _fd.pause(t);
  }

  @override
  Future<void> resume(DownloadJob job) async {
    final t = _tasks[job.track.key];
    if (t != null)
      await _fd.resume(t); // only valid once the "paused" status has arrived
  }

  @override
  Future<void> retry(DownloadJob job) async {
    _set(job.track, DownloadStatus.failed, remove: true);
    await download(job.track, DownloadKind.audio);
  }

  @override
  Future<void> delete(Track track) async {
    final p = track.localPath;
    try {
      if (p != null && p.startsWith('content://')) {
        await _media.invokeMethod<bool>('deleteMedia', {'uri': p});
      } else if (p != null) {
        await File(p).delete();
      }
    } catch (_) {
      // Already gone or not ours to delete: clearing the library entry is what matters.
    }
    await library.setLocalPath(track, null);
  }
}
