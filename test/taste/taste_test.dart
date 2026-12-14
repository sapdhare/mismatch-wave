import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/taste/languages.dart';
import 'package:mismatch_wave/taste/recommender.dart';
import 'package:mismatch_wave/taste/taste_profile.dart';

Track tr(
  String title,
  String artist, {
  int? secs,
  String? id,
  SourceId s = SourceId.youtube,
  List<String> tags = const [],
  int? views,
}) => Track(
  source: s,
  id: id ?? '$title|$artist',
  title: title,
  artist: artist,
  url: 'u',
  duration: secs == null ? null : Duration(seconds: secs),
  tags: tags,
  views: views,
);

void main() {
  group('artistOf', () {
    test('a normal artist channel is the artist', () {
      expect(artistOf(tr('Dai Dai (Official Video)', 'Shakira')), 'Shakira');
      expect(artistOf(tr('Anti-Hero', 'Taylor Swift - Topic')), 'Taylor Swift');
    });
    test(
      'a label channel is not an artist: the singer is found in the title',
      () {
        expect(
          artistOf(tr('Tum Hi Ho | Aashiqui 2 | Arijit Singh', 'T-Series')),
          'Arijit Singh',
        );
        expect(
          artistOf(
            tr('Karan Aujla - For A Reason (Official Video)', 'Rehaan Records'),
          ),
          'Karan Aujla',
        );
        expect(
          artistOf(tr('Some Song | Full Video', 'Zee Music Company')),
          isNull,
        );
      },
    );
    test('only the first of several artists', () {
      expect(artistOf(tr('Song', 'Shakira, Burna Boy')), 'Shakira');
      expect(artistOf(tr('Song', 'Diljit Dosanjh & Sia')), 'Diljit Dosanjh');
    });
  });

  group('artistOf: real Indian label uploads and awkward names', () {
    test('"Song - Film | Singer" from a label: the singer, not the song', () {
      expect(
        artistOf(tr('Tum Se Hi - Jab We Met | Mohit Chauhan', 'T-Series')),
        'Mohit Chauhan',
      );
      expect(
        artistOf(tr('Tum Se Hi - Jab We Met | Mohit Chauhan', 'YRF')),
        'Mohit Chauhan',
      );
      expect(
        artistOf(
          tr('Chaleya | Jawan | Arijit Singh, Shilpa Rao', 'Desi Melodies'),
        ),
        'Arijit Singh',
      );
    });
    test(
      'a label with no singer in the title has no artist (never the song name)',
      () {
        expect(artistOf(tr('Tum Se Hi - Jab We Met', 'YRF')), isNull);
        expect(artistOf(tr('Some Song | Full Video', 'Desi Melodies')), isNull);
      },
    );
    test('a famous name is only found as a whole word', () {
      expect(
        artistOf(tr('No Doubts (Official Video)', 'Zee Music Company')),
        isNull,
      );
      expect(
        artistOf(tr('Shubh Mangal Title Track', 'Sony Music India')),
        isNull,
      );
      expect(artistOf(tr('Think Twice', 'Some Label Records')), isNull);
      expect(artistOf(tr('Elevated | Shubh', 'Sony Music India')), 'Shubh');
    });
    test('names with "&", "," or "x" that belong to the name are kept', () {
      expect(artistOf(tr('Song', 'Lil Nas X')), 'Lil Nas X');
      expect(artistOf(tr('Song', 'Tyler, The Creator')), 'Tyler, The Creator');
      expect(artistOf(tr('Song', 'Earth, Wind & Fire')), 'Earth, Wind & Fire');
      expect(artistOf(tr('Song', 'Salim-Sulaiman')), 'Salim-Sulaiman');
    });
    test(
      'real artists whose name has a label-looking word are still artists',
      () {
        expect(artistOf(tr('Song', 'Studio Killers')), 'Studio Killers');
        expect(
          artistOf(tr('Song', 'Official HIGE DANDism')),
          'Official HIGE DANDism',
        );
        expect(
          artistOf(tr('Song', 'Digital Underground')),
          'Digital Underground',
        );
      },
    );
  });

  group('languageOf: no false language from a substring', () {
    test('BTS inside "Doubts" is not K-pop', () {
      expect(
        languageOf(tr('No Doubts (Official Video)', 'Zee Music Company')),
        isNull,
      );
    });
  });

  group('isSong', () {
    test('normal-length songs with compilation-like words are songs', () {
      for (final t in [
        'Back To Back',
        'Best of You',
        'Non-Stop',
        '24 Hours',
        'Strobe (Original Mix)',
        'Mix Tape',
      ]) {
        expect(
          isSong(tr(t, 'Artist', secs: t.contains('Strobe') ? 420 : 200)),
          isTrue,
          reason: t,
        );
      }
    });
    test('unknown or long length still catches compilations', () {
      expect(isSong(tr('Best of Arijit Singh | Jukebox', 'T-Series')), isFalse);
      expect(isSong(tr('Non Stop Punjabi Mashup', 'DJ', secs: 700)), isFalse);
      expect(isSong(tr('Music Mix 2026', 'DJ', secs: 3600)), isFalse);
      expect(isSong(tr('Dhurandhar Full Movie HD', 'Movies')), isFalse);
      expect(isSong(tr('Parte 8 de 11', 'Pleasure Online')), isFalse, reason: 'a movie cut into parts');
      expect(isSong(tr('29520212345_hindi_movie_FULL', 'Synthwreck')), isFalse);
      expect(isSong(tr('Part of Your World', 'Ariel')), isTrue);
      expect(isSong(tr('Doctor Sleep Full movie Hindi Dubbed', 'Warad03', secs: 242)), isFalse, reason: 'a short upload titled as a movie');
      expect(isSong(tr('Dhurandhar | Full Hindi Movie', 'Movies', secs: 9000)), isFalse);
    });
  });

  group('languageOf', () {
    test(
      'tag first, then known artist, then words in the title, then the script',
      () {
        expect(languageOf(tr('x', 'y', tags: ['lang:tamil'])), 'tamil');
        expect(languageOf(tr('Kesariya', 'Arijit Singh')), 'hindi');
        expect(languageOf(tr('New Punjabi Song 2026', 'Someone')), 'punjabi');
        expect(languageOf(tr('ਮੇਰਾ ਗੀਤ', 'Someone')), 'punjabi');
        expect(languageOf(tr('नया गाना', 'Someone')), 'hindi');
        expect(languageOf(tr('Night Drive', 'Someone')), isNull);
      },
    );
  });

  group('cleanShelf', () {
    test('drops compilations, 30 s previews, very short clips and duplicate titles', () {
      final out = cleanShelf([
        tr('Kesariya', 'Arijit Singh', secs: 268, id: 'a'),
        tr('Best of Arijit Singh | Jukebox', 'T-Series', secs: 3600, id: 'b'),
        tr('Non Stop Punjabi Mashup', 'DJ', secs: 700, id: 'c'),
        tr('GOOSE COAT', 'Surf7', secs: 30, id: 'd', s: SourceId.soundcloud),
        tr('Intro', 'X', secs: 40, id: 'e'),
        tr('Kesariya (Official Video)', 'Sony Music India', secs: 270, id: 'f'),
        tr('Bandcamp song', 'Band', id: 'g', s: SourceId.bandcamp),
      ]);
      expect(out.map((t) => t.id), ['a', 'g']);
    });
  });

  group('TasteProfile', () {
    late DateTime now;
    late TasteProfile p;
    setUp(() {
      now = DateTime.utc(2026, 9, 26);
      p = TasteProfile(clock: () => now);
    });

    test('plays and likes raise an artist; the favourite comes first', () {
      p.played(tr('A', 'Arijit Singh'));
      p.liked(tr('B', 'Karan Aujla'));
      expect(p.topArtists(5), ['Karan Aujla', 'Arijit Singh']);
      expect(p.topLanguages(), ['punjabi', 'hindi']);
    });

    test('old listening fades: two weeks later a play counts half', () {
      p.played(tr('A', 'Arijit Singh'));
      now = now.add(const Duration(days: 14));
      expect(p.artistScore('Arijit Singh'), closeTo(0.5, 0.01));
    });

    test('a new favourite overtakes an old one (taste changes)', () {
      for (var i = 0; i < 3; i++) {
        p.played(tr('A$i', 'Arijit Singh'));
      }
      now = now.add(const Duration(days: 60));
      p.played(tr('B', 'Karan Aujla'));
      expect(p.topArtists(1), ['Karan Aujla']);
    });

    test('an early skip lowers the artist and remembers the song', () {
      final t = tr('A', 'Arijit Singh');
      p.skipped(t);
      expect(p.wasSkipped(t.key), isTrue);
      expect(p.artistScore('Arijit Singh'), lessThan(0));
      expect(
        p.topArtists(5),
        isEmpty,
        reason: 'disliked artists are not "your artists"',
      );
    });

    test('followed artists always come first', () {
      p.played(tr('A', 'Arijit Singh'));
      p.follow('AP Dhillon', true);
      expect(p.topArtists(5).first, 'AP Dhillon');
      p.follow('AP Dhillon', false);
      expect(p.topArtists(5), ['Arijit Singh']);
    });

    test('leaving a song: under 30 s is a skip (counted once), past half is a play, in between is nothing', () {
      const len = Duration(seconds: 200);
      final a = tr('A', 'Arijit Singh', id: 'a');
      p.left(a, heard: const Duration(seconds: 5), length: len);
      p.left(a, heard: const Duration(seconds: 5), length: len);
      expect(
        p.artistScore('Arijit Singh'),
        closeTo(-0.5, 0.001),
        reason: 'the same skip must not count twice',
      );
      p.left(
        tr('B', 'Karan Aujla', id: 'b'),
        heard: const Duration(seconds: 100),
        length: len,
      );
      expect(p.artistScore('Karan Aujla'), closeTo(1, 0.001));
      p.left(
        tr('C', 'Atif Aslam', id: 'c'),
        heard: const Duration(seconds: 60),
        length: len,
      );
      expect(p.artistScore('Atif Aslam'), 0);
    });

    test('a song kept in Discover is not scored as a skip when playback moves to the next card', () {
      final t = tr('A', 'Arijit Singh');
      p.liked(t);
      p.left(
        t,
        heard: const Duration(seconds: 5),
        length: const Duration(seconds: 200),
      );
      expect(p.wasSkipped(t.key), isFalse);
      expect(p.artistScore('Arijit Singh'), closeTo(2, 0.001));
    });

    test('remembers the last 50 plays', () {
      for (var i = 0; i < 60; i++) {
        p.played(tr('S$i', 'X', id: 's$i'));
      }
      expect(p.recentlyPlayed('youtube:s59'), isTrue);
      expect(p.recentlyPlayed('youtube:s5'), isFalse);
    });

    test('saves and loads; damaged data gives an empty profile', () {
      p.played(tr('A', 'Arijit Singh'));
      p.follow('AP Dhillon', true);
      final q = TasteProfile(saved: p.toJson(), clock: () => now);
      expect(q.topArtists(5), ['AP Dhillon', 'Arijit Singh']);
      expect(TasteProfile(saved: {'artists': 'junk'}).topArtists(5), isEmpty);
    });

    test('every change is handed to the saver', () {
      final saves = <Map<String, Object?>>[];
      final s = TasteProfile(onSave: saves.add);
      s.played(tr('A', 'Arijit Singh'));
      expect(saves, hasLength(1));
    });
  });

  group('rankNext', () {
    final current = tr('Kesariya', 'Arijit Singh', secs: 268, id: 'cur');

    test('drops what is queued, recently played, skipped, compilations and the same song again', () {
      final taste = TasteProfile()..skipped(tr('Skipped', 'Z', id: 'sk'));
      taste.played(tr('Old', 'Y', id: 'old'));
      final out = rankNext(
        current: current,
        candidates: [
          tr('Kesariya (Lyrics)', 'Arijit Singh', secs: 268, id: 'dup'),
          tr('Queued', 'Q', secs: 200, id: 'q'),
          tr('Old', 'Y', secs: 200, id: 'old'),
          tr('Skipped', 'Z', secs: 200, id: 'sk'),
          tr('Jukebox 2026', 'T-Series', secs: 4000, id: 'jb'),
          tr('Fresh', 'W', secs: 200, id: 'ok'),
        ],
        taste: taste,
        queued: [tr('Queued', 'Q', secs: 200, id: 'q')],
      );
      expect(out.map((t) => t.id), ['ok']);
    });

    test('never the same artist twice in a row when there is a choice', () {
      final out = rankNext(
        current: current,
        candidates: [
          tr('A1', 'Arijit Singh', secs: 200, id: 'a1'),
          tr('A2', 'Arijit Singh', secs: 200, id: 'a2'),
          tr('B1', 'Shreya Ghoshal', secs: 200, id: 'b1'),
          tr('C1', 'Atif Aslam', secs: 200, id: 'c1'),
        ],
        taste: TasteProfile(),
        queued: const [],
      );
      final artists = [current.artist, ...out.map((t) => t.artist)];
      for (var i = 1; i < artists.length; i++) {
        expect(artists[i], isNot(artists[i - 1]), reason: 'order: $artists');
      }
      expect(out, hasLength(4));
    });

    test(
      'artists the user loves move up, the same language beats a random one',
      () {
        final taste = TasteProfile();
        for (var i = 0; i < 5; i++) {
          taste.played(tr('x$i', 'Atif Aslam', id: 'x$i'));
        }
        final out = rankNext(
          current: current,
          candidates: [
            tr('Random', 'Some Band', secs: 200, id: 'r'),
            tr('Hindi one', 'Shreya Ghoshal', secs: 200, id: 'h'),
            tr('Loved', 'Atif Aslam', secs: 200, id: 'l'),
          ],
          taste: taste,
          queued: const [],
        );
        expect(out.map((t) => t.id), ['l', 'h', 'r']);
      },
    );
  });

  group('next song: another song, not the same one again', () {
    final current = tr('Kesariya', 'Arijit Singh', secs: 268, id: 'cur');

    test('no other version of a song that is playing or already queued', () {
      final out = rankNext(
        current: current,
        candidates: [
          tr(
            'Tum Hi Ho (Slowed + Reverb)',
            'Lofi Channel',
            secs: 200,
            id: 'v1',
          ),
          tr('Kesariya (Lyrical)', 'Sony Music India', secs: 268, id: 'v2'),
          tr('Raabta', 'Arijit Singh', secs: 200, id: 'r'),
          tr('Raabta (Official Video)', 'T-Series', secs: 200, id: 'r2'),
          tr('Channa Mereya', 'Arijit Singh', secs: 200, id: 'ok'),
          tr(
            'Main Na Raha Mera (Song): Adhyayan Suman | Arijit Singh',
            'T-Series',
            secs: 183,
            id: 'long',
          ),
        ],
        taste: TasteProfile(),
        queued: [
          tr('Raabta', 'Arijit Singh', secs: 200, id: 'q-raabta'),
          tr('Main Na Raha Mera', 'Arijit Singh', secs: 281, id: 'q-m'),
        ],
      );
      expect(out.map((t) => t.id), ['ok']);
    });

    test('at most 2 songs by one artist in the next batch', () {
      final out = rankNext(
        current: current,
        candidates: [
          for (var i = 0; i < 5; i++)
            tr('A$i', 'Arijit Singh', secs: 200, id: 'a$i'),
          for (var i = 0; i < 5; i++)
            tr('B$i', 'Artist $i', secs: 200, id: 'b$i'),
        ],
        taste: TasteProfile(),
        queued: const [],
      );
      expect(
        out.where((t) => t.artist == 'Arijit Singh').length,
        lessThanOrEqualTo(2),
      );
      expect(out, hasLength(7));
    });
  });

  group('originalsBy (artist pages)', () {
    test('only the artist\'s own original songs', () {
      final out = originalsBy('Arijit Singh', [
        tr('Kesariya', 'Arijit Singh', secs: 268, id: 'own'),
        tr(
          'Tum Hi Ho | Aashiqui 2 | Arijit Singh',
          'T-Series',
          secs: 262,
          id: 'label',
        ),
        tr(
          'Kesariya (Slowed + Reverb)',
          'Arijit Singh',
          secs: 300,
          id: 'slowed',
        ),
        tr('Tum Hi Ho cover', 'Some Singer', secs: 200, id: 'cover'),
        tr('Best of Arijit Singh', 'Music Lover', secs: 3600, id: 'mix'),
        tr('Kesariya Remix', 'DJ X', secs: 200, id: 'remix'),
        tr('Channa Mereya lofi', 'Arijit Singh', secs: 200, id: 'lofi'),
        tr(
          'Shayad - Love Aaj Kal | Kartik | Sara | Pritam | Arijit Singh',
          'Sony Music India',
          secs: 190,
          id: 'credited',
        ),
        tr(
          'Heeriye (Official Video) Jasleen Royal ft Arijit Singh',
          'Jasleen Royal',
          secs: 199,
          id: 'duet',
        ),
        tr('Tu Hi Hai Aashiqui', 'Palak Muchhal', secs: 300, id: 'other'),
      ]);
      expect(out.map((t) => t.id), ['own', 'label', 'credited', 'duet']);
    });
    test('the same song uploaded with a long label title counts once', () {
      final out = originalsBy('Arijit Singh', [
        tr('Main Na Raha Mera', 'Arijit Singh', secs: 281, id: 'a'),
        tr(
          'Main Na Raha Mera (Song): Adhyayan Suman | Divita Rai | Arijit Singh | Rahul Nair',
          'T-Series',
          secs: 183,
          id: 'b',
        ),
        tr(
          'Tum Hi Ho | Aashiqui 2 | Arijit Singh',
          'T-Series',
          secs: 262,
          id: 'c',
        ),
        tr(
          'Aashiqui 2: Aasan Nahin Yahan | Arijit Singh | Aditya Roy Kapur',
          'T-Series',
          secs: 250,
          id: 'd',
        ),
      ]);
      expect(out.map((t) => t.id), ['a', 'c', 'd']);
    });
    test('channel spelling does not matter', () {
      expect(
        originalsBy('Taylor Swift', [
          tr('Anti-Hero', 'TaylorSwiftVEVO', secs: 200),
        ]),
        hasLength(1),
      );
    });
  });

  test(
    'artist pages: most popular first (by plays), songs without a count last',
    () {
      final out = originalsBy('Arijit Singh', [
        tr('Raabta', 'Arijit Singh', secs: 200, id: 'r', views: 10),
        tr('Kesariya', 'Arijit Singh', secs: 268, id: 'k', views: 500000000),
        tr('Channa Mereya', 'Arijit Singh', secs: 290, id: 'c'),
        tr('Tum Hi Ho', 'Arijit Singh', secs: 262, id: 't', views: 900000),
      ]);
      expect(out.map((t) => t.id), ['k', 't', 'r', 'c']);
    },
  );

  test('artist pages ask many different searches (enough for 50+ songs)', () {
    final q = artistQueries('Arijit Singh');
    expect(q.toSet(), hasLength(q.length));
    expect(q.length, greaterThanOrEqualTo(8));
    expect(q.every((x) => x.contains('Arijit Singh')), isTrue);
  });

  test('different songs that share words are not merged; artist-first titles are not all one song', () {
    final out = originalsBy('Arijit Singh', [
      tr(
        'Tum Hi Ho | Aashiqui 2 | Arijit Singh',
        'T-Series',
        secs: 262,
        id: 'a',
      ),
      tr(
        'Tum Hi Ho Bandhu | Cocktail | Arijit Singh',
        'T-Series',
        secs: 250,
        id: 'b',
      ),
      tr('Dil Hai', 'Arijit Singh', secs: 200, id: 'c'),
      tr('Dil Hai Deewana', 'Arijit Singh', secs: 210, id: 'd'),
    ]);
    expect(out.map((t) => t.id), ['a', 'b', 'c', 'd']);
    final taylor = originalsBy('Taylor Swift', [
      tr('Taylor Swift - Blank Space', 'TaylorSwiftVEVO', secs: 272, id: 'x'),
      tr('Taylor Swift - Shake It Off', 'TaylorSwiftVEVO', secs: 242, id: 'y'),
    ]);
    expect(taylor, hasLength(2));
  });

  test('songs without a play count keep their search order', () {
    final out = originalsBy('Arijit Singh', [
      for (var i = 0; i < 60; i++)
        tr('Song number $i', 'Arijit Singh', secs: 200, id: 's$i'),
      tr('Kesariya', 'Arijit Singh', secs: 268, id: 'hit', views: 5),
    ]);
    expect(out.map((t) => t.id), ['hit', for (var i = 0; i < 60; i++) 's$i']);
  });
}
