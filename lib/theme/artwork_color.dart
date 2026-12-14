import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import 'genre_palette.dart';
import 'palettes.dart';

/// Same pipeline as ColorScheme.fromImageProvider (Celebi + Score) but returns
/// null for colourless art instead of seeding with Google Blue.
Future<Color?> dominantColor(ImageProvider provider) async {
  final image = await _load(
    ResizeImage(
      provider,
      width: 112,
      height: 112,
      policy: ResizeImagePolicy.fit,
    ),
  );
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  final rgba = bytes.buffer.asUint8List();
  final argb = <int>[
    for (var i = 0; i + 3 < rgba.length; i += 4)
      (rgba[i + 3] << 24) | (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2],
  ];
  final q = await QuantizerCelebi().quantize(argb, 128);
  const none = 0;
  final best = Score.score(
    q.colorToCount,
    desired: 1,
    fallbackColorARGB: none,
  ).first;
  return best == none ? null : Color(best);
}

Future<PaletteId?> paletteFromArtwork(ImageProvider provider) async {
  try {
    final c = await dominantColor(provider).timeout(const Duration(seconds: 5));
    if (c == null) return null;
    final hsl = HSLColor.fromColor(c);
    return GenrePalette.fromHue(hsl.hue, hsl.saturation);
  } catch (_) {
    return null; // missing/broken art: fall through to the Violet default
  }
}

Future<ui.Image> _load(ImageProvider p) {
  final c = Completer<ui.Image>();
  final stream = p.resolve(ImageConfiguration.empty);
  late final ImageStreamListener l;
  l = ImageStreamListener(
    (info, _) {
      stream.removeListener(l);
      if (!c.isCompleted) c.complete(info.image);
    },
    onError: (e, s) {
      stream.removeListener(l);
      if (!c.isCompleted) c.completeError(e, s);
    },
  );
  stream.addListener(l);
  return c.future;
}
