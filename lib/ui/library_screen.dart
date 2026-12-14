import 'package:flutter/material.dart';

import '../app/providers.dart';
import 'downloads_screen.dart';
import 'playlists_screen.dart';
import 'track_list_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void push(Widget w) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    return SafeArea(
      bottom: false,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Library',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.download_done_rounded),
            title: const Text('Downloads'),
            subtitle: const Text('Plays offline'),
            onTap: () => push(const DownloadsScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.favorite_rounded),
            title: const Text('Favorites'),
            onTap: () => push(
              TrackListScreen(
                title: 'Favorites',
                source: favoritesProvider,
                empty: 'Tap ♥ on a song to keep it here.',
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: const Text('Playlists'),
            onTap: () => push(const PlaylistsScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.history_rounded),
            title: const Text('History'),
            onTap: () => push(
              TrackListScreen(
                title: 'History',
                source: historyProvider,
                empty: 'Songs you play will show up here.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
