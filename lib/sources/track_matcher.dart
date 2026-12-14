import 'dart:math' as math;

import '../core/models.dart';

class NormalizedTrack {
  const NormalizedTrack({
    required this.title,
    required this.artist,
    required this.versionTags,
    required this.titleTokens,
    required this.artistTokens,
  });

  final String title;
  final String artist;
  final Set<String> versionTags;
  final Set<String> titleTokens;
  final Set<String> artistTokens;
}

class MatchResult {
  const MatchResult(this.track, this.score);
  final Track track;
  final double score;
}

class TrackGroup {
  TrackGroup(this.primary, this.alternates);
  Track primary;
  final List<MatchResult> alternates;
}

/// Spec section 5.1 and 5.5.
abstract final class TrackMatcher {
  static const acceptThreshold = 0.75;
  static const unknownDurationThreshold = 0.9;
  static const maxDurationDelta = Duration(seconds: 5);

  static const _versionWords = [
    'remix',
    'cover',
    'live',
    'slowed',
    'sped up',
    'nightcore',
    'reverb',
    '8d',
    'karaoke',
    'instrumental',
    'acoustic',
    'ringtone',
    'tribute',
    'lullaby',
    'mashup',
    'bass boosted',
    'type beat',
    'demo',
    'chopped',
    'screwed',
    'bootleg',
    'lofi',
    'lo-fi',
  ];

