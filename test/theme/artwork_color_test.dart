import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/theme/artwork_color.dart';
import 'package:mismatch_wave/theme/palettes.dart';

Future<Uint8List> solidPng(Color color) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.drawRect(const Rect.fromLTWH(0, 0, 200, 200), Paint()..color = color);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 200, 20),
    Paint()..color = const Color(0xFF808080),
  );
  final img = await rec.endRecording().toImage(200, 200);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer
      .asUint8List();
}

void main() {
  testWidgets('art colour maps to the spec hue ranges; gray falls through', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final cases = {
        const Color(0xFFE0501A): PaletteId.ember,
        const Color(0xFF1A7FE0): PaletteId.ocean,
        const Color(0xFF9B30E0): PaletteId.violet,
        const Color(0xFF777777): null,
      };
      for (final e in cases.entries) {
        expect(
          await paletteFromArtwork(MemoryImage(await solidPng(e.key))),
          e.value,
          reason: '${e.key}',
        );
      }
      expect(
        await dominantColor(
          MemoryImage(await solidPng(const Color(0xFF777777))),
        ),
        isNull,
      );
    });
  });

  testWidgets('broken image gives null instead of throwing', (tester) async {
    await tester.runAsync(() async {
      expect(
        await paletteFromArtwork(MemoryImage(Uint8List.fromList([1, 2, 3]))),
        isNull,
      );
    });
  });
}
