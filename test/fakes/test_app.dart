import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/app.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/music_repository.dart';
import 'package:mismatch_wave/sources/source_health.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_downloads.dart';
import 'fake_player.dart';
import 'fake_source.dart';
import 'memory_library.dart';

class TestEnv {
  TestEnv() {
    for (final s in [yt, sc, bc]) {
      sources[s.id] = s;
    }
  }
  final yt = FakeSource(SourceId.youtube);
  final sc = FakeSource(SourceId.soundcloud);
  final bc = FakeSource(SourceId.bandcamp);
  final sources = <SourceId, FakeSource>{};
  final player = FakePlayer();
  final downloads = FakeDownloads();
  final library = MemoryLibrary();
  late final repo = MusicRepository(
    sources: [yt, sc, bc],
    health: SourceHealth(),
    alternates: library,
  );
}

/// [prefs] defaults to a user who already picked Hindi and English (so the app opens on Home, not the language picker).
Future<TestEnv> pumpTestApp(
  WidgetTester tester, {
  TestEnv? env,
  List<Override> extra = const [],
  Map<String, Object> prefs = const {
    'languages': <String>['hindi', 'english'],
  },
}) async {
  // A phone-shaped screen (the default 800x600 hides the bottom of the player and fails taps).
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final shared = await SharedPreferences.getInstance();
  final e = env ?? TestEnv();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPrefsProvider.overrideWithValue(shared),
        libraryProvider.overrideWithValue(e.library),
        repositoryProvider.overrideWithValue(e.repo),
        playerProvider.overrideWithValue(e.player),
        downloadsProvider.overrideWithValue(e.downloads),
        ...extra,
      ],
      child: const MismatchApp(),
    ),
  );
  await tester.pump();
  return e;
}
