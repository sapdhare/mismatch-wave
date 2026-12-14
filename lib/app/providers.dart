import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../downloads/download_controller.dart';
import '../library/library_store.dart';
import '../library/playlist_import.dart';
import '../player/equalizer.dart';
import '../player/player_controller.dart';
import '../settings/app_settings.dart';
import '../sources/music_repository.dart';
import '../sources/youtube/youtube_parsing.dart';
import '../taste/languages.dart';
import '../taste/recommender.dart';
import '../taste/taste_profile.dart';
import '../theme/artwork_color.dart';
import '../theme/genre_palette.dart';
import '../theme/palettes.dart';
import '../update/update_check.dart';

// Overridden in main() (and in tests).
final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPrefsProvider'),
);
final libraryProvider = Provider<LibraryStore>(
  (ref) => throw UnimplementedError('libraryProvider'),
);
final repositoryProvider = Provider<MusicRepository>(
  (ref) => throw UnimplementedError('repositoryProvider'),
);
final playerProvider = Provider<PlayerController>(
  (ref) => throw UnimplementedError('playerProvider'),
);
final downloadsProvider = Provider<DownloadController>(
  (ref) => throw UnimplementedError('downloadsProvider'),
);

class SettingsNotifier extends Notifier<AppSettings> {
  late final SettingsStore _store = SettingsStore(
    ref.read(sharedPrefsProvider),
  );

  @override
  AppSettings build() => _store.load();

  Future<void> update(AppSettings s) async {
    state = s;
    await _store.save(s);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

final playerStateProvider = StreamProvider<PlayerUiState>(
  (ref) => ref.watch(playerProvider).state,
);
final currentTrackProvider = Provider<Track?>(
  (ref) => ref.watch(playerStateProvider).value?.current,
);
final positionProvider = StreamProvider<Duration>(
  (ref) => ref.watch(playerProvider).position,
);

final _paletteCacheProvider = Provider<Map<String, PaletteId>>((ref) => {});

/// Spec 3: genre → keywords → album-art hue → Violet. Only the player uses this.
class PlayerPalette extends Notifier<PaletteId> {
  // Shown while a new track's art is analysed, so the player does not flash to Violet.
  var _last = PaletteId.violet;

  @override
  PaletteId build() => _last = _resolve();

  PaletteId _resolve() {
    final locked = ref.watch(settingsProvider.select((s) => s.lockedPalette));
    if (locked != null) return locked;
    final t = ref.watch(currentTrackProvider);
    if (t == null) return PaletteId.violet;
    final cache = ref.read(_paletteCacheProvider);
    final hit = cache[t.key];
    if (hit != null) return hit;
    final text = GenrePalette.fromTrackText(t);
    if (text != null) return cache[t.key] = text;
    final art = t.artworkUrl;
    if (art == null) return cache[t.key] = PaletteId.violet;
    unawaited(
      paletteFromArtwork(NetworkImage(art)).then((p) {
        final id = cache[t.key] = p ?? PaletteId.violet;
        if (ref.mounted && ref.read(currentTrackProvider)?.key == t.key)
          state = _last = id;
      }),
    );
    return _last;
  }
}

final playerPaletteProvider = NotifierProvider<PlayerPalette, PaletteId>(
  PlayerPalette.new,
);

final trendingProvider = FutureProvider<SearchOutcome>(
  (ref) => ref.watch(repositoryProvider).trending(),
);
/// Songs only: full movies, hour-long compilations and clips never show in search results.
final searchProvider = FutureProvider.autoDispose.family<SearchOutcome, String>((ref, q) async {
  final r = await ref.watch(repositoryProvider).search(q);
  return SearchOutcome([for (final g in r.groups) if (isSong(g.primary)) g], r.failed);
});

/// The one taste profile; bootstrap overrides it with the instance the player also uses.
final tasteProvider = Provider<TasteProfile>(
  (ref) => tasteFromPrefs(ref.watch(sharedPrefsProvider)),
);

TasteProfile tasteFromPrefs(SharedPreferences prefs) {
  Map<String, Object?>? saved;
  try {
    saved = (jsonDecode(prefs.getString('taste') ?? 'null') as Map?)
        ?.cast<String, Object?>();
  } catch (_) {
    saved = null; // damaged: start fresh
  }
  return TasteProfile(
    saved: saved,
    onSave: (j) => unawaited(prefs.setString('taste', jsonEncode(j))),
  );
}

/// What Home shows about the user's taste. Read once and kept until pull-to-refresh or a follow,
/// so Home does not reshuffle while it is being looked at.
final homeTasteProvider =
    Provider<({List<String> artists, List<String> languages})>((ref) {
      final t = ref.watch(tasteProvider);
      return (artists: t.topArtists(12), languages: t.topLanguages());
    });

/// A Home shelf: single songs only, tagged with its language so plays teach the taste profile.
/// Cached for the session; pull to refresh reloads.
final shelfProvider = FutureProvider.autoDispose
    .family<List<Track>, (String, String?)>((ref, key) async {
      final (query, lang) = key;
      final keep = ref
          .keepAlive(); // alive while loading (a tap may be waiting for it)...
      try {
        final tracks = cleanShelf(await _shelfSongs(ref, query, lang));
        if (tracks.isEmpty) keep.close(); // ...but an empty answer (offline?) is not remembered: it is tried again next time
        return lang == null
            ? tracks
            : [
                for (final t in tracks)
                  t.copyWith(tags: [...t.tags, 'lang:$lang']),
              ];
      } catch (_) {
        keep.close();
        rethrow;
      }
    });

/// A shelf's songs: a `chart:<playlist>` query reads YouTube's weekly chart (what is popular right now);
/// if the chart cannot be read the same shelf is a plain search, so it is never empty because of it.
Future<List<Track>> _shelfSongs(Ref ref, String query, String? lang) async {
  if (!query.startsWith('chart:')) {
    return ref.watch(repositoryProvider).searchPreferring(query);
  }
  try {
    final got = await ref.read(youtubePlaylistProvider)?.call(query.substring(6).split('#').first);
    if (got != null && got.$2.isNotEmpty) return got.$2;
  } catch (_) {
    // fall back to a search below
  }
  return ref
      .watch(repositoryProvider)
      .searchPreferring('top ${languageById(lang ?? '')?.q ?? 'hindi'} songs');
}

/// Asks GitHub whether a newer APK exists. null = never ask (tests).
final updateCheckProvider = Provider<Future<AppUpdate?> Function()?>((ref) => null);

final openUrlProvider = Provider<Future<void> Function(Uri)>(
  (ref) => (url) async {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  },
);

/// Reads a YouTube playlist. null where there is no YouTube source (tests).
final youtubePlaylistProvider =
    Provider<Future<(String?, List<Track>)> Function(String)?>((ref) => null);

/// Suggestions while typing a search (the ones YouTube shows). Waits for a pause in typing first.
final suggestionsProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, q) async {
      if (q.trim().isEmpty) return const [];
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!ref.mounted) return const [];
      final r = await http.get(
        Uri.https('suggestqueries.google.com', '/complete/search', {
          'client': 'firefox',
          'ds': 'yt',
          'q': q,
        }),
      );
      return parseSuggestions(utf8.decode(r.bodyBytes)).take(8).toList();
    });

