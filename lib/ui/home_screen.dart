import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/models.dart';
import '../taste/languages.dart';
import 'discover_screen.dart';
import 'home_widgets.dart';
import 'language_picker.dart';
import 'settings_screen.dart';
import 'widgets/artwork.dart';
import 'widgets/track_tile.dart';

const moods = [
  ('Chill', 'chill'),
  ('Workout', 'workout gym'),
  ('Party', 'party dance'),
  ('Romance', 'romantic'),
  ('Sad', 'sad'),
  ('Devotional', 'devotional bhakti'),
];

/// The mix for the time of day: (name, what to search for next to the language).
({String name, String query}) momentOf(DateTime now) => switch (now.hour) {
  >= 5 && < 11 => (name: 'Morning boost', query: 'morning fresh'),
  >= 11 && < 16 => (name: 'Afternoon groove', query: 'feel good'),
  >= 16 && < 21 => (name: 'Evening chill', query: 'chill'),
  _ => (name: 'Late night', query: 'slow night'),
};

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenSearch});
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(settingsProvider.select((s) => s.languages));
    if (chosen.isEmpty) return const LanguagePicker();

    final taste = ref.watch(homeTasteProvider);
    final fromListening = taste.artists.isNotEmpty;
    final artists = fromListening
        ? taste.artists
        : (languageById(chosen.first)?.artists.take(8).toList() ??
              const <String>[]);
    return DefaultTabController(
      key: ValueKey(chosen.join(',')),
      length: 1 + chosen.length,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'MisMatch Wave',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.search_rounded),
                    onPressed: onOpenSearch,
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () =>
                        Navigator.of(context).push(SettingsScreen.route()),
                  ),
                ],
              ),
            ),
            if (artists.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Text(
                    fromListening ? 'Your artists' : 'Popular artists',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              ),
              ArtistsRow(artists),
            ],
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                const Tab(text: 'For you'),
                for (final id in chosen)
                  Tab(text: languageById(id)?.label ?? id),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _ForYouTab(chosen),
                  for (final id in chosen)
                    _LanguageTab(languageById(id) ?? languages.first),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _refresh(WidgetRef ref) async {
  ref.invalidate(shelfProvider);
  ref.invalidate(homeTasteProvider);
  await Future<void>.delayed(
    const Duration(milliseconds: 800),
  ); // long enough to see that something reloaded
}

class _ForYouTab extends ConsumerWidget {
  const _ForYouTab(this.chosen);
  final List<String> chosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taste = ref.watch(homeTasteProvider);
    final cs = Theme.of(context).colorScheme;
    final langId =
        taste.languages.where(chosen.contains).firstOrNull ?? chosen.first;
    final lang = languageById(langId) ?? languages.first;
    final moment = momentOf(DateTime.now());
    final mixKey = ('${lang.q} ${moment.query} songs', langId);
    final recent = ref.watch(recentProvider).value ?? const <Track>[];
    return RefreshIndicator(
      onRefresh: () => _refresh(ref),
      child: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Material(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => playShelf(ref, mixKey),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              moment.name,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              taste.artists.isEmpty
                                  ? '${lang.label} songs for right now'
                                  : 'Made from what you play',
                              style: TextStyle(color: cs.onPrimaryContainer),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filled(
                        tooltip: 'Play mix',
                        onPressed: () => playShelf(ref, mixKey),
                        icon: const Icon(Icons.play_arrow_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final (name, q) in moods)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: ActionChip(
                      label: Text(name),
                      onPressed: () => Navigator.of(context).push(
                        ShelfScreen.route(name, '${lang.q} $q songs', langId),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Icon(
                  Icons.style_rounded,
                  color: cs.onSecondaryContainer,
                ),
                title: Text(
                  'Discover 10 new songs',
                  style: TextStyle(
                    color: cs.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Swipe to keep or skip',
                  style: TextStyle(color: cs.onSecondaryContainer),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: cs.onSecondaryContainer,
                ),
                onTap: () => Navigator.of(context).push(DiscoverScreen.route()),
              ),
            ),
          ),
          if (recent.isNotEmpty) ...[
            const SectionTitle('Jump back in'),
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => ref
                      .read(playerProvider)
                      .playTracks(recent, startIndex: i),
                  child: SizedBox(
                    width: 104,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Artwork(recent[i], size: 104, radius: 12),
                        const SizedBox(height: 6),
                        Text(
                          recent[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          for (final a in taste.artists.take(2))
            ShelfRow(title: 'Because you played $a', query: '$a songs'),
          for (final id in chosen.take(2))
            ShelfRow(
              title: 'Popular in ${languageById(id)?.label ?? id}',
              query: topQuery(languageById(id) ?? languages.first),
              lang: id,
            ),
        ],
      ),
    );
  }
}

class _LanguageTab extends ConsumerWidget {
  const _LanguageTab(this.lang);
  final Language lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taste = ref.watch(tasteProvider);
    final cs = Theme.of(context).colorScheme;
    final l = lang;
    final stations = stationsOf(l);
    final top =
        ref.watch(shelfProvider((topQuery(l, tab: true), l.id))).value ??
        const <Track>[];
    final own = taste
        .topArtists(40)
        .where((a) => taste.languageOfArtist(a) == l.id);
    final artists = {...own, ...l.artists}.take(10).toList();
    return RefreshIndicator(
      onRefresh: () => _refresh(ref),
      child: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3.2,
              children: [
                for (final (name, queries) in stations)
                  Material(
                    color: cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => playShelf(
                        ref,
                        (queries[Random().nextInt(queries.length)], l.id),
                        shuffle: true,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(
                              Icons.radio_rounded,
                              size: 18,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (top.isNotEmpty) ...[
            SectionTitle(
              'Top ${l.label}',
              trailing: TextButton(
                onPressed: () => Navigator.of(context).push(
                  ShelfScreen.route('Top ${l.label}', topQuery(l, tab: true), l.id),
                ),
                child: const Text('See all'),
              ),
            ),
            for (var i = 0; i < top.length && i < 5; i++)
              TrackTile(
                track: top[i],
                onTap: () =>
                    ref.read(playerProvider).playTracks(top, startIndex: i),
              ),
          ],
          SectionTitle('${l.label} artists'),
          ArtistsRow(artists),
          ShelfRow(
            title: 'New in ${l.label}',
            query: 'new ${l.q} songs ${DateTime.now().year}',
            lang: l.id,
          ),
        ],
      ),
    );
  }
}
