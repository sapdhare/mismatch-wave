import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mismatch_wave/update/update_check.dart';

void main() {
  const body = '{"build": 3, "version": "1.0.2", "notes": "Faster start"}';

  test('a newer build is offered, with its notes', () {
    final u = updateIn(body, current: 2)!;
    expect(u.version, '1.0.2');
    expect(u.notes, 'Faster start');
  });

  test('the same or an older build is not offered', () {
    expect(updateIn(body, current: 3), isNull);
    expect(updateIn(body, current: 4), isNull);
  });

  test('a missing, broken or odd file is not an update', () {
    for (final b in ['', '404: Not Found', '[]', '{}', '{"build": "9", "version": "9"}', '{"build": 9}']) {
      expect(updateIn(b, current: 2), isNull, reason: b);
    }
  });

  test('very long notes are cut so the popup stays readable', () {
    final long = jsonEncode({'build': 9, 'version': '9', 'notes': 'x' * 2000});
    expect(updateIn(long, current: 2)!.notes.length, 300);
  });

  test('each kind of phone gets the APK it can install', () {
    expect(downloadFor(Abi.androidArm).path, endsWith('MisMatch-Wave-32bit-phones-armeabi-v7a.apk'));
    expect(downloadFor(Abi.androidArm64).path, endsWith('MisMatch-Wave-64bit-phones-arm64-v8a.apk'));
    expect(downloadFor(Abi.androidArm64).host, 'github.com');
  });

  test('a check that cannot reach GitHub stays silent', () async {
    expect(await checkForUpdate(client: MockClient((_) async => http.Response('gone', 404))), isNull);
    expect(await checkForUpdate(client: MockClient((_) async => throw const SocketException('offline'))), isNull);
    final found = await checkForUpdate(
      client: MockClient((_) async => http.Response('{"build": 999, "version": "9.9.9"}', 200)),
    );
    expect(found?.version, '9.9.9');
  });

  test('the app, pubspec.yaml and version.json name the same release', () {
    final pub = RegExp(r'^version: (\S+)\+(\d+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!;
    final published = jsonDecode(File('version.json').readAsStringSync()) as Map;
    expect(appBuild, int.parse(pub.group(2)!));
    expect(published['build'], appBuild);
    expect(published['version'], pub.group(1));
  });
}
