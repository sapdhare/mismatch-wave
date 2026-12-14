import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart'
    hide RepeatMode; // ours is in player/play_queue.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/providers.dart';
import '../core/models.dart';
import '../downloads/download_controller.dart';
import '../player/play_queue.dart';
import 'player_theme.dart';
import 'queue_sheet.dart';
import 'widgets/artwork.dart';
import 'widgets/motion.dart';
import 'widgets/track_tile.dart';

class NowPlayingScreen extends ConsumerWidget {
  const NowPlayingScreen({super.key});

  static Route<void> route() => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const NowPlayingScreen(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(playerStateProvider).value;
    final t = s?.current;
    final from = s?.playedFrom ?? t;
    final player = ref.read(playerProvider);
    return PlayerTheme(
      child: Builder(
        builder: (context) {
          final cs = Theme.of(context).colorScheme;
          if (t == null || s == null || from == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const Center(child: Text('Nothing playing')),
            );
          }
          final pos = ref.watch(positionProvider).value ?? Duration.zero;
          final dur = s.duration ?? t.duration ?? Duration.zero;
          final fav = ref.watch(isFavoriteProvider(t.key)).value ?? false;
          return Stack(
            children: [
              Positioned.fill(child: _ArtworkGlow(t)),
              Scaffold(
                backgroundColor: Colors.transparent,
                appBar: AppBar(
                  backgroundColor: Colors.transparent,
                  leading: IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  title: Text(
                    'Now playing',
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 13,
                      letterSpacing: 1.2,
                    ),
                  ),
                  centerTitle: true,
                ),
                body: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    children: [
                      const SizedBox(height: 8),
                      // Capped by screen height so the seek bar and controls stay on screen without scrolling.
                      // Breathes: a little smaller while paused, springs back on play. Flies in from the mini player.
                      LayoutBuilder(
                        builder: (_, c) => Center(
                          child: AnimatedScale(
                            key: const Key('player-artwork'),
                            scale: s.playing ? 1 : 0.86,
                            duration: const Duration(milliseconds: 550),
                            curve: Curves.easeOutBack,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 30,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: Hero(
                                tag: playerArtworkHero,
                                child: Artwork(
                                  t,
                                  size: math.min(
                                    c.maxWidth,
                                    MediaQuery.sizeOf(context).height * 0.38,
                                  ),
                                  radius: 24,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.artist,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 15,
                        ),
                      ),
                      _ThinSeekBar(
                        value: pos.inMilliseconds
                            .clamp(0, dur.inMilliseconds)
                            .toDouble(),
                        max: dur.inMilliseconds == 0
                            ? 1
                            : dur.inMilliseconds.toDouble(),
                        onChanged: dur == Duration.zero
                            ? null
                            : (v) => player.seekTo(
                                Duration(milliseconds: v.round()),
                              ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            formatDuration(pos),
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            formatDuration(dur),
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Bounce(
                            child: IconButton(
                              tooltip: 'Shuffle',
                              isSelected: s.shuffle,
                              color: s.shuffle
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                              icon: const Icon(Icons.shuffle_rounded),
                              onPressed: buzz(player.toggleShuffle),
                            ),
                          ),
                          Bounce(
                            child: IconButton(
                              tooltip: 'Previous',
                              iconSize: 36,
                              icon: const Icon(Icons.skip_previous_rounded),
                              onPressed: buzz(player.skipPrevious),
                            ),
                          ),
                          Bounce(
                            child: SizedBox.square(
                              dimension: 72,
                              child: IconButton.filled(
                                tooltip: s.playing ? 'Pause' : 'Play',
                                iconSize: 40,
                                icon: s.loading
                                    ? SizedBox.square(
                                        dimension: 28,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: cs.onPrimary,
                                        ),
                                      )
                                    : PlayPauseIcon(
                                        playing: s.playing,
                                        size: 40,
                                      ),
                                onPressed: buzz(player.togglePlay),
                              ),
                            ),
                          ),
                          Bounce(
                            child: IconButton(
                              tooltip: 'Next',
                              iconSize: 36,
                              icon: const Icon(Icons.skip_next_rounded),
                              onPressed: buzz(player.skipNext),
                            ),
                          ),
                          Bounce(
                            child: IconButton(
                              tooltip: 'Repeat',
                              color: s.repeat == RepeatMode.off
                                  ? cs.onSurfaceVariant
                                  : cs.primary,
                              icon: Icon(
                                s.repeat == RepeatMode.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                              ),
                              onPressed: buzz(player.cycleRepeat),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          Semantics(
                            label: 'Save',
                            button: true,
                            excludeSemantics: true,
                            child: ActionChip(
                              avatar: const Icon(
                                Icons.download_rounded,
                                size: 18,
                              ),
                              label: const Text('Save'),
                              onPressed: () => ref
                                  .read(downloadsProvider)
                                  .download(from, DownloadKind.audio),
                            ),
                          ),
                          if (from.source == SourceId.bandcamp)
                            Semantics(
                              label: 'Buy this song',
                              button: true,
                              excludeSemantics: true,
                              child: ActionChip(
                                avatar: const Icon(
                                  Icons.shopping_bag_outlined,
                                  size: 18,
                                ),
                                label: const Text('Buy this song'),
                                onPressed: () => launchUrl(
                                  Uri.parse(from.url),
                                  mode: LaunchMode.externalApplication,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Bounce(
                            child: IconButton(
                              tooltip: 'Favorite',
                              color: fav ? cs.primary : cs.onSurfaceVariant,
                              icon: Icon(
                                fav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                              ),
                              onPressed: buzz(
                                () => ref
                                    .read(libraryProvider)
                                    .setFavorite(t, !fav),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => QueueSheet.show(context),
                            icon: const Icon(Icons.queue_music_rounded),
                            label: Semantics(
                              label: 'Up next',
                              child: const Text('Up next'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Shared by the mini player's and the full player's artwork, so the cover flies between them.
const playerArtworkHero = 'player-artwork';

/// The cover, enlarged and blurred, glowing behind the player; it cross-fades when the song changes.
class _ArtworkGlow extends StatelessWidget {
  const _ArtworkGlow(this.track);
  final Track track;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = track.artworkUrl;
    return ColoredBox(
      color: cs.surface,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 700),
        child: url == null
            ? const SizedBox.expand()
            : Stack(
                key: ValueKey(url),
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                    child: Transform.scale(
                      scale: 1.5,
                      child: CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          cs.surface.withValues(alpha: 0.30),
                          cs.surface.withValues(alpha: 0.70),
                          cs.surface,
                        ],
                        stops: const [0, 0.55, 1],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// A hairline seek bar with no knob that thickens under the finger and settles back on release.
class _ThinSeekBar extends StatefulWidget {
  const _ThinSeekBar({
    required this.value,
    required this.max,
    required this.onChanged,
  });
  final double value;
  final double max;
  final ValueChanged<double>? onChanged;

  @override
  State<_ThinSeekBar> createState() => _ThinSeekBarState();
}

class _ThinSeekBarState extends State<_ThinSeekBar> {
  var _dragging = false;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: _dragging ? 9 : 4),
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    builder: (context, h, _) => SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: h,
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 0,
          elevation: 0,
          pressedElevation: 0,
        ),
        overlayShape: SliderComponentShape.noOverlay,
      ),
      // 48 high: a thin line to look at, a full-size target for the finger (and the space around it).
      child: SizedBox(
        height: 48,
        child: Slider(
          key: const Key('seek-slider'),
          value: widget.value,
          max: widget.max,
          semanticFormatterCallback: (v) =>
              formatDuration(Duration(milliseconds: v.round())),
          onChangeStart: (_) => setState(() => _dragging = true),
          onChangeEnd: (_) => setState(() => _dragging = false),
          onChanged: widget.onChanged,
        ),
      ),
    ),
  );
}
