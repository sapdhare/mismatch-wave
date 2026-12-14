import 'dart:ui';

import 'package:flutter/material.dart';

/// Nothing going wrong in the background may take the app down or paint a red/grey error box over the music.
/// Errors are logged; playback and failover deal with the consequences.
void installCrashGuards() {
  FlutterError.onError = (d) =>
      debugPrint('[wave] flutter error: ${d.exceptionAsString()}');
  PlatformDispatcher.instance.onError = (e, s) {
    debugPrint('[wave] uncaught: $e\n$s');
    return true; // handled
  };
  ErrorWidget.builder = (_) => const SizedBox.shrink();
}

/// Shown instead of a frozen splash screen when starting the app fails (for example a full disk).
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Couldn't start MisMatch Wave.",
                style: TextStyle(fontSize: 18),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      ),
    ),
  );
}