/// An artist page: their own original songs from many searches, most popular first.
final artistSongsProvider = StreamProvider.autoDispose
    .family<List<Track>, String>((ref, artist) {
      // Songs show as soon as the first searches answer; the list grows (still most popular first) as the rest arrive.
      final repo = ref.watch(repositoryProvider);
      final all = <Track>[];
      final out = StreamController<List<Track>>();
      // One quick single-page search shows songs after one round-trip; the deep ones (3 pages each) fill in the rest.
      final queries = [
        ('$artist songs', 1),
        for (final q in artistQueries(artist)) (q, 3),
      ];
      var left = queries.length;
      for (final (q, pages) in queries) {
        unawaited(
          repo
              .searchPreferring(q, pages: pages)
              .catchError((_) => <Track>[])
              .then((r) {
                if (out.isClosed) return;
                all.addAll(r);
                left--;
                final songs = originalsBy(artist, all);
                if (songs.isNotEmpty || left == 0)
                  out.add(
                    songs,
                  ); // "no songs" only once every search has answered
                if (left == 0) out.close();
              }),
        );
      }
      ref.onDispose(out.close);
      return out.stream;
    });

/// Imports playlists from YouTube / Spotify / JioSaavn links. null where there is no YouTube source (tests).
final playlistImporterProvider = Provider<PlaylistImporter?>((ref) => null);

/// null where there is no audio pipeline (tests, desktop).
final equalizerProvider = Provider<Equalizer?>((ref) => null);

final recentProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryProvider).watchRecent(limit: 12),
);
final historyProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryProvider).watchRecent(limit: 500),
);
final favoritesProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryProvider).watchFavorites(),
);
final isFavoriteProvider = StreamProvider.autoDispose.family<bool, String>(
  (ref, key) => ref.watch(libraryProvider).watchIsFavorite(key),
);
final playlistsProvider = StreamProvider<List<PlaylistSummary>>(
  (ref) => ref.watch(libraryProvider).watchPlaylists(),
);
final playlistTracksProvider = StreamProvider.autoDispose
    .family<List<Track>, int>(
      (ref, id) => ref.watch(libraryProvider).watchPlaylistTracks(id),
    );
final downloadedProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryProvider).watchDownloaded(),
);
final downloadJobsProvider = StreamProvider<List<DownloadJob>>(
  (ref) => ref.watch(downloadsProvider).jobs,
);
