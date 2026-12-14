import 'dart:math';

import '../core/models.dart';
import '../sources/track_matcher.dart';
import 'languages.dart';
import 'taste_profile.dart';

// A full movie, or one cut into parts: never a song, whatever length the upload claims.
final _movie = RegExp(
  r'full[\s_]*(?:hd[\s_]*)?movie|movie[\s_]*full|\bparte?\s*\d+\s*(?:de|of|/)\s*\d+',
  caseSensitive: false,
);

// Only for songs whose length is unknown; a known length (1-10 min) is already proof of a single song.
final _compilation = RegExp(
  r'jukebox|non[\s-]?stop (?:songs|hits|mix)|full album|all songs|best of .*(?:songs|hits|jukebox)|top \d+ songs|\b\d+\s*(?:hours?|hrs?)\b|playlist',
  caseSensitive: false,
);

/// A single song: not an hour-long compilation, not a 30 s preview, not a short clip.
bool isSong(Track t) {
  if (_movie.hasMatch(t.title)) return false;
  final d = t.duration;
  if (d != null)
    return d >= const Duration(seconds: 60) && d <= const Duration(minutes: 10);
  return !_compilation.hasMatch(t.title);
}

String _titleKey(Track t) => TrackMatcher.normalize(t.title, t.artist).title;
// Unknown artists are never "the same artist" as each other.
String _artistKey(Track t) => (artistOf(t) ?? '?${t.key}').toLowerCase();

/// What Discover searches for today: the same kinds of songs, a different angle each day.
List<String> discoverQueries(List<String> languageIds, List<String> artists, DateTime now) {
  const angles = ['latest', 'trending', 'viral', 'hit', 'fresh', 'top'];
  final angle = angles[_day(now) % angles.length];
  return [
    for (final id in languageIds.take(2)) ...[
      'new ${languageById(id)?.q ?? id} songs',
      '$angle ${languageById(id)?.q ?? id} songs ${now.year}',
    ],
    for (final a in artists.take(2)) 'new $a songs',
  ];
}

int _day(DateTime d) => d.year * 372 + d.month * 31 + d.day;

/// Today's ten: single songs that were not skipped, not played lately and not shown before ([seen]),
/// in an order that changes every day. Once everything has been shown, the cycle starts again.
List<Track> discoverDeck(
  Iterable<Track> pool, {
  required Set<String> seen,
  required bool Function(Track) blocked,
  required DateTime now,
  int size = 10,
}) {
  final songs = cleanShelf(pool).where((t) => !blocked(t)).toList();
  List<Track> pick(Set<String> skip) =>
      (songs.where((t) => !skip.contains(t.key)).toList()..shuffle(Random(_day(now)))).take(size).toList();
  final deck = pick(seen);
  return deck.length == size || seen.isEmpty ? deck : pick(const {});
}

/// Songs only, each title once (the same song is often uploaded several times).
List<Track> cleanShelf(Iterable<Track> tracks) {
  final seen = <String>{};
  return [
    for (final t in tracks)
      if (isSong(t) && seen.add(_titleKey(t))) t,
  ];
}

const _filler = {
  'full',
  'video',
  'song',
  'songs',
  'official',
  'lyrical',
  'lyrics',
  'lyric',
  'audio',
  'hd',
  '4k',
  '8k',
  'new',
  'latest',
  'feat',
  'ft',
};
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

final _part = RegExp(r'\s[-–—]\s|[|:()\[\]]');

/// The song's name: the first part of the title that is not filler ("Full Song") or the artist ("Taylor Swift - …").
/// "Main Na Raha Mera (Song): … | Arijit Singh" -> {main, na, raha, mera}.
Set<String> _words(Track t) {
  final artist = _plain(artistOf(t) ?? '');
  for (final part in t.title.split(_part)) {
    final w = part
        .toLowerCase()
        .split(_nonWord)
        .where((w) => w.isNotEmpty && !_filler.contains(w))
        .toSet();
    if (w.isNotEmpty && _plain(part) != artist) return w;
  }
  return const {};
}

