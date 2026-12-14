import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/models.dart';
import '../../downloads/download_controller.dart';
import 'artwork.dart';
import 'motion.dart';

String formatDuration(Duration? d) {
  if (d == null) return '';
  final h = d.inHours,
      m = d.inMinutes % 60,
      s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

class TrackTile extends ConsumerWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.trailing,
    this.index = 0,
  });
  final Track track;
  final VoidCallback onTap;
  final Widget? trailing;

  /// Position in its list: rows fade in one after another.
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final meta = [
      track.artist,
      formatDuration(track.duration),
    ].where((s) => s.isNotEmpty).join(' · ');
    return FadeSlideIn(
      index: index,
      child: ListTile(
        key: ValueKey('track-${track.key}'),
        leading: Artwork(track),
        title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
        onTap: onTap,
        trailing: trailing ?? TrackMenu(track: track),
      ),
    );
  }
}

class TrackMenu extends ConsumerWidget {
  const TrackMenu({super.key, required this.track, this.onRemove});
  final Track track;

  /// Adds "Remove from playlist" when set.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'More options',
      onSelected: (v) async {
        final player = ref.read(playerProvider);
        final lib = ref.read(libraryProvider);
        switch (v) {
          case 'next':
            player.playNext(track);
          case 'radio':
            await player.startRadio(
              track,
            ); // autoplay builds the rest from this song
          case 'queue':
            player.addToQueue(track);
          case 'fav':
            await lib.setFavorite(track, true);
          case 'playlist':
            if (context.mounted) await showAddToPlaylist(context, ref, track);
          case 'download':
            await ref
                .read(downloadsProvider)
                .download(track, DownloadKind.audio);
          case 'remove':
            onRemove?.call();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'next', child: Text('Play next')),
        const PopupMenuItem(value: 'radio', child: Text('Start radio')),
        const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
        const PopupMenuItem(value: 'fav', child: Text('Add to favorites')),
        const PopupMenuItem(value: 'playlist', child: Text('Add to playlist…')),
        const PopupMenuItem(value: 'download', child: Text('Download')),
        if (onRemove != null)
          const PopupMenuItem(
            value: 'remove',
            child: Text('Remove from playlist'),
          ),
      ],
    );
  }
}

/// "Play all" above a song list, the same button the artist page uses.
class PlayAllBar extends ConsumerWidget {
  const PlayAllBar(this.tracks, {super.key});
  final List<Track> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: () => ref.read(playerProvider).playTracks(tracks),
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('Play all'),
      ),
    ),
  );
}

Future<void> showAddToPlaylist(
  BuildContext context,
  WidgetRef ref,
  Track track,
) async {
  final lib = ref.read(libraryProvider);
  final lists = await lib.watchPlaylists().first;
  if (!context.mounted) return;
  final chosen = await showModalBottomSheet<int>(
    context: context,
    useRootNavigator:
        true, // over the whole screen, not just the tab the menu was opened in
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('New playlist'),
            onTap: () async {
              final name = await promptText(
                c,
                title: 'New playlist',
                hint: 'Playlist name',
              );
              if (name == null || name.trim().isEmpty) return;
              final id = await lib.createPlaylist(name.trim());
              if (c.mounted) Navigator.pop(c, id);
            },
          ),
          for (final p in lists)
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: Text(p.name),
              onTap: () => Navigator.pop(c, p.id),
            ),
        ],
      ),
    ),
  );
  if (chosen != null) await lib.addToPlaylist(chosen, track);
}

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String hint = '',
  String initial = '',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, ctrl.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
