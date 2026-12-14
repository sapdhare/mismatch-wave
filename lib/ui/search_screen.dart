import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import 'widgets/error_view.dart';
import 'widgets/track_tile.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  String? _query;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<String> get _recent =>
      ref.read(sharedPrefsProvider).getStringList('recentSearches') ?? const [];

  void _submit(String q) {
    final t = q.trim();
    if (t.isEmpty) return;
    _ctrl.text = t;
    FocusScope.of(context).unfocus();
    unawaited(
      ref
          .read(sharedPrefsProvider)
          .setStringList(
            'recentSearches',
            [t, ..._recent.where((r) => r != t)].take(8).toList(),
          ),
    );
    setState(() => _query = t);
  }

  void _forget(String w) {
    unawaited(
      ref.read(sharedPrefsProvider).setStringList('recentSearches', _recent.where((r) => r != w).toList()),
    );
    setState(() {});
  }

  /// [onRemove] adds a cross to each row (the search history).
  Widget _words(List<String> words, IconData icon, {void Function(String)? onRemove}) => ListView(
    children: [
      for (final w in words)
        ListTile(
          leading: Icon(icon),
          title: Text(w),
          trailing: onRemove == null
              ? null
              : IconButton(tooltip: 'Remove', icon: const Icon(Icons.close_rounded), onPressed: () => onRemove(w)),
          onTap: () => _submit(w),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _query;
    final typed = _ctrl.text.trim();
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              key: const Key('search-field'),
              controller: _ctrl,
              textInputAction: TextInputAction.search,
              onSubmitted: _submit,
              decoration: InputDecoration(
                hintText: 'Songs, artists, albums…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _ctrl.clear();
                          _query = null;
                        }),
                      ),
                filled: true,
                fillColor: cs.surfaceContainer,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: switch ((typed, q)) {
              // Typing something new: YouTube's suggestions.
              (final t, final q) when t.isNotEmpty && t != q => _words(
                ref.watch(suggestionsProvider(t)).value ?? const [],
                Icons.search_rounded,
              ),
              // Empty box: recent searches, or a hint.
              ('', _) =>
                _recent.isEmpty
                    ? Center(
                        child: Text(
                          'Search songs and artists.',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      )
                    : _words(_recent, Icons.history_rounded, onRemove: _forget),
              (_, final q?) =>
                ref
                    .watch(searchProvider(q))
                    .when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => ErrorView(
                        error: e,
                        onRetry: () => ref.invalidate(searchProvider(q)),
                      ),
                      data: (r) => r.tracks.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text('No songs found for "$q".'),
                            )
                          : ListView.builder(
                              itemCount: r.tracks.length,
                              // One song, then songs like it (not the rest of this list).
                              itemBuilder: (_, i) => TrackTile(
                                track: r.tracks[i],
                                onTap: () => ref
                                    .read(playerProvider)
                                    .startRadio(r.tracks[i]),
                              ),
                            ),
                    ),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }
}
