import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/downloads/download_controller.dart';

class FakeDownloads implements DownloadController {
  final calls = <String>[];

  @override
  Stream<List<DownloadJob>> get jobs => Stream.value(const []);
  @override
  Future<void> download(Track track, DownloadKind kind) async =>
      calls.add('download:${track.id}');
  @override
  Future<void> pause(DownloadJob job) async => calls.add('pause');
  @override
  Future<void> resume(DownloadJob job) async => calls.add('resume');
  @override
  Future<void> retry(DownloadJob job) async => calls.add('retry');
  @override
  Future<void> delete(Track track) async => calls.add('delete:${track.id}');
}
