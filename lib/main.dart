import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/crash_guard.dart';
import 'bootstrap.dart';
import 'ui/splash_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installCrashGuards();
  LicenseRegistry.addLicense(
    () => Stream.value(
      const LicenseEntryWithLineBreaks(
        ['NewPipeExtractor', 'jaudiotagger', 'OkHttp'],
        'NewPipeExtractor: GNU General Public License v3.0 (https://github.com/TeamNewPipe/NewPipeExtractor).\n'
        'jaudiotagger: GNU Lesser General Public License v2.1.\n'
        'OkHttp: Apache License 2.0.',
      ),
    ),
  );
  runApp(const SplashView());
  await _launch();
}

Future<void> _launch() async {
  try {
    final services = await bootstrap();
    runApp(
      ProviderScope(
        retry: (_, _) => null, // failures are handled by source health and failover, not silent retries
        overrides: services.overrides,
        child: const MismatchApp(),
      ),
    );
  } catch (e, st) {
    debugPrint('[wave] start failed: $e\n$st');
    runApp(StartupErrorApp(onRetry: _launch));
  }
}
