import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the notification icon is kept in release builds (without it the app crashes when a song starts)', () {
    final icon = RegExp(r"androidNotificationIcon: 'drawable/(\w+)'").firstMatch(File('lib/bootstrap.dart').readAsStringSync())!.group(1)!;
    expect(File('android/app/src/main/res/raw/keep.xml').readAsStringSync(), contains('@drawable/$icon'));
    for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(File('android/app/src/main/res/drawable-$d/$icon.png').existsSync(), isTrue, reason: d);
    }
  });
}
