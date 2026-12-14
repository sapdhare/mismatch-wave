import '../core/models.dart';

// ponytail: audio only in v1. Video downloads (video + audio kept as two files) come later.
enum DownloadKind { audio }

enum DownloadStatus { queued, running, paused, failed, complete }

class DownloadJob {
  const DownloadJob(this.track, this.status, {this.progress = 0, this.error});
  final Track track;
  final DownloadStatus status;

  /// 0..1; 0 while the size is still unknown.
  final double progress;
  final String? error;

  DownloadJob copyWith({
    DownloadStatus? status,
    double? progress,
    String? error,
  }) => DownloadJob(
    track,
    status ?? this.status,
    progress: progress ?? this.progress,
    error: error ?? this.error,
  );
}

abstract class DownloadController {
  /// Jobs that are not finished yet. Finished songs show up through the library (`watchDownloaded`).
  Stream<List<DownloadJob>> get jobs;
  Future<void> download(Track track, DownloadKind kind);
  Future<void> pause(DownloadJob job);
  Future<void> resume(DownloadJob job);
  Future<void> retry(DownloadJob job);

  /// Removes the file and clears the track's local path.
  Future<void> delete(Track track);
}
