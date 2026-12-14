import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/music_repository.dart';
import 'package:mismatch_wave/sources/source_health.dart';

import '../fakes/fake_source.dart';

void main() {
  late FakeSource yt, sc, bc;
  late SourceHealth health;
  late MemoryAlternatesStore store;
  late MusicRepository repo;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 9, 24, 12);
    yt = FakeSource(SourceId.youtube);
    sc = FakeSource(SourceId.soundcloud);
    bc = FakeSource(SourceId.bandcamp);
    health = SourceHealth(clock: () => now);
    store = MemoryAlternatesStore();
    repo = MusicRepository(
      sources: [yt, sc, bc],
      health: health,
      alternates: store,
      timeout: const Duration(milliseconds: 200),
      failoverSearchTimeout: const Duration(milliseconds: 200),
      clock: () => now,
    );
  });

  const net = SourceErrorKind.network;
  final haloYt = track(SourceId.youtube, 'Halo', 'Beyonce', secs: 261);
  final haloSc = track(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 262);

  group('search', () {
    test(
      'merges duplicates across sources and saves them as alternates',
      () async {
        yt.searchResults = [haloYt];
        sc.searchResults = [haloSc];
        final r = await repo.search('halo');
        expect(r.tracks, [haloYt]);
        expect(r.failed, isEmpty);
        expect((await store.alternatesFor(haloYt)).single.track, haloSc);
      },
    );

    test(
      'one failing source still returns the others and is reported',
      () async {
        yt.searchError = const SourceException(SourceId.youtube, net, 'down');
        sc.searchResults = [haloSc];
        final r = await repo.search('halo');
        expect(r.tracks, [haloSc]);
        expect(r.failed, {SourceId.youtube});
      },
    );

    test('a hanging source times out and counts as failed', () async {
      yt.hang = true;
      sc.searchResults = [haloSc];
      final r = await repo.search('halo');
      expect(r.failed, {SourceId.youtube});
      expect(r.tracks, [haloSc]);
    });

    test(
      'a source that is down is skipped silently (not called, not reported)',
      () async {
        for (var i = 0; i < 3; i++) {
          health.recordFailure(SourceId.youtube);
        }
        sc.searchResults = [haloSc];
        final r = await repo.search('halo');
        expect(yt.calls, isEmpty);
        expect(r.failed, isEmpty);
      },
    );

    test('trending merges all healthy sources', () async {
      yt.trendingResults = [haloYt];
      bc.trendingResults = [track(SourceId.bandcamp, 'Indie', 'Nobody')];
      final r = await repo.trending();
      expect(r.tracks.map((t) => t.source), [
        SourceId.youtube,
        SourceId.bandcamp,
      ]);
    });
  });

  group('resolveAudio', () {
    test('uses the track own source and picks the best candidate', () async {
      yt.audio[haloYt.id] = [
        cand('https://yt/lo', kbps: 48),
        cand('https://yt/hi', codec: AudioCodec.opus, kbps: 160),
      ];
      final p = await repo.resolveAudio(haloYt);
      expect(p.audio.url.toString(), 'https://yt/hi');
      expect(p.isFailover, isFalse);
      expect(p.playedFrom, haloYt);
    });

    test('caches until 5 minutes before expiry, then re-resolves', () async {
      yt.audio[haloYt.id] = [
        cand('https://yt/a', expiresAt: now.add(const Duration(hours: 6))),
      ];
      await repo.resolveAudio(haloYt);
      await repo.resolveAudio(haloYt);
      expect(yt.calls.where((c) => c.startsWith('audio')).length, 1);
      now = now.add(const Duration(hours: 5, minutes: 56));
      await repo.resolveAudio(haloYt);
      expect(yt.calls.where((c) => c.startsWith('audio')).length, 2);
    });

    test('forceRefresh and invalidate bypass the cache', () async {
      yt.audio[haloYt.id] = [cand('https://yt/a')];
      await repo.resolveAudio(haloYt);
      await repo.resolveAudio(haloYt, forceRefresh: true);
      repo.invalidate(haloYt);
      await repo.resolveAudio(haloYt);
      expect(yt.calls.where((c) => c.startsWith('audio')).length, 3);
    });

    test('fails over to a saved alternate without searching', () async {
      yt.audioError = const SourceException(SourceId.youtube, net, 'x');
      await store.saveAlternate(haloYt, MatchResult(haloSc, 1));
      sc.audio[haloSc.id] = [
        cand('https://sc/halo.mp3', codec: AudioCodec.mp3),
      ];
      final p = await repo.resolveAudio(haloYt);
      expect(p.isFailover, isTrue);
      expect(p.requested, haloYt);
      expect(p.playedFrom, haloSc);
      expect(sc.calls.any((c) => c.startsWith('search')), isFalse);
    });

    test('fails over by searching other sources and saves the match', () async {
      yt.audioError = const SourceException(
        SourceId.youtube,
        SourceErrorKind.unavailable,
        'removed',
      );
      sc.searchResults = [
        track(SourceId.soundcloud, 'Something Else', 'X'),
        haloSc,
      ];
      sc.audio[haloSc.id] = [cand('https://sc/halo')];
      final p = await repo.resolveAudio(haloYt);
      expect(p.playedFrom, haloSc);
      expect(sc.calls.first, 'search:beyonce halo');
      expect((await store.alternatesFor(haloYt)).single.track, haloSc);
      expect(
        health.isAvailable(SourceId.youtube),
        isTrue,
        reason: '"unavailable" is not a site outage',
      );
    });

    test(
      'network errors count against health; 3 of them take the source down',
      () async {
        yt.audioError = const SourceException(SourceId.youtube, net, 'x');
        sc.searchResults = [haloSc];
        sc.audio[haloSc.id] = [cand('https://sc/halo')];
        for (var i = 0; i < 3; i++) {
          repo.invalidate(haloYt);
          await repo.resolveAudio(haloYt);
          now = now.add(
            const Duration(seconds: 30),
          ); // failures spread over time; a burst counts once
        }
        expect(health.isDown(SourceId.youtube), isTrue);
        yt.calls.clear();
        repo.invalidate(haloYt);
        final p = await repo.resolveAudio(haloYt);
        expect(yt.calls, isEmpty, reason: 'down source is not even tried');
        expect(p.playedFrom, haloSc);
      },
    );

    test(
      'exclude skips a source (used after the player hits a dead URL twice)',
      () async {
        yt.audio[haloYt.id] = [cand('https://yt/a')];
        await store.saveAlternate(haloYt, MatchResult(haloSc, 1));
        sc.audio[haloSc.id] = [cand('https://sc/halo')];
        final p = await repo.resolveAudio(haloYt, exclude: {SourceId.youtube});
        expect(p.playedFrom, haloSc);
        expect(yt.calls, isEmpty);
      },
    );

    test(
      'nothing anywhere → TrackUnavailableException with every cause',
      () async {
        yt.audioError = const SourceException(SourceId.youtube, net, 'yt down');
        sc.searchResults = [];
        bc.searchError = const SourceException(
          SourceId.bandcamp,
          net,
          'bc down',
        );
        await expectLater(
          repo.resolveAudio(haloYt),
          throwsA(
            isA<TrackUnavailableException>().having(
              (e) => e.causes.length,
              'causes',
              greaterThanOrEqualTo(1),
            ),
          ),
        );
      },
    );

    test('a hanging source times out and fails over', () async {
      yt.hang = true;
      await store.saveAlternate(haloYt, MatchResult(haloSc, 1));
      sc.audio[haloSc.id] = [cand('https://sc/halo')];
      expect((await repo.resolveAudio(haloYt)).playedFrom, haloSc);
    });

    test(
      'downloaded tracks play from the local file without network',
      () async {
        final local = haloYt.copyWith(
          localPath:
              '/storage/emulated/0/Music/MisMatch Wave/Beyonce - Halo.m4a',
        );
        final p = await repo.resolveAudio(local);
        expect(p.isLocal, isTrue);
        expect(p.audio.url.scheme, 'file');
        expect(yt.calls, isEmpty);
        final content = haloYt.copyWith(
          localPath: 'content://media/external/audio/media/42',
        );
        expect((await repo.resolveAudio(content)).audio.url.scheme, 'content');
      },
    );
  });

  test('related never throws', () async {
    yt.searchError = const SourceException(SourceId.youtube, net, 'x');
    expect(await repo.related(haloYt), isEmpty);
  });

  test('searchPreferring asks YouTube only, and falls back to every source when YouTube fails or finds nothing', () async {
    yt.searchResults = [track(SourceId.youtube, 'Kesariya', 'Arijit Singh')];
    sc.searchResults = [track(SourceId.soundcloud, 'Kesariya', 'Arijit Singh')];
    expect(
      (await repo.searchPreferring('kesariya')).single.source,
      SourceId.youtube,
    );
    expect(sc.calls, isEmpty, reason: 'one request, not three');

    yt.searchError = const SourceException(
      SourceId.youtube,
      SourceErrorKind.network,
      'x',
    );
    expect(
      (await repo.searchPreferring('kesariya')).single.source,
      SourceId.soundcloud,
    );

    yt.searchError = null;
    yt.searchResults = [];
    expect(
      (await repo.searchPreferring('kesariya')).single.source,
      SourceId.soundcloud,
    );
  });
}
