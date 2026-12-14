import 'dart:math' as math;

import '../core/models.dart';
import 'languages.dart';

class _Score {
  _Score(this.name, this.score, this.at, {this.art, this.lang});

  factory _Score.fromJson(Map<String, Object?> j) => _Score(
    j['n']! as String,
    (j['s']! as num).toDouble(),
    j['t']! as int,
    art: j['a'] as String?,
    lang: j['l'] as String?,
  );

  final String name;
  double score;
  int at; // ms since epoch of the last change
  String? art;
  String? lang;

  Map<String, Object?> toJson() => {
    'n': name,
    's': score,
    't': at,
    'a': art,
    'l': lang,
  };
}

/// What the user likes, learned on the phone. Scores fade with a two-week half-life, so taste can change.
class TasteProfile {
  TasteProfile({
    Map<String, Object?>? saved,
    this.onSave,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now {
    if (saved != null) _load(saved);
  }

  static const halfLife = Duration(days: 14);
  static const _recentMax = 50;
  static const _skippedMax = 300;
  static const _artistsMax = 300; // ponytail: evicts the weakest artist; plenty for one person's listening

  final void Function(Map<String, Object?>)? onSave;
  final DateTime Function() _now;

  final _artists = <String, _Score>{}; // key: lower-case name
  final _langs = <String, _Score>{};
  final _recent = <String>[]; // track keys, newest last
  final _skipped = <String>{}; // insertion ordered
  final _follows = <String>[];
  final _kept =
      <String>{}; // songs liked this session: moving on from them is not a skip

  double _decayed(_Score s) =>
      s.score *
      math.pow(
        0.5,
        (_now().millisecondsSinceEpoch - s.at) / halfLife.inMilliseconds,
      );

  void _bump(
    Map<String, _Score> m,
    String name,
    double delta, {
    String? art,
    String? lang,
  }) {
    final key = name.toLowerCase();
    final now = _now().millisecondsSinceEpoch;
    final s = m[key];
    if (s == null) {
      m[key] = _Score(name, delta, now, art: art, lang: lang);
    } else {
      s
        ..score = _decayed(s) + delta
        ..at = now
        ..art = art ?? s.art
        ..lang = lang ?? s.lang;
    }
    if (m.length > _artistsMax) {
      final weakest = m.entries
          .reduce((a, b) => _decayed(a.value) <= _decayed(b.value) ? a : b)
          .key;
      m.remove(weakest);
    }
  }

  void _event(
    Track t,
    double delta, {
    required bool heard,
    double? languageDelta,
  }) {
    final lang = languageOf(t);
    final artist = artistOf(t);
    if (artist != null)
      _bump(_artists, artist, delta, art: t.artworkUrl, lang: lang);
    final ld = languageDelta ?? delta;
    if (lang != null && ld != 0) _bump(_langs, lang, ld);
    if (heard) {
      _recent
        ..remove(t.key)
        ..add(t.key);
      if (_recent.length > _recentMax) _recent.removeAt(0);
    }
    _changed();
  }

  /// Listened to the end (or most of it).
  void played(Track t) => _event(t, 1, heard: true);

  void liked(Track t) {
    if (_kept.length > 100) _kept.clear();
    _kept.add(t.key);
    _event(t, 2, heard: false);
  }

  /// Skipped in the first seconds: that song is remembered, the artist loses a little. The language does not.
  void skipped(Track t) {
    if (_skipped.contains(t.key))
      return; // one song is one skip, however many screens noticed it
    _skipped
      ..remove(t.key)
      ..add(t.key);
    if (_skipped.length > _skippedMax) _skipped.remove(_skipped.first);
    _event(t, -0.5, heard: true, languageDelta: 0);
  }

  /// Playback moved on from [t] after [heard]: under 30 s is a skip, past the middle is a listen, in between says nothing.
  void left(Track t, {required Duration heard, Duration? length}) {
    if (_kept.contains(t.key)) return;
    if (heard < const Duration(seconds: 30)) {
      skipped(t);
    } else if (length != null && heard * 2 >= length) {
      played(t);
    }
  }

  void follow(String artist, bool on) {
    _follows.removeWhere((a) => a.toLowerCase() == artist.toLowerCase());
    if (on) _follows.insert(0, artist);
    _changed();
  }

  bool follows(String artist) =>
      _follows.any((a) => a.toLowerCase() == artist.toLowerCase());

  double artistScore(String artist) {
    final s = _artists[artist.toLowerCase()];
    return s == null ? 0 : _decayed(s);
  }

  String? artworkFor(String artist) => _artists[artist.toLowerCase()]?.art;
  String? languageOfArtist(String artist) =>
      _artists[artist.toLowerCase()]?.lang;

  /// Followed artists first, then the ones played most lately.
  List<String> topArtists(int n) {
    final ranked =
        _artists.values
            .where((s) => _decayed(s) > 0.05 && !follows(s.name))
            .toList()
          ..sort((a, b) => _decayed(b).compareTo(_decayed(a)));
    return [..._follows, ...ranked.map((s) => s.name)].take(n).toList();
  }

  List<String> topLanguages() {
    final ranked = _langs.values.where((s) => _decayed(s) > 0.05).toList()
      ..sort((a, b) => _decayed(b).compareTo(_decayed(a)));
    return [for (final s in ranked) s.name];
  }

  bool wasSkipped(String key) => _skipped.contains(key);
  bool recentlyPlayed(String key) => _recent.contains(key);

  Map<String, Object?> toJson() => {
    'artists': [for (final s in _artists.values) s.toJson()],
    'langs': [for (final s in _langs.values) s.toJson()],
    'recent': _recent,
    'skipped': [..._skipped],
    'follows': _follows,
  };

  void _load(Map<String, Object?> j) {
    try {
      for (final m in j['artists'] as List? ?? const []) {
        final s = _Score.fromJson((m as Map).cast<String, Object?>());
        _artists[s.name.toLowerCase()] = s;
      }
      for (final m in j['langs'] as List? ?? const []) {
        final s = _Score.fromJson((m as Map).cast<String, Object?>());
        _langs[s.name] = s;
      }
      _recent.addAll((j['recent'] as List? ?? const []).cast<String>());
      _skipped.addAll((j['skipped'] as List? ?? const []).cast<String>());
      _follows.addAll((j['follows'] as List? ?? const []).cast<String>());
    } catch (_) {
      // damaged or from an older version: start fresh rather than fail
      _artists.clear();
      _langs.clear();
      _recent.clear();
      _skipped.clear();
      _follows.clear();
    }
  }

  void _changed() => onSave?.call(toJson());
}
