import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/models.dart';
import '../taste/languages.dart';
import '../taste/recommender.dart';
import 'widgets/artwork.dart';

/// Ten new songs, one card at a time: swipe right (or tap the heart) to keep, left (or the cross) to skip.
/// Every choice teaches the taste profile. The top card plays.
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const DiscoverScreen());

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  List<Track>? _deck;
  var _i = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final taste = ref.read(tasteProvider);
    final repo = ref.read(repositoryProvider);
    final prefs = ref.read(sharedPrefsProvider);
    final langs = ref.read(settingsProvider).languages;
    final now = DateTime.now();
    // Today's searches plus the weekly charts of the languages: what is popular now, not the same old list.
    final found = <Track>[];
    for (final r in await Future.wait([
      for (final q in discoverQueries(langs, taste.topArtists(2), now))
        repo.searchPreferring(q).catchError((_) => <Track>[]),
      for (final id in langs.take(2))
        ref
            .read(shelfProvider((topQuery(languageById(id) ?? languages.first), id)).future)
            .catchError((_) => <Track>[]),
    ])) {
      found.addAll(r);
    }
    // Songs shown on earlier days are not shown again (the last 500 are remembered).
    final seen = prefs.getStringList('discoverSeen') ?? const <String>[];
    final deck = discoverDeck(
      found,
      seen: seen.toSet(),
      blocked: (t) => taste.wasSkipped(t.key) || taste.recentlyPlayed(t.key),
      now: now,
    );
    unawaited(
      prefs.setStringList('discoverSeen', [
        ...seen,
        for (final t in deck) t.key,
      ].reversed.take(500).toList().reversed.toList()),
    );
    if (!mounted) return;
    setState(() => _deck = deck);
    _playCurrent();
  }

  void _playCurrent() {
    final d = _deck;
    if (d != null && _i < d.length) {
      ref.read(playerProvider).playTracks([d[_i]]);
    }
  }

  void _decide({required bool keep}) {
    final t = _deck![_i];
    final taste = ref.read(tasteProvider);
    if (keep) {
      ref.read(libraryProvider).setFavorite(t, true);
      taste.liked(t);
    } else {
      taste.skipped(t);
    }
    setState(() => _i++);
    if (_i < _deck!.length) {
      _playCurrent();
    } else {
      final p = ref.read(playerProvider);
      if (p.value.playing) p.togglePlay(); // the last card is done: do not leave a song the user just judged playing
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = _deck;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover'),
        actions: [
          if (deck != null && _i < deck.length)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${_i + 1} / ${deck.length}'),
              ),
            ),
        ],
      ),
      body: deck == null
          ? const Center(child: CircularProgressIndicator())
          : _i >= deck.length
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    deck.isEmpty
                        ? 'No new songs right now.'
                        : "That's all for now.",
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            )
          : SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Dismissible(
                        key: ValueKey(deck[_i].key),
                        onDismissed: (d) =>
                            _decide(keep: d == DismissDirection.startToEnd),
                        child: Card(
                          color: cs.surfaceContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (_, c) => Center(
                                      child: Artwork(
                                        deck[_i],
                                        size: c.biggest.shortestSide,
                                        radius: 16,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  deck[_i].title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  deck[_i].artist,
                                  style: TextStyle(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton.outlined(
                          tooltip: 'Skip',
                          iconSize: 30,
                          onPressed: () => _decide(keep: false),
                          icon: const Icon(Icons.close_rounded),
                        ),
                        IconButton.outlined(
                          tooltip: 'Play or pause',
                          iconSize: 30,
                          onPressed: ref.read(playerProvider).togglePlay,
                          icon: const Icon(Icons.play_arrow_rounded),
                        ),
                        IconButton.filled(
                          tooltip: 'Keep',
                          iconSize: 30,
                          onPressed: () => _decide(keep: true),
                          icon: const Icon(Icons.favorite_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Right to keep, left to skip',
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
