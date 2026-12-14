import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/settings/app_settings.dart';
import 'package:mismatch_wave/theme/palettes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('defaults: best quality, genre colours, dark theme', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsStore(await SharedPreferences.getInstance()).load();
    expect(s.quality, AudioQuality.best);
    expect(s.lockedPalette, isNull);
    expect(s.brightness, Brightness.dark);
  });

  test('save then load round-trips every field', () async {
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(await SharedPreferences.getInstance());
    await store.save(
      AppSettings.defaults.copyWith(
        quality: AudioQuality.dataSaver,
        lockedPalette: () => PaletteId.ocean,
        brightness: Brightness.light,
      ),
    );
    final s = store.load();
    expect(s.quality, AudioQuality.dataSaver);
    expect(s.lockedPalette, PaletteId.ocean);
    expect(s.brightness, Brightness.light);
    await store.save(s.copyWith(lockedPalette: () => null));
    expect(store.load().lockedPalette, isNull);
  });

  test('unknown stored values fall back to defaults', () async {
    SharedPreferences.setMockInitialValues({
      'quality': 'ultra',
      'lockedPalette': 'neon',
      'brightness': 'x',
    });
    final s = SettingsStore(await SharedPreferences.getInstance()).load();
    expect(s.quality, AudioQuality.best);
    expect(s.lockedPalette, isNull);
    expect(s.brightness, Brightness.dark);
  });
}
