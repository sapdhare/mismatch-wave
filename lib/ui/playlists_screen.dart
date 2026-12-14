import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app.dart' show scaffoldMessengerKey;
import '../app/providers.dart';
import '../library/playlist_import.dart';
import 'widgets/error_view.dart';
import 'widgets/track_tile.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.read(libraryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlists'),
        actions: [
          if (ref.watch(playlistImporterProvider) != null)
            IconButton(
              tooltip: 'Import from link',
              icon: const Icon(Icons.link_rounded),
              onPressed: () => importFromLink(context, ref),
            ),
          IconButton(
            tooltip: 'New playlist',
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              final name = await promptText(
                context,
                title: 'New playlist',
                hint: 'Playlist name',
              );
              if (name != null && name.trim().isNotEmpty)
                await lib.createPlaylist(name.trim());
            },
          ),
        ],
      ),
      body: ref
          .watch(playlistsProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e),
            data: (lists) => lists.isEmpty
                ? const Center(
                    child: Text(
                      'No playlists yet. Tap + to make one, or import one from a link.',
                    ),
                  )
                : ListView(
                    children: [
                      for (final p in lists)
                        ListTile(
                          leading: const Icon(Icons.queue_music_rounded),
                          title: Text(p.name),
                          subtitle: Text(
                            '${p.trackCount} ${p.trackCount == 1 ? 'song' : 'songs'}',
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PlaylistScreen(p.id, p.name),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}

class PlaylistScreen extends ConsumerWidget {
  const PlaylistScreen(this.id, this.name, {super.key});
  final int id;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.read(libraryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Playlist options',
            onSelected: (v) async {
              if (v == 'rename') {
                final n = await promptText(
                  context,
                  title: 'Rename playlist',
                  initial: name,
                );
                if (n != null && n.trim().isNotEmpty)
                  await lib.renamePlaylist(id, n.trim());
              } else if (v == 'delete') {
                await lib.deletePlaylist(id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
            ],
          ),
        ],
      ),
      body: ref
          .watch(playlistTracksProvider(id))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e),
            data: (tracks) => tracks.isEmpty
                ? const Center(
                    child: Text(
                      'Add songs with "Add to playlist…" in any song menu.',
                    ),
                  )
                : ReorderableListView.builder(
                    header: PlayAllBar(tracks),
                    itemCount: tracks.length,
                    onReorderItem: (from, to) =>
                        lib.movePlaylistItem(id, from, to),
                    itemBuilder: (_, i) => TrackTile(
                      key: ValueKey('p$id-$i-${tracks[i].key}'),
                      track: tracks[i],
                      onTap: () => ref
                          .read(playerProvider)
                          .playTracks(tracks, startIndex: i),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TrackMenu(
                            track: tracks[i],
                            onRemove: () => lib.removeFromPlaylist(id, i),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: const Icon(Icons.drag_handle_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
    );
  }
}

void _say(String text) => scaffoldMessengerKey.currentState?.showSnackBar(
  SnackBar(content: Text(text)),
);

/// Imports a YouTube / YouTube Music / Spotify / JioSaavn playlist as a new playlist. [shared] is text shared from
/// another app; without it the user pastes a link (a link already on the clipboard is filled in).
Future<void> importFromLink(
  BuildContext context,
  WidgetRef ref, [
  String? shared,
]) async {
  final importer = ref.read(playlistImporterProvider);
  if (importer == null) return;
  final text = shared ?? await _askForLink(context);
  if (text == null || text.trim().isEmpty || !context.mounted) return;
  final link = parsePlaylistLink(text);
  if (link == null) return _say("That isn't a playlist link.");

  final lib = ref.read(libraryProvider);
  final status = ValueNotifier('Reading the playlist…');
  final nav = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: status,
                builder: (_, s, _) => Text(s),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  var open = true;
  void close() {
    if (open) nav.pop(); // only the progress dialog, never the screen under it
    open = false;
  }

  try {
    final r = await importer.run(
      link,
      onProgress: (done, total) =>
          status.value = 'Finding songs… $done of $total',
    );
    close();
    if (r.tracks.isEmpty)
      return _say('No songs could be imported from that link.');
    final name = (r.name == null || r.name!.trim().isEmpty)
        ? 'Imported playlist'
        : r.name!.trim();
    final id = await lib.createPlaylist(name);
    for (final t in r.tracks) {
      await lib.addToPlaylist(id, t);
    }
    _say(
      'Imported ${r.tracks.length} songs into "$name"${r.missed > 0 ? ' (${r.missed} not available)' : ''}',
    );
  } catch (_) {
    close();
    _say("Couldn't import that playlist. Check the link and your connection.");
  }
}

/// The paste box. Opens at once; a playlist link on the clipboard is filled in when the clipboard answers.
Future<String?> _askForLink(BuildContext context) {
  final ctrl = TextEditingController();
  Clipboard.getData(Clipboard.kTextPlain).then((d) {
    final clip = d?.text ?? '';
    if (ctrl.text.isEmpty && parsePlaylistLink(clip) != null) ctrl.text = clip;
  }, onError: (_) {}); // no clipboard access: an empty box is fine
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Import playlist'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        minLines: 1,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          hintText: 'Playlist link, or a list of song links',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, ctrl.text),
          child: const Text('Import'),
        ),
      ],
    ),
  );
}
