import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// Genre colours for the player only (spec 3), blended over 600 ms.
class PlayerTheme extends ConsumerWidget {
  const PlayerTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(playerPaletteProvider);
    final b = ref.watch(settingsProvider.select((s) => s.brightness));
    return AnimatedTheme(
      data: buildTheme(Palettes.of(id, b), b),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      child: child,
    );
  }
}
