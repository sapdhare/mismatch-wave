import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../downloads/download_controller.dart';
import 'widgets/track_tile.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(downloadedProvider).value ?? const [];
    final jobs =
        (ref.watch(downloadJobsProvider).value ?? const <DownloadJob>[])
            .where((j) => j.status != DownloadStatus.complete)
            .toList();
    final dl = ref.read(downloadsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Downloads')),
      body: done.isEmpty && jobs.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Saved songs play without internet. Tap ⬇ Save on any song.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                for (final j in jobs)
                  ListTile(
                    title: Text(
                      j.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: j.status == DownloadStatus.failed
                        ? const Text("Couldn't download")
                        : LinearProgressIndicator(
                            value: j.progress <= 0 ? null : j.progress,
                          ),
                    trailing: switch (j.status) {
                      DownloadStatus.failed => TextButton(
                        onPressed: () => dl.retry(j),
                        child: const Text('Retry'),
                      ),
                      DownloadStatus.paused => IconButton(
                        tooltip: 'Resume',
                        icon: const Icon(Icons.play_arrow_rounded),
                        onPressed: () => dl.resume(j),
                      ),
                      _ => IconButton(
                        tooltip: 'Pause',
                        icon: const Icon(Icons.pause_rounded),
                        onPressed: () => dl.pause(j),
                      ),
                    },
                  ),
                for (var i = 0; i < done.length; i++)
                  TrackTile(
                    track: done[i],
                    onTap: () => ref
                        .read(playerProvider)
                        .playTracks(done, startIndex: i),
                    trailing: IconButton(
                      tooltip: 'Delete download',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => dl.delete(done[i]),
                    ),
                  ),
              ],
            ),
    );
  }
}