  /// SoundCloud serves exactly 30 s for Go+ songs it only previews, so 30 s says nothing about the real length.
  static const _snippet = Duration(seconds: 30);
  static bool _knownLength(Duration? d) => d != null && d != _snippet;
  static const _noisePhrases = [
    'official music video',
    'official lyric video',
    'official video',
    'official audio',
    'lyric video',
    'lyrics video',
    'music video',
    'visualizer',
    'visualiser',
    'full video',
    'full song',
    'video oficial',
    'clip officiel',
    'lyrics',
    'lyric',
    'audio',
    'hd',
    'hq',
    '4k',
    'mv',
    'm/v',
    'radio edit',
  ];
  static const _accents = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ø': 'o',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'ß': 'ss',
  };

  static final _brackets = RegExp(r'\([^)]*\)|\[[^\]]*\]|\{[^}]*\}');
  static final _feat = RegExp(r'\b(?:feat\.?|ft\.?|featuring)\s+(.+)$');
  static final _dash = RegExp(r'\s+[-–—|]\s+');
  static final _nonWord = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);
  static final _spaces = RegExp(r'\s+');

  static String _base(String s) {
    final lower = s.toLowerCase();
    final b = StringBuffer();
    for (final ch in lower.split('')) {
      b.write(_accents[ch] ?? ch);
    }
    return b.toString();
  }

  static String _clean(String s) =>
      s.replaceAll(_nonWord, ' ').replaceAll(_spaces, ' ').trim();

  static Set<String> _tokens(String s) =>
      s.isEmpty ? <String>{} : s.split(' ').toSet();

  static bool _overlaps(String a, String b) {
    final ca = a.replaceAll(' ', ''), cb = b.replaceAll(' ', '');
    if (ca.length < 3 || cb.length < 3) return false;
    return ca.contains(cb) ||
        cb.contains(ca) ||
        _tokens(a).intersection(_tokens(b)).isNotEmpty;
  }

  static NormalizedTrack normalize(String rawTitle, String rawArtist) {
    var title = _base(rawTitle);
    var artist = _base(rawArtist)
        .replaceAll(RegExp(r'\s*-\s*topic\s*$'), '')
        .replaceAll(RegExp(r'\s*vevo\s*$'), '')
        .replaceAll(RegExp(r'\s*official\s*$'), '');

    final versionTags = {
      for (final w in _versionWords)
        if (RegExp('(?:^|[^a-z0-9])${RegExp.escape(w)}(?:\$|[^a-z0-9])')
            .hasMatch(title))
          w,
    };

    // "feat." inside brackets or at the end → extra artist tokens
    final extraArtists = <String>[];
    for (final m in _brackets.allMatches(title)) {
      final inner = m.group(0)!;
      final f = _feat.firstMatch(inner.substring(1, inner.length - 1));
      if (f != null) extraArtists.add(f.group(1)!);
    }
    title = title.replaceAll(_brackets, ' ');
    final tailFeat = _feat.firstMatch(title);
    if (tailFeat != null) {
      extraArtists.add(tailFeat.group(1)!);
      title = title.substring(0, tailFeat.start);
    }
    for (final p in _noisePhrases) {
      title = title.replaceAll(
        RegExp('(?:^|(?<=[^a-z0-9]))${RegExp.escape(p)}(?=\$|[^a-z0-9])'),
        ' ',
      );
    }

    // "Artist - Title" split
    final parts = title
        .split(_dash)
        .map((p) => _clean(p))
        .where((p) => p.isNotEmpty)
        .toList();
    final cleanArtist = _clean(artist);
    if (parts.length >= 2) {
      final left = parts.first, right = parts.sublist(1).join(' ');
      if (_overlaps(left, cleanArtist)) {
        title = right;
      } else if (_overlaps(right, cleanArtist)) {
        title = left;
      } else {
        artist =
            left; // uploader is a label/channel; the real artist is on the left
        title = right;
      }
    }
    title = _clean(title);
    artist = _clean(artist);

    // Version words live in versionTags, not in the comparable title
    // (only the ones actually found, so "Never Gonna Give You Up" keeps "up").
    var titleTokens = _tokens(title);
    final versionTokens = {for (final v in versionTags) ...v.split(' ')};
    final withoutVersions = titleTokens.difference(versionTokens);
    if (withoutVersions.isNotEmpty) titleTokens = withoutVersions;

    return NormalizedTrack(
      title: title,
      artist: artist,
      versionTags: versionTags,
      titleTokens: titleTokens,
      artistTokens: {
        ..._tokens(artist),
        for (final e in extraArtists) ..._tokens(_clean(e)),
      },
    );
  }

  static double _jaccard(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    return a.intersection(b).length / a.union(b).length;
  }

  static double _artistSimilarity(NormalizedTrack a, NormalizedTrack b) {
    final ca = a.artist.replaceAll(' ', ''), cb = b.artist.replaceAll(' ', '');
    final cbAll = b.artistTokens.join(), caAll = a.artistTokens.join();
    final cbTitle = b.title.replaceAll(' ', ''),
        caTitle = a.title.replaceAll(' ', '');
    if (ca.length >= 3 && (cbAll.contains(ca) || cbTitle.contains(ca)))
      return 1;
    if (cb.length >= 3 && (caAll.contains(cb) || caTitle.contains(cb)))
      return 1;
    return _jaccard(a.artistTokens, b.artistTokens);
  }

  static double? matchScore(Track a, Track b) {
    final na = normalize(a.title, a.artist);
    final nb = normalize(b.title, b.artist);
    if (na.versionTags.length != nb.versionTags.length ||
        !na.versionTags.containsAll(nb.versionTags))
      return null;

    final bothKnown = _knownLength(a.duration) && _knownLength(b.duration);
    if (bothKnown && (a.duration! - b.duration!).abs() > maxDurationDelta)
      return null;

    final score =
        0.6 * _jaccard(na.titleTokens, nb.titleTokens) +
        0.4 * _artistSimilarity(na, nb);
    final needed = bothKnown ? acceptThreshold : unknownDurationThreshold;
    return score >= needed ? score : null;
  }

  static MatchResult? bestMatch(Track original, Iterable<Track> candidates) {
    MatchResult? best;
    for (final c in candidates) {
      if (c.key == original.key) continue;
      final s = matchScore(original, c);
      if (s != null && (best == null || s > best.score))
        best = MatchResult(c, s);
    }
    return best;
  }

  static List<TrackGroup> group(Map<SourceId, List<Track>> resultsBySource) {
    // Interleave by rank: rank 0 of each source (in SourceId order), then rank 1, ...
    final lists = [
      for (final s in SourceId.values) resultsBySource[s] ?? const <Track>[],
    ];
    final interleaved = <Track>[];
    for (
      var i = 0;
      i < lists.fold<int>(0, (m, l) => math.max(m, l.length));
      i++
    ) {
      for (final l in lists) {
        if (i < l.length) interleaved.add(l[i]);
      }
    }

    // ponytail: O(n²) pairwise match; n ≤ ~60 search results. Index by normalized title if results grow.
    final groups = <TrackGroup>[];
    for (final t in interleaved) {
      TrackGroup? home;
      double? homeScore;
      for (final g in groups) {
        if (g.primary.source == t.source ||
            g.alternates.any((m) => m.track.source == t.source))
          continue;
        final s = matchScore(g.primary, t);
        if (s != null && (homeScore == null || s > homeScore)) {
          home = g;
          homeScore = s;
        }
      }
      if (home == null) {
        groups.add(TrackGroup(t, []));
      } else if (t.source.index < home.primary.source.index) {
        home.alternates.add(MatchResult(home.primary, homeScore!));
        home.primary = t;
      } else {
        home.alternates.add(MatchResult(t, homeScore!));
      }
    }

    for (final g in groups) {
      if (g.primary.genre == null && g.primary.tags.isEmpty) {
        for (final m in g.alternates) {
          if (m.track.genre != null || m.track.tags.isNotEmpty) {
            g.primary = g.primary.copyWith(
              genre: m.track.genre,
              tags: m.track.tags,
            );
            break;
          }
        }
      }
    }
    return groups;
  }
}
