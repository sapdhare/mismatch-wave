import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/track_matcher.dart';

Track tr(
  SourceId s,
  String title,
  String artist, {
  int? secs,
  String? genre,
  String? id,
}) => Track(
  source: s,
  id: id ?? '$title|$artist',
  title: title,
  artist: artist,
  url: 'u',
  duration: secs == null ? null : Duration(seconds: secs),
  genre: genre,
);

void main() {
  group('normalize', () {
    test('strips official-video noise, brackets and accents', () {
      final n = TrackMatcher.normalize(
        'Beyoncé - Halo (Official Music Video) [HD]',
        'BeyoncéVEVO',
      );
      expect(n.title, 'halo');
      expect(n.artist, 'beyonce');
    });
    test('splits "Artist - Title" when the uploader is a label channel', () {
      final n = TrackMatcher.normalize(
        'Pegboard Nerds - Hero (feat. Elizaveta)',
        'Monstercat',
      );
      expect(n.title, 'hero');
      expect(n.artistTokens, containsAll(['pegboard', 'nerds', 'elizaveta']));
    });
    test('strips " - Topic" channels', () {
      expect(
        TrackMatcher.normalize('Get Lucky', 'Daft Punk - Topic').artist,
        'daft punk',
      );
    });
    test('records version tags', () {
      expect(
        TrackMatcher.normalize('Song (Slowed + Reverb)', 'A').versionTags,
        {'slowed', 'reverb'},
      );
      expect(
        TrackMatcher.normalize('Song - Live at Wembley', 'A').versionTags,
        {'live'},
      );
      expect(TrackMatcher.normalize('Live Forever', 'Oasis').versionTags, {
        'live',
      });
    });
  });

  group('matchScore', () {
    test('YouTube official video matches SoundCloud upload', () {
      final yt = tr(
        SourceId.youtube,
        'Daft Punk - Get Lucky (Official Audio) ft. Pharrell Williams, Nile Rodgers',
        'Daft Punk',
        secs: 369,
      );
      final sc = tr(
        SourceId.soundcloud,
        'Get Lucky (feat. Pharrell Williams & Nile Rodgers)',
        'Daft Punk',
        secs: 367,
      );
      expect(TrackMatcher.matchScore(yt, sc), greaterThanOrEqualTo(0.75));
    });
    test('Topic channel matches VEVO upload', () {
      final a = tr(SourceId.youtube, 'Halo', 'Beyoncé - Topic', secs: 261);
      final b = tr(
        SourceId.soundcloud,
        'Beyoncé - Halo (Official Video)',
        'BeyonceVEVO',
        secs: 263,
      );
      expect(TrackMatcher.matchScore(a, b), isNotNull);
    });
    test('version guard rejects remix vs original, both directions', () {
      final orig = tr(
        SourceId.youtube,
        'Blinding Lights',
        'The Weeknd',
        secs: 200,
      );
      final remix = tr(
        SourceId.soundcloud,
        'Blinding Lights (Remix)',
        'The Weeknd',
        secs: 200,
      );
      expect(TrackMatcher.matchScore(orig, remix), isNull);
      expect(TrackMatcher.matchScore(remix, orig), isNull);
    });
    test('duration more than 5 s apart is rejected', () {
      final a = tr(SourceId.youtube, 'Halo', 'Beyonce', secs: 261);
      expect(
        TrackMatcher.matchScore(
          a,
          tr(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 267),
        ),
        isNull,
      );
      expect(
        TrackMatcher.matchScore(
          a,
          tr(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 266),
        ),
        isNotNull,
      );
    });
    test('unknown duration needs score >= 0.9', () {
      final a = tr(SourceId.youtube, 'Halo', 'Beyonce');
      expect(
        TrackMatcher.matchScore(a, tr(SourceId.bandcamp, 'Halo', 'Beyonce')),
        isNotNull,
      );
      // title only half matching → score 0.6*0.5 + 0.4 = 0.7 < 0.9
      expect(
        TrackMatcher.matchScore(
          a,
          tr(SourceId.bandcamp, 'Halo Theme', 'Beyonce'),
        ),
        isNull,
      );
    });
    test('a 30 s SoundCloud snippet is an unknown length, not a real one', () {
      final snippet = tr(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 30);
      expect(
        TrackMatcher.matchScore(
          snippet,
          tr(SourceId.bandcamp, 'Halo', 'Beyonce', secs: 261),
        ),
        isNotNull,
      );
      expect(
        TrackMatcher.matchScore(
          snippet,
          tr(SourceId.bandcamp, 'Halo Theme', 'Beyonce', secs: 261),
        ),
        isNull,
      );
    });
    test('ringtone / tribute / lullaby copies are not the song', () {
      final a = tr(
        SourceId.soundcloud,
        'The Fate of Ophelia',
        'Taylor Swift',
        secs: 30,
      );
      expect(
        TrackMatcher.matchScore(
          a,
          tr(
            SourceId.bandcamp,
            'TAYLOR SWIFT - THE FATE OF OPHELIA (IPHONE RINGTONE)',
            'Ringtunz',
            secs: 42,
          ),
        ),
        isNull,
      );
      expect(
        TrackMatcher.matchScore(
          a,
          tr(
            SourceId.bandcamp,
            'The Fate of Ophelia (Lullaby Version)',
            'Taylor Swift',
          ),
        ),
        isNull,
      );
    });
    test('different songs by the same artist do not match', () {
      final a = tr(SourceId.youtube, 'Halo', 'Beyonce', secs: 261);
      expect(
        TrackMatcher.matchScore(
          a,
          tr(SourceId.soundcloud, 'Single Ladies', 'Beyonce', secs: 261),
        ),
        isNull,
      );
    });
  });

  group('bestMatch', () {
    test('picks the highest score and ignores the original itself', () {
      final o = tr(SourceId.youtube, 'Crazy In Love', 'Beyonce', secs: 236);
      // title Jaccard 3/4 → 0.6*0.75 + 0.4 = 0.85: passes, but weaker
      final weak = tr(
        SourceId.soundcloud,
        'Crazy In Love Again',
        'Beyonce',
        secs: 236,
      );
      final strong = tr(
        SourceId.soundcloud,
        'Crazy In Love',
        'Beyonce',
        secs: 237,
        id: 'sc2',
      );
      final r = TrackMatcher.bestMatch(o, [o, weak, strong]);
      expect(r!.track, strong);
      expect(r.score, greaterThan(0.9));
    });
    test('returns null when nothing passes', () {
      final o = tr(SourceId.youtube, 'Halo', 'Beyonce', secs: 261);
      expect(
        TrackMatcher.bestMatch(o, [
          tr(SourceId.soundcloud, 'Other', 'Else', secs: 261),
        ]),
        isNull,
      );
    });
  });

  group('group (search merging)', () {
    test(
      'merges duplicates, primary follows source order, keeps rank order',
      () {
        final groups = TrackMatcher.group({
          SourceId.youtube: [
            tr(SourceId.youtube, 'Halo (Official Video)', 'Beyonce', secs: 261),
            tr(SourceId.youtube, 'Single Ladies', 'Beyonce', secs: 199),
          ],
          SourceId.soundcloud: [
            tr(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 262, genre: 'R&B'),
            tr(SourceId.soundcloud, 'Indie Thing', 'Nobody', secs: 100),
          ],
          SourceId.bandcamp: [],
        });
        expect(groups.map((g) => g.primary.title).toList(), [
          'Halo (Official Video)',
          'Single Ladies',
          'Indie Thing',
        ]);
        final halo = groups.first;
        expect(halo.primary.source, SourceId.youtube);
        expect(halo.alternates.single.track.source, SourceId.soundcloud);
        expect(
          halo.primary.genre,
          'R&B',
          reason: 'primary inherits genre from the alternate',
        );
      },
    );
    test(
      'a SoundCloud-first duplicate still ends up with YouTube as primary',
      () {
        final groups = TrackMatcher.group({
          SourceId.soundcloud: [
            tr(SourceId.soundcloud, 'Halo', 'Beyonce', secs: 262),
          ],
          SourceId.youtube: [
            tr(SourceId.youtube, 'Other', 'X', secs: 10),
            tr(SourceId.youtube, 'Other2', 'Y', secs: 10),
            tr(SourceId.youtube, 'Halo', 'Beyonce', secs: 261),
          ],
        });
        final halo = groups.firstWhere((g) => g.primary.title == 'Halo');
        expect(halo.primary.source, SourceId.youtube);
        expect(halo.alternates.single.track.source, SourceId.soundcloud);
      },
    );
  });
}
