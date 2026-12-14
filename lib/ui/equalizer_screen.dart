import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../player/equalizer.dart';

class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen(this.eq, {super.key});
  final Equalizer eq;

  static Route<void> route(Equalizer eq) =>
      MaterialPageRoute(builder: (_) => EqualizerScreen(eq));

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

String _hz(double f) => f >= 1000
    ? '${(f / 1000).toStringAsFixed(f >= 10000 ? 0 : 1)} kHz'
    : '${f.round()} Hz';

class _EqualizerScreenState extends State<EqualizerScreen> {
  Equalizer get e => widget.eq;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Equalizer')),
      body: ListView(
        children: [
          StreamBuilder<bool>(
            stream: e.eq.enabledStream,
            builder: (_, s) => SwitchListTile(
              title: const Text('Equalizer'),
              value: s.data ?? false,
              onChanged: e.setOn,
            ),
          ),
          StreamBuilder<bool>(
            stream: e.boost.enabledStream,
            builder: (_, s) => SwitchListTile(
              title: const Text('Loudness boost'),
              subtitle: const Text('Louder quiet songs'),
              value: s.data ?? false,
              onChanged: e.setBoost,
            ),
          ),
          FutureBuilder<AndroidEqualizerParameters>(
            future: e.eq.parameters,
            builder: (_, snap) {
              final p = snap.data;
              if (p == null) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Play a song to adjust the sound.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                );
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final name in eqPresets.keys)
                          ActionChip(
                            label: Text(name),
                            onPressed: () async {
                              await e.setOn(true);
                              await e.setGains(
                                presetGains(
                                  eqPresets[name]!,
                                  p.bands.length,
                                  p.minDecibels,
                                  p.maxDecibels,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  for (final b in p.bands)
                    StreamBuilder<double>(
                      stream: b.gainStream,
                      builder: (_, g) => ListTile(
                        title: Text(_hz(b.centerFrequency)),
                        subtitle: Slider(
                          min: p.minDecibels,
                          max: p.maxDecibels,
                          value: (g.data ?? 0).clamp(
                            p.minDecibels,
                            p.maxDecibels,
                          ),
                          label: '${(g.data ?? 0).toStringAsFixed(1)} dB',
                          divisions: ((p.maxDecibels - p.minDecibels) * 2)
                              .round(),
                          onChanged: b.setGain,
                          onChangeEnd: (_) => e.save(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
