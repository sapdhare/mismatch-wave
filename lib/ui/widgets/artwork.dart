import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models.dart';

class Artwork extends StatelessWidget {
  const Artwork(this.track, {super.key, this.size = 48, this.radius = 10});
  final Track? track;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = track?.artworkUrl;
    final placeholder = ColoredBox(
      color: cs.surfaceContainer,
      child: Icon(
        Icons.music_note_rounded,
        color: cs.onSurfaceVariant,
        size: size * 0.45,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