/// Same song under another upload title. Exact name match, so "Tum Hi Ho" and "Tum Hi Ho Bandhu" stay apart.
bool _sameSong(Set<String> a, Set<String> b) =>
    a.isNotEmpty && a.length == b.length && a.containsAll(b);

String _plain(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Only [artist]'s own songs: credited to them (not an upload that merely mentions them), and no cover, remix,
/// slowed, lofi or other version.
List<Track> originalsBy(String artist, Iterable<Track> tracks) {
  final want = _plain(artist);
  final kept = <Track>[];
  final seen = <Set<String>>[];
  for (final t in cleanShelf(tracks)) {
    if (!creditsOf(t).any((c) => _plain(c) == want) ||
        TrackMatcher.normalize(t.title, t.artist).versionTags.isNotEmpty)
      continue;
    final w = _words(t);
    if (seen.any((s) => _sameSong(s, w))) continue;
    seen.add(w);
    kept.add(t);
  }
  // Most played first; songs without a count keep their search order, after the rest (List.sort is not stable).
  final order = {for (var i = 0; i < kept.length; i++) kept[i].key: i};
  return kept..sort((a, b) {
    final c = (b.views ?? -1).compareTo(a.views ?? -1);
    return c != 0 ? c : order[a.key]!.compareTo(order[b.key]!);
  });
}

/// The searches behind an artist page: different angles on the same artist so the page reaches 50+ songs.
List<String> artistQueries(String a) => [
  for (final q in [
    'songs',
    'hit songs',
    'new songs',
    'official audio',
    'best songs',
    'romantic songs',
    'sad songs',
    'top songs',
    'latest songs',
    'all time hits',
    'full songs',
    'duet songs',
  ])
    '$a $q',
];

/// Picks what plays after [current] from [candidates] (in the order the sources recommend them).
List<Track> rankNext({
  required Track current,
  required List<Track> candidates,
  required TasteProfile taste,
  required Iterable<Track> queued,
  int take = 10,
}) {
  final lang = languageOf(current);
  final keys = {for (final q in queued) q.key};
  final titles = {_titleKey(current), for (final q in queued) _titleKey(q)};
  final heard = [_words(current), for (final q in queued) _words(q)];
  final versions = TrackMatcher.normalize(
    current.title,
    current.artist,
  ).versionTags;
  final scored = <(Track, double)>[];
  for (var i = 0; i < candidates.length; i++) {
    final t = candidates[i];
    if (t.key == current.key ||
        keys.contains(t.key) ||
        taste.recentlyPlayed(t.key) ||
        taste.wasSkipped(t.key))
      continue;
    if (!isSong(t) || !titles.add(_titleKey(t))) continue;
    final w = _words(t);
    if (heard.any((h) => _sameSong(h, w))) continue;
    heard.add(w);
    // Another song, not a slowed / remix / cover version (unless that is what is playing).
    if (TrackMatcher.normalize(
      t.title,
      t.artist,
    ).versionTags.difference(versions).isNotEmpty)
      continue;
    final artist = artistOf(t);
    final love = artist == null ? 0.0 : taste.artistScore(artist);
    final sameLanguage = lang != null && languageOf(t) == lang;
    scored.add((
      t,
      1 -
          0.5 * i / candidates.length +
          0.6 * love / (1 + love.abs()) +
          (sameLanguage ? 0.4 : 0),
    ));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));

  // Never the same artist twice in a row while there is anyone else left, and at most 2 songs per artist.
  final pool = [for (final s in scored) s.$1];
  final out = <Track>[];
  final per = <String, int>{};
  var last = _artistKey(current);
  while (out.length < take) {
    pool.removeWhere((t) => (per[_artistKey(t)] ?? 0) >= 2);
    if (pool.isEmpty) break;
    final i = pool.indexWhere((t) => _artistKey(t) != last);
    final pick = pool.removeAt(i < 0 ? 0 : i);
    out.add(pick);
    last = _artistKey(pick);
    per[last] = (per[last] ?? 0) + 1;
  }
  return out;
}
