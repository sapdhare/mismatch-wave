import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../taste/languages.dart';

/// "What do you listen to?" — shown on first launch (as Home) and from Settings. The order of taps is the tab order.
class LanguagePicker extends ConsumerStatefulWidget {
  const LanguagePicker({super.key, this.onDone});
  final VoidCallback? onDone;

  @override
  ConsumerState<LanguagePicker> createState() => _LanguagePickerState();
}

class _LanguagePickerState extends ConsumerState<LanguagePicker> {
  late final List<String> _picked = [...ref.read(settingsProvider).languages];
  var _error = false;

  void _done() {
    if (_picked.isEmpty) return setState(() => _error = true);
    ref
        .read(settingsProvider.notifier)
        .update(ref.read(settingsProvider).copyWith(languages: _picked));
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const SizedBox(height: 12),
                Text(
                  'What do you listen to?',
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Home is built from your languages. You can change them in Settings.',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final l in languages)
                      FilterChip(
                        label: Text(
                          l.native == l.label
                              ? l.label
                              : '${l.label} · ${l.native}',
                        ),
                        selected: _picked.contains(l.id),
                        onSelected: (on) => setState(() {
                          _error = false;
                          on ? _picked.add(l.id) : _picked.remove(l.id);
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_error)
            Text(
              'Pick at least one language.',
              style: TextStyle(color: cs.error),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _done,
                child: const Text('Continue'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
