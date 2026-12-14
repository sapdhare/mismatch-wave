import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/app/crash_guard.dart';

void main() {
  test(
    'an uncaught background error is swallowed instead of crashing the app',
    () {
      final before = (
        PlatformDispatcher.instance.onError,
        FlutterError.onError,
        ErrorWidget.builder,
      );
      addTearDown(() {
        PlatformDispatcher.instance.onError = before.$1;
        FlutterError.onError = before.$2;
        ErrorWidget.builder = before.$3;
      });
      installCrashGuards();
      expect(
        PlatformDispatcher.instance.onError!(
          Exception('boom'),
          StackTrace.empty,
        ),
        isTrue,
      );
      FlutterError.onError!(
        FlutterErrorDetails(exception: Exception('layout')),
      );
      expect(
        ErrorWidget.builder(FlutterErrorDetails(exception: Exception('build'))),
        isA<SizedBox>(),
      );
    },
  );

  testWidgets('a failed start shows a message and a Try again button', (
    tester,
  ) async {
    var retried = 0;
    await tester.pumpWidget(StartupErrorApp(onRetry: () => retried++));
    expect(find.textContaining("Couldn't start"), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(retried, 1);
  });
}
