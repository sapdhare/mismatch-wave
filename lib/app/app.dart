import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';
import '../ui/shell.dart';
import 'providers.dart';

final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class MismatchApp extends ConsumerWidget {
  const MismatchApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(settingsProvider.select((s) => s.brightness));
    return MaterialApp(
      title: 'MisMatch Wave',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: buildTheme(Palettes.of(PaletteId.violet, b), b),
      home: const AppShell(),
    );
  }
}
