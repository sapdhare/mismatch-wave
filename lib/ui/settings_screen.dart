import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/models.dart';
import '../taste/languages.dart';
import '../theme/palettes.dart';
import 'equalizer_screen.dart';
import 'language_picker.dart';
import 'widgets/error_view.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    Widget header(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        t,
        style: TextStyle(
          color: cs.primary,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
    void snack(String t) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          header('Playback'),
          const ListTile(
            title: Text('Audio quality'),
            subtitle: Text('Data saver uses about half the data'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<AudioQuality>(
              segments: const [
                ButtonSegment(value: AudioQuality.best, label: Text('Best')),
                ButtonSegment(
                  value: AudioQuality.dataSaver,
                  label: Text('Data saver'),
                ),
              ],
              selected: {s.quality},
              onSelectionChanged: (v) => n.update(s.copyWith(quality: v.first)),
            ),
          ),
          if (ref.watch(equalizerProvider) case final eq?)
            ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('Equalizer'),
              subtitle: const Text('Bass, treble, presets and loudness'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  Navigator.of(context).push(EqualizerScreen.route(eq)),
            ),
          SwitchListTile(
            title: const Text('Smooth transitions'),
            subtitle: const Text('Songs fade into each other'),
            value: s.smoothTransitions,
            onChanged: (v) => n.update(s.copyWith(smoothTransitions: v)),
          ),
          SwitchListTile(
            title: const Text('Earbud wake-up'),
            subtitle: const Text(
              'Tap your earbuds to start music even when the app is closed',
            ),
            value: s.earbudWake,
            onChanged: (v) => n.update(s.copyWith(earbudWake: v)),
          ),
          header('Home'),
          ListTile(
            title: const Text('Languages'),
            subtitle: Text(
              [for (final id in s.languages) languageById(id)?.label ?? id]
                  .join(', '),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (c) => Scaffold(
                  appBar: AppBar(title: const Text('Languages')),
                  body: LanguagePicker(onDone: () => Navigator.of(c).pop()),
                ),
              ),
            ),
          ),
          header('Look'),
          const ListTile(
            title: Text('Player colours'),
            subtitle: Text(
              'Only the player changes colour; the rest of the app stays Violet.',
            ),
          ),
          RadioGroup<PaletteId?>(
            groupValue: s.lockedPalette,
            onChanged: (v) => n.update(s.copyWith(lockedPalette: () => v)),
            child: Column(
              children: [
                const RadioListTile<PaletteId?>(
                  value: null,
                  title: Text("Match the song's genre"),
                ),
                for (final p in PaletteId.values)
                  RadioListTile<PaletteId?>(value: p, title: Text(p.label)),
              ],
            ),
          ),
          const ListTile(title: Text('Theme')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<Brightness>(
              segments: const [
                ButtonSegment(value: Brightness.dark, label: Text('Dark')),
                ButtonSegment(value: Brightness.light, label: Text('Light')),
              ],
              selected: {s.brightness},
              onSelectionChanged: (v) =>
                  n.update(s.copyWith(brightness: v.first)),
            ),
          ),
          header('Library'),
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: const Text('Export library'),
            subtitle: const Text(
              'Favorites, playlists and history as one file',
            ),
            onTap: () async {
              try {
                final data = await ref.read(libraryProvider).exportJson();
                final bytes = Uint8List.fromList(
                  utf8.encode(const JsonEncoder.withIndent(' ').convert(data)),
                );
                final uri = await FilePicker.saveFile(
                  fileName: 'mismatch-wave-library.json',
                  bytes: bytes,
                  mimeType: 'application/json',
                );
                if (uri != null) snack('Library exported');
              } catch (e) {
                snack(friendlyError(e));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: const Text('Import library'),
            subtitle: const Text('Adds to what you have; nothing is removed'),
            onTap: () async {
              try {
                final files = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['json'],
                );
                if (files.isEmpty) return;
                final map = json.decode(
                  await files.first.xFile.readAsString(),
                ) as Map<String, Object?>;
                await ref.read(libraryProvider).importJson(map);
                snack('Library imported');
              } catch (e) {
                snack("That file isn't a MisMatch Wave library.");
              }
            },
          ),
          header('About'),
          const ListTile(
            title: Text('MisMatch Wave'),
            subtitle: Text('No account. No ads. No tracking.'),
          ),
          ListTile(
            title: const Text('Open-source licences'),
            subtitle: const Text('MisMatch Wave is free software (GPLv3)'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'MisMatch Wave',
            ),
          ),
          const _Credits(),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Credits extends StatelessWidget {
  const _Credits();

  static const _team = ['S. S.', 'A. T.', 'R. M.'];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              cs.primary.withValues(alpha: 0.22),
              cs.surfaceContainerHigh,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CREDITS',
                style: text.labelSmall?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 14),
              for (final name in _team)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        child: Text(
                          name.split(' ').map((w) => w[0]).join(),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        name,
                        style: text.titleMedium?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              Divider(height: 20, color: cs.onSurface.withValues(alpha: 0.12)),
              Text(
                'Created and maintained by',
                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                'MisMatch',
                style: text.headlineSmall?.copyWith(
                  color: cs.primary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
