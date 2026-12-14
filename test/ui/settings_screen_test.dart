import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/theme/palettes.dart';

import '../fakes/test_app.dart';

void main() {
  Future<void> openSettings(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
  }

  testWidgets('changing quality, palette lock and theme persists', (
    tester,
  ) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    await tester.tap(find.text('Data saver'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Deep Ocean'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deep Ocean'));
    await tester.pumpAndSettle();
    // Settings now sits above the tab bar and mini player, so the theme switch is below the fold.
    await tester.scrollUntilVisible(
      find.text('Light'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Pages scroll under the frosted tab bar: lift the switch clear of it, as a finger would.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    final c = tester.container();
    final s = c.read(settingsProvider);
    expect(s.quality, AudioQuality.dataSaver);
    expect(s.lockedPalette, PaletteId.ocean);
    expect(s.brightness, Brightness.light);
    await tester.scrollUntilVisible(
      find.text("Match the song's genre"),
      -200,
      scrollable: find.byType(Scrollable).first,
    ); // scrolled off the top reaching "Light"
    await tester.pumpAndSettle();
    await tester.tap(find.text("Match the song's genre"));
    await tester.pumpAndSettle();
    expect(c.read(settingsProvider).lockedPalette, isNull);
  });

  testWidgets('about section states the license and privacy promise', (
    tester,
  ) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(find.text('Open-source licences'), 200);
    expect(find.text('No account. No ads. No tracking.'), findsOneWidget);
    expect(
      find.textContaining('NewPipe'),
      findsNothing,
      reason: 'library names only on the licences page',
    );
  });

  testWidgets('smooth transitions are on by default and can be switched off', (
    tester,
  ) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    final c = tester.container();
    expect(c.read(settingsProvider).smoothTransitions, isTrue);
    await tester.tap(find.text('Smooth transitions'));
    await tester.pumpAndSettle();
    expect(c.read(settingsProvider).smoothTransitions, isFalse);
  });

  testWidgets('earbud wake-up is on by default and can be switched off', (
    tester,
  ) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    final c = tester.container();
    expect(c.read(settingsProvider).earbudWake, isTrue);
    await tester.tap(find.text('Earbud wake-up'));
    await tester.pumpAndSettle();
    expect(c.read(settingsProvider).earbudWake, isFalse);
  });

  testWidgets('credits name the team and MisMatch', (tester) async {
    await pumpTestApp(tester);
    await openSettings(tester);
    await tester.scrollUntilVisible(
      find.text('R. M.'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    for (final name in ['S. S.', 'A. T.', 'R. M.']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Created and maintained by'), findsOneWidget);
    expect(find.text('MisMatch'), findsOneWidget);
  });
}
