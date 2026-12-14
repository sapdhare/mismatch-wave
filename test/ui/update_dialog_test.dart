import 'dart:ffi' show Abi;

import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/providers.dart';
import 'package:mismatch_wave/update/update_check.dart';

import '../fakes/test_app.dart';

void main() {
  const update = AppUpdate(version: '1.0.2', notes: 'Faster start');

  testWidgets('a newer version is offered at start; Later closes the popup', (tester) async {
    await pumpTestApp(tester, extra: [updateCheckProvider.overrideWithValue(() async => update)]);
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('1.0.2'), findsOneWidget);
    expect(find.textContaining('Faster start'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('Download opens the APK link and closes the popup', (tester) async {
    final opened = <Uri>[];
    await pumpTestApp(
      tester,
      extra: [
        updateCheckProvider.overrideWithValue(() async => update),
        openUrlProvider.overrideWithValue((u) async => opened.add(u)),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(opened, [downloadFor(Abi.current())]);
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('no newer version, no popup', (tester) async {
    await pumpTestApp(tester, extra: [updateCheckProvider.overrideWithValue(() async => null)]);
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
  });
}
