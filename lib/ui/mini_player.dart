import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import 'now_playing_screen.dart';
import 'player_theme.dart';
import 'widgets/artwork.dart';
import 'widgets/motion.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(playerStateProvider).value;
    final t = s?.current;
    if (t == null) return const SizedBox.shrink();
    final player = ref.read(playerProvider);
    return PlayerTheme(
      child: Builder(
        builder: (context) {
          final cs = Theme.of(context).colorScheme;
          final pos = ref.watch(positionProvider).value ?? Duration.zero;
          final dur = s!.duration ?? t.duration;
          final progress = (dur == null || dur.inMilliseconds == 0)
              ? 0.0
              : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
          return Dismissible(
            key: const Key('mini-player-body'),
            direction: DismissDirection.horizontal,
            confirmDismiss: (dir) async {
              if (dir == DismissDirection.endToStart) {
                await player.skipNext();
              } else {
                await player.skipPrevious();
              }
              return false; // stay on screen
            },
            // A floating pill of frosted glass: the page shows through, blurred.
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Material(
                    key: const Key('mini-player-material'),
                    color: cs.surfaceContainer.withValues(alpha: 0.78),
                    child: InkWell(
                      onTap: () =>
                          Navigator.of(context).push(NowPlayingScreen.route()),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                            child: Row(
                              children: [
                                Hero(
                                  tag: playerArtworkHero,
                                  child: Artwork(t, size: 44, radius: 8),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        t.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (s.loading)
                                  const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                else
                                  Bounce(
                                    child: IconButton.filled(
                                      tooltip: s.playing ? 'Pause' : 'Play',
                                      onPressed: buzz(player.togglePlay),
                                      icon: PlayPauseIcon(playing: s.playing),
                                    ),
                                  ),
                                IconButton(
                                  tooltip: 'Close player',
                                  onPressed: player.close,
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ],
                            ),
                          ),
                          LinearProgressIndicator(
                            value: progress,
                            minHeight: 2,
                            color: cs.primary,
                            backgroundColor: Colors.transparent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
