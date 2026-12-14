import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'app/providers.dart';
import 'core/models.dart';
import 'update/update_check.dart';
import 'downloads/wave_downloads.dart';
import 'library/db.dart';
import 'library/drift_library_store.dart';
import 'library/playlist_import.dart';
import 'player/equalizer.dart';
import 'player/wave_handler.dart';
import 'settings/app_settings.dart';
import 'sources/extractor/extractor_source.dart';
import 'sources/music_repository.dart';
import 'sources/music_source.dart';
import 'sources/source_health.dart';
import 'sources/youtube/youtube_source.dart';
import 'taste/taste_profile.dart';

/// Everything the app is built from. `main()` and the on-device integration test both use this,
/// so the test exercises the real thing (real sites, real player, real database).
class AppServices {
  AppServices({
    required this.prefs,
    required this.library,
    required this.repo,
    required this.sources,
    required this.handler,
    required this.downloads,
    required this.taste,
    required this.equalizer,
    required this.importer,
    this.youtubePlaylist,
  });

  final SharedPreferences prefs;
  final DriftLibraryStore library;
  final MusicRepository repo;
  final Map<SourceId, MusicSource> sources;
  final WaveHandler handler;
  final WaveDownloads downloads;
  final TasteProfile taste;
  final Equalizer equalizer;
  final PlaylistImporter? importer;
  final Future<(String?, List<Track>)> Function(String)? youtubePlaylist;

  List<Override> get overrides => [
    sharedPrefsProvider.overrideWithValue(prefs),
    libraryProvider.overrideWithValue(library),
    repositoryProvider.overrideWithValue(repo),
    playerProvider.overrideWithValue(handler),
    downloadsProvider.overrideWithValue(downloads),
    tasteProvider.overrideWithValue(taste),
    equalizerProvider.overrideWithValue(equalizer),
    playlistImporterProvider.overrideWithValue(importer),
    youtubePlaylistProvider.overrideWithValue(youtubePlaylist),
    updateCheckProvider.overrideWithValue(checkForUpdate),
  ];
}

const _queueKey = 'queue';

/// [wrapSources] lets tests swap in a misbehaving source (e.g. a dead YouTube) without touching the rest.
Future<AppServices> bootstrap({
  List<MusicSource> Function(List<MusicSource>)? wrapSources,
}) async {
  await (await AudioSession.instance).configure(
    const AudioSessionConfiguration.music(),
  );

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsStore(prefs);
  final library = DriftLibraryStore(AppDatabase());
  final taste = tasteFromPrefs(prefs);
  final equalizer = Equalizer(prefs);

  final soundcloud = ExtractorSource(SourceId.soundcloud);
  final bandcamp = ExtractorSource(SourceId.bandcamp);
  var sources = <MusicSource>[YouTubeSource(), soundcloud, bandcamp];
  if (wrapSources != null) sources = wrapSources(sources);

  final repo = MusicRepository(
    sources: sources,
    health: SourceHealth(),
    alternates: library,
    timeout: const Duration(seconds: 15), // SoundCloud's first call can be slow
  );

  final handler = await AudioService.init(
    builder: () => WaveHandler(
      repo: repo,
      library: library,
      quality: () => settings.load().quality,
      saveQueue: (q) => unawaited(prefs.setString(_queueKey, q)),
      taste: taste,
      pipeline: equalizer.pipeline,
      smooth: () => settings.load().smoothTransitions,
      earbudWake: () => settings.load().earbudWake,
      // No window yet (or any more) = detached; open, or in recents, = anything else.
      appOpen: () => switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.detached => false,
        _ => true,
      },
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'net.mismatchwave.mismatch_wave.audio',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'drawable/ic_stat_wave',
    ),
  );

  handler.restoreQueue(prefs.getString(_queueKey));

  final yt = sources.whereType<YouTubeSource>().firstOrNull;
  final importer = yt == null
      ? null
      : PlaylistImporter(
          youtubeVideos: yt.videos,
          youtubePlaylist: (list) => yt.playlist(list),
          getText: (url) async => utf8.decode(
            (await http.get(
              url,
              headers: const {'User-Agent': 'Mozilla/5.0'},
            )).bodyBytes,
          ),
          search: repo.searchPreferring,
        );

  final downloads = WaveDownloads(
    repo: repo,
    library: library,
    quality: () => settings.load().quality,
  );
  await downloads.init();

  if (yt != null) unawaited(yt.warmUp());
  unawaited(soundcloud.warmUp());
  unawaited(bandcamp.warmUp());

  return AppServices(
    prefs: prefs,
    library: library,
    repo: repo,
    sources: {for (final s in sources) s.id: s},
    handler: handler,
    downloads: downloads,
    taste: taste,
    equalizer: equalizer,
    importer: importer,
    youtubePlaylist: yt == null ? null : (id) => yt.playlist(id, max: 100),
  );
}
