import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/app.dart';
import '../app/providers.dart';
import '../player/player_controller.dart';
import '../update/update_check.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'playlists_screen.dart';
import 'mini_player.dart';
import 'search_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  var _index = 0;
  var _lastNotice = 0;

  // One navigator per tab: pages open inside the tab, so the mini player and tab bar stay on every page.
  // Now Playing and video still open full screen (pushed from outside the tabs, on the root navigator).
  final _tabs = List.generate(3, (_) => GlobalKey<NavigatorState>());

  void goTo(int i) {
    if (i == _index) {
      _tabs[i].currentState?.popUntil(
        (r) => r.isFirst,
      ); // tapping the open tab again goes back to its first page
    } else {
      setState(() => _index = i);
    }
  }

  static const _share = MethodChannel('mismatch_wave/share');

  @override
  void initState() {
    super.initState();
    // "Share → MisMatch Wave" from YouTube, Spotify or JioSaavn imports the shared playlist.
    _share.setMethodCallHandler((c) async {
      if (c.method == 'shared' && mounted)
        await importFromLink(context, ref, c.arguments as String);
    });
    _share.invokeMethod<String>('initial').then((t) {
      if (t != null && mounted) unawaited(importFromLink(context, ref, t));
    }, onError: (_) {}); // not on Android (tests)
    unawaited(_offerUpdate());
  }

  /// Once per app start: says so when a newer version is on GitHub.
  Future<void> _offerUpdate() async {
    final update = await ref.read(updateCheckProvider)?.call();
    if (update == null || !mounted) return;
    final open = ref.read(openUrlProvider);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Update available'),
        content: Text(['Version ${update.version}', if (update.notes.isNotEmpty) update.notes].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Later')),
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              unawaited(open(downloadFor(Abi.current())));
            },
            child: const Text('Download'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(playerStateProvider, (_, next) {
      final n = next.value?.notice;
      if (n == null || n.id <= _lastNotice) return;
      _lastNotice = n.id;
      scaffoldMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(n.text),
            action: n.kind == NoticeKind.offline
                ? SnackBarAction(label: 'Downloads', onPressed: () => goTo(2))
                : null,
          ),
        );
    });
    return Scaffold(
      key: const Key('shell-scaffold'),
      extendBody:
          true, // pages scroll under the frosted mini player and tab bar
      // Android back closes the tab's own pages first; on a tab's first page it leaves the app as before.
      body: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          final tab = _tabs[_index].currentState;
          if (tab != null && tab.canPop()) {
            tab.pop();
          } else {
            SystemNavigator.pop();
          }
        },
        child: IndexedStack(
          index: _index,
          children: [
            for (final (i, page) in [
              HomeScreen(onOpenSearch: () => goTo(1)),
              const SearchScreen(),
              const LibraryScreen(),
            ].indexed)
              Navigator(
                key: _tabs[i],
                onGenerateRoute: (_) =>
                    MaterialPageRoute<void>(builder: (_) => page),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        key: const Key('shell-bottom'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: NavigationBar(
                backgroundColor: Theme.of(context).colorScheme.surfaceContainer
                    .withValues(alpha: 0.8),
                selectedIndex: _index,
                onDestinationSelected: goTo,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.search_rounded),
                    label: 'Search',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.library_music_outlined),
                    selectedIcon: Icon(Icons.library_music_rounded),
                    label: 'Library',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
