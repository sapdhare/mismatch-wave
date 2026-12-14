import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import 'player_theme.dart';
import 'widgets/track_tile.dart';

class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const PlayerTheme(child: QueueSheet()),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upNext = ref.watch(playerStateProvider).value?.upNext ?? const [];
    final player = ref.read(playerProvider);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: upNext.isEmpty
          ? const Center(
              child: Text(
                'Nothing queued. Related songs will be added automatically.',
              ),
            )
          : ReorderableListView.builder(
              itemCount: upNext.length,
              onReorderItem: player.moveUpNext,
              itemBuilder: (_, i) => Dismissible(
                key: ValueKey('q-$i-${upNext[i].key}'),
                direction: DismissDirection.endToStart,
                onDismissed: (_) => player.removeUpNext(i),
                child: TrackTile(
                  track: upNext[i],
                  onTap: () {
                    player.jumpToUpNext(i);
                    Navigator.pop(context);
                  },
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: const Icon(Icons.drag_handle_rounded),
                  ),
                ),
              ),
            ),
    );
  }
}
