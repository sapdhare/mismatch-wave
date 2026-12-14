import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/models.dart';
import '../theme/palettes.dart';

@immutable
class AppSettings {
  const AppSettings({
    required this.quality,
    required this.lockedPalette,
    required this.brightness,
    this.languages = const [],
    this.smoothTransitions = true,
    this.earbudWake = true,
  });

  static const defaults = AppSettings(
    quality: AudioQuality.best,
    lockedPalette: null,
    brightness: Brightness.dark,
  );

  final AudioQuality quality;

  /// null = follow the song's genre (spec 3); set = "Lock player to one palette".
  final PaletteId? lockedPalette;
  final Brightness brightness;

  /// Language ids picked on first launch, in the user's order. Empty = not picked yet.
  final List<String> languages;

  /// Songs fade out at the end and the next one fades in.
  final bool smoothTransitions;

  /// A tap on the earbuds starts music even when the app is not open.
  final bool earbudWake;

  AppSettings copyWith({
    AudioQuality? quality,
    PaletteId? Function()? lockedPalette,
    Brightness? brightness,
    List<String>? languages,
    bool? smoothTransitions,
    bool? earbudWake,
  }) => AppSettings(
    quality: quality ?? this.quality,
    lockedPalette: lockedPalette == null ? this.lockedPalette : lockedPalette(),
    brightness: brightness ?? this.brightness,
    languages: languages ?? this.languages,
    smoothTransitions: smoothTransitions ?? this.smoothTransitions,
    earbudWake: earbudWake ?? this.earbudWake,
  );
}

class SettingsStore {
  SettingsStore(this._prefs);
  final SharedPreferences _prefs;

  static T? _byName<T extends Enum>(List<T> values, String? name) =>
      values.where((v) => v.name == name).firstOrNull;

  AppSettings load() => AppSettings(
    quality:
        _byName(AudioQuality.values, _prefs.getString('quality')) ??
        AppSettings.defaults.quality,
    lockedPalette: _byName(PaletteId.values, _prefs.getString('lockedPalette')),
    brightness:
        _byName(Brightness.values, _prefs.getString('brightness')) ??
        AppSettings.defaults.brightness,
    languages: _prefs.getStringList('languages') ?? const [],
    smoothTransitions: _prefs.getBool('smooth') ?? true,
    earbudWake: _prefs.getBool('earbudWake') ?? true,
  );

  Future<void> save(AppSettings s) async {
    await _prefs.setString('quality', s.quality.name);
    if (s.lockedPalette == null) {
      await _prefs.remove('lockedPalette');
    } else {
      await _prefs.setString('lockedPalette', s.lockedPalette!.name);
    }
    await _prefs.setString('brightness', s.brightness.name);
    await _prefs.setStringList('languages', s.languages);
    await _prefs.setBool('smooth', s.smoothTransitions);
    await _prefs.setBool('earbudWake', s.earbudWake);
  }
}
