import '../core/models.dart';
import '../sources/music_repository.dart';

class PlaylistSummary {
  const PlaylistSummary(this.id, this.name, this.trackCount);
  final int id;
  final String name;
  final int trackCount;
}

/// Everything the user keeps: favorites, playlists, history, downloads and saved failover alternates.
/// Implemented by [DriftLibraryStore] (SQLite) and, in tests, by `MemoryLibrary`.
abstract class LibraryStore implements AlternatesStore {
  static const historyLimit = 500;

  /// Most recent first, one row per song.
  Stream<List<Track>> watchRecent({int limit = 12});
  Future<void> addHistory(Track t);

  Stream<List<Track>> watchFavorites();
  Stream<bool> watchIsFavorite(String key);
  Future<void> setFavorite(Track t, bool on);

  Stream<List<PlaylistSummary>> watchPlaylists();
  Future<int> createPlaylist(String name);
  Future<void> renamePlaylist(int id, String name);
  Future<void> deletePlaylist(int id);
  Future<void> addToPlaylist(int id, Track t);
  Stream<List<Track>> watchPlaylistTracks(int id);

  /// [from] and [to] are indices; [to] is already adjusted (ReorderableListView.onReorderItem).
  Future<void> movePlaylistItem(int id, int from, int to);
  Future<void> removeFromPlaylist(int id, int index);

  Stream<List<Track>> watchDownloaded();

  /// Stores (or clears, with null) where the downloaded file lives.
  Future<void> setLocalPath(Track t, String? path);

  /// Spec section 6: one JSON file with everything. Import merges and never removes.
  Future<Map<String, Object?>> exportJson();
  Future<void> importJson(Map<String, Object?> data);
}

/// "source:id" → (source name, id). Ids can contain ':' (URLs), so only the first one splits.
({String source, String id}) splitTrackKey(String key) {
  final i = key.indexOf(':');
  return (source: key.substring(0, i), id: key.substring(i + 1));
}
