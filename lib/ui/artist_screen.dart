import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/models.dart';
import 'home_widgets.dart';
import 'widgets/motion.dart';
import 'widgets/track_tile.dart';

class ArtistScreen extends ConsumerStatefulWidget {
  const ArtistScreen(this.name, {super.key});
  final String name;

  static Route<void> route(String name) =>
      MaterialPageRoute(builder: (_) => ArtistScreen(name));

  @override
  ConsumerState<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends ConsumerState<ArtistScreen> {
  @override
  Widget build(BuildContext context) {
    final taste = ref.watch(tasteProvider);
    final follows = taste.follows(widget.name);
    final shelf = ref.watch(artistSongsProvider(widget.name));
    final tracks = shelf.value ?? const <Track>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [
          IconButton(
            tooltip: follows ? 'Unfollow' : 'Follow',
            icon: Icon(
              follows
                  ? Icons.check_circle_rounded
                  : Icons.add_circle_outline_rounded,
            ),
            onPressed: () {
              taste.follow(widget.name, !follows);
              ref.invalidate(homeTasteProvider);
              setState(() {});
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ArtistAvatar(widget.name, size: 72),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    widget.name,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Shuffle',
                  onPressed: tracks.isEmpty
                      ? null
                      : () => ref
                            .read(playerProvider)
                            .playTracks([...tracks]..shuffle()),
                  icon: const Icon(Icons.shuffle_rounded),
                ),
                FilledButton.icon(
                  onPressed: tracks.isEmpty
                      ? null
                      : () => ref.read(playerProvider).playTracks(tracks),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Play all'),
                ),
              ],
            ),
          ),
          if (shelf.isLoading && tracks.isEmpty) const SkeletonRows(),
          for (var i = 0; i < tracks.length; i++)
            TrackTile(
              index: i,
              track: tracks[i],
              onTap: () =>
                  ref.read(playerProvider).playTracks(tracks, startIndex: i),
            ),
          if (!shelf.isLoading && tracks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No songs to show right now.')),
            ),
        ],
      ),
    );
  }
}
