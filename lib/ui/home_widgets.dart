import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/models.dart';
import 'artist_screen.dart';
import 'widgets/artwork.dart';
import 'widgets/motion.dart';
import 'widgets/track_tile.dart';

typedef ShelfKey = (String query, String? lang);

/// Plays a shelf from its first song. A failed or empty shelf simply does nothing.
Future<void> playShelf(
  WidgetRef ref,
  ShelfKey key, {
  int startIndex = 0,
  bool shuffle = false,
}) async {
  final player = ref.read(
    playerProvider,
  ); // before the await: the tab may be gone by the time the songs arrive
  final shelf = ref.read(shelfProvider(key).future);
  try {
    final songs = await shelf;
    final tracks = shuffle ? ([...songs]..shuffle()) : songs;
    if (tracks.isNotEmpty)
      await player.playTracks(
        tracks,
        startIndex: startIndex.clamp(0, tracks.length - 1),
      );
  } catch (_) {}
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 8, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Height of a row of [SongCard]s: the artwork plus two title lines and an artist line at the user's text size.
double shelfRowHeight(BuildContext context) =>
    126 + MediaQuery.textScalerOf(context).scale(52) + 4;

/// Height of an [ArtistsRow]: the avatar plus one name line at the user's text size.
double artistsRowHeight(BuildContext context) =>
    60 + MediaQuery.textScalerOf(context).scale(16) + 8;

/// A horizontal row of songs. While loading, on failure and when empty it takes no space,
/// so one failing source hides one shelf and never blanks Home.
class ShelfRow extends ConsumerWidget {
  const ShelfRow({
    super.key,
    required this.title,
    required this.query,
    this.lang,
  });
  final String title;
  final String query;
  final String? lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfProvider((query, lang)));
    final tracks = shelf.value ?? const <Track>[];
    if (tracks.isEmpty && shelf.isLoading) return const _ShelfSkeleton();
    if (tracks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        SizedBox(
          height: shelfRowHeight(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: tracks.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => FadeSlideIn(
              index: i,
              child: SongCard(
                tracks[i],
                onTap: () =>
                    ref.read(playerProvider).playTracks(tracks, startIndex: i),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A shelf still loading: a shimmering title and three cards where the songs will be.
class _ShelfSkeleton extends StatelessWidget {
  const _ShelfSkeleton();

  @override
  Widget build(BuildContext context) => const Shimmer(
    child: Padding(
      padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 160, height: 18, radius: 6),
          SizedBox(height: 12),
          Row(
            children: [
              SkeletonBox(width: 120, height: 120, radius: 12),
              SizedBox(width: 12),
              SkeletonBox(width: 120, height: 120, radius: 12),
              SizedBox(width: 12),
              SkeletonBox(width: 120, height: 120, radius: 12),
            ],
          ),
          SizedBox(height: 40),
        ],
      ),
    ),
  );
}

class SongCard extends StatelessWidget {
  const SongCard(this.track, {super.key, required this.onTap});
  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: SizedBox(
      width: 120,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Artwork(track, size: 120, radius: 12),
          const SizedBox(height: 6),
          Text(
            track.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          Text(
            track.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

class ArtistAvatar extends StatelessWidget {
  const ArtistAvatar(this.name, {super.key, this.size = 52});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final hue =
        (name.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) % 100003) % 360)
            .toDouble();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: HSLColor.fromAHSL(1, hue, 0.45, 0.32).toColor(),
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}

class ArtistsRow extends StatelessWidget {
  const ArtistsRow(this.names, {super.key});
  final List<String> names;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: artistsRowHeight(context),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemCount: names.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (context, i) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(ArtistScreen.route(names[i])),
        child: SizedBox(
          width: 70,
          child: Column(
            children: [
              const SizedBox(height: 4),
              ArtistAvatar(names[i]),
              const SizedBox(height: 4),
              Text(
                names[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "See all" and the mood pages: a whole shelf as a list.
class ShelfScreen extends ConsumerWidget {
  const ShelfScreen({
    super.key,
    required this.title,
    required this.query,
    this.lang,
  });
  final String title;
  final String query;
  final String? lang;

  static Route<void> route(String title, String query, String? lang) =>
      MaterialPageRoute(
        builder: (_) => ShelfScreen(title: title, query: query, lang: lang),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelf = ref.watch(shelfProvider((query, lang)));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: switch (shelf) {
        AsyncData(:final value) when value.isNotEmpty => ListView.builder(
          itemCount: value.length,
          itemBuilder: (_, i) => TrackTile(
            index: i,
            track: value[i],
            onTap: () =>
                ref.read(playerProvider).playTracks(value, startIndex: i),
          ),
        ),
        AsyncData() || AsyncError() => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Nothing to show right now.'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => ref.invalidate(shelfProvider((query, lang))),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
        _ => const SingleChildScrollView(child: SkeletonRows(count: 8)),
      },
    );
  }
}
