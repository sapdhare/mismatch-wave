import 'dart:convert';
import 'dart:ffi' show Abi;

import 'package:http/http.dart' as http;

/// This app's build number: the part after + in pubspec.yaml. A test keeps both and version.json together.
const appBuild = 2;

const _repo = 'https://github.com/sapdhare/mismatch-wave';
final _versionFile = Uri.parse('https://raw.githubusercontent.com/sapdhare/mismatch-wave/main/version.json');

class AppUpdate {
  const AppUpdate({required this.version, this.notes = ''});
  final String version;
  final String notes;
}

/// The update that [body] (version.json) announces, or null. Anything unreadable means "no update".
AppUpdate? updateIn(String body, {int current = appBuild}) {
  try {
    final j = jsonDecode(body);
    if (j case {'build': final int build, 'version': final String version} when build > current) {
      final notes = j['notes'] is String ? j['notes'] as String : '';
      return AppUpdate(version: version, notes: notes.length > 300 ? notes.substring(0, 300) : notes);
    }
  } catch (_) {
    // not our file
  }
  return null;
}

/// The APK this phone can install. Fixed to our own repository, so the version file cannot point anywhere else;
/// Android also refuses an update that is not signed with our key.
Uri downloadFor(Abi abi) => Uri.parse(
  '$_repo/raw/main/apk/MisMatch-Wave-'
  '${abi == Abi.androidArm ? '32bit-phones-armeabi-v7a' : '64bit-phones-arm64-v8a'}.apk',
);

Future<AppUpdate?> checkForUpdate({http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c.get(_versionFile).timeout(const Duration(seconds: 8));
    return r.statusCode == 200 ? updateIn(r.body) : null;
  } catch (_) {
    return null; // offline or GitHub down: asked again at the next start
  } finally {
    if (client == null) c.close();
  }
}
