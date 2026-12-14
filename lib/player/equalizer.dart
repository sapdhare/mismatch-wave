import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gains in dB from bass to treble. Spread over however many bands the phone's equalizer has.
const eqPresets = <String, List<num>>{
  'Flat': [0, 0, 0, 0, 0],
  'Bass boost': [6, 4, 0, 0, 0],
  'Vocal': [-2, 0, 3, 4, 1],
  'Treble boost': [0, 0, 0, 3, 6],
  'Pop': [-1, 2, 4, 2, -1],
  'Rock': [4, 2, -1, 2, 4],
  'Classical': [4, 3, 0, 2, 3],
};

List<double> presetGains(List<num> preset, int bands, double min, double max) =>
    [
      for (var i = 0; i < bands; i++)
        preset[bands == 1 ? 0 : (i * (preset.length - 1) / (bands - 1)).round()]
            .toDouble()
            .clamp(min, max),
    ];

/// Android's own equalizer and loudness boost on the music player (not video). Settings live in shared preferences.
class Equalizer {
  Equalizer(this._prefs) {
    unawaited(eq.setEnabled(_prefs.getBool('eqOn') ?? false));
    unawaited(boost.setTargetGain(6));
    unawaited(boost.setEnabled(_prefs.getBool('eqBoost') ?? false));
    final saved = _prefs.getStringList('eqGains');
    // The phone's bands are only known once the player has started; the saved gains are applied then.
    if (saved != null) {
      unawaited(
        eq.parameters.then((p) {
          for (var i = 0; i < p.bands.length && i < saved.length; i++) {
            unawaited(p.bands[i].setGain(double.tryParse(saved[i]) ?? 0));
          }
        }),
      );
    }
  }

  final SharedPreferences _prefs;
  final eq = AndroidEqualizer();
  final boost = AndroidLoudnessEnhancer();

  late final pipeline = AudioPipeline(androidAudioEffects: [eq, boost]);

  Future<void> setOn(bool on) async {
    await _prefs.setBool('eqOn', on);
    await eq.setEnabled(on);
  }

  Future<void> setBoost(bool on) async {
    await _prefs.setBool('eqBoost', on);
    await boost.setEnabled(on);
  }

  Future<void> setGains(List<double> gains) async {
    final p = await eq.parameters;
    for (var i = 0; i < p.bands.length && i < gains.length; i++) {
      await p.bands[i].setGain(gains[i]);
    }
    await save();
  }

  Future<void> save() async {
    final p = await eq.parameters;
    await _prefs.setStringList('eqGains', [
      for (final b in p.bands) b.gain.toString(),
    ]);
  }
}
