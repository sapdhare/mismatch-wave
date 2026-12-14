import '../core/models.dart';

/// One music site. Implementations throw only [SourceException] for expected failures.
abstract class MusicSource {
  SourceId get id;

  /// [pages] > 1 asks for more results where the site pages them (YouTube); others ignore it.
  Future<List<Track>> search(String query, {int pages = 1});
  Future<List<Track>> trending();
  Future<List<Track>> related(Track track);
  Future<List<AudioCandidate>> audioCandidates(Track track);
}
