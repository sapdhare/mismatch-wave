import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../app/providers.dart';
import '../core/models.dart';
import 'widgets/error_view.dart';
import 'widgets/track_tile.dart';

class TrackListScreen extends ConsumerWidget {
  const TrackListScreen({
    super.key,
    required this.title,
    required this.source,
    this.empty = 'Nothing here yet.',
    this.actions = const [],
  });
  final String title;
  final ProviderListenable<AsyncValue<List<Track>>> source;
  final String empty;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: ref
          .watch(source)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e),
            data: (tracks) => tracks.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(empty, textAlign: TextAlign.center),
                    ),
                  )
                : ListView.builder(
                    itemCount: tracks.length + 1,
                    itemBuilder: (_, i) => i == 0
                        ? PlayAllBar(tracks)
                        : TrackTile(
                            track: tracks[i - 1],
                            onTap: () => ref
                                .read(playerProvider)
                                .playTracks(tracks, startIndex: i - 1),
                          ),
                  ),
          ),
    );
  }
}
