import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/youtube/youtube_parsing.dart';

AudioCandidate c(String url, {int kbps = 150}) => AudioCandidate(
  url: Uri.parse(url),
  codec: AudioCodec.opus,
  bitrateKbps: kbps,
);

void main() {
  final calls = <String>[];
  // Only URLs on host "ok" serve bytes; everything else answers 403.
  Future<bool> serves(Uri u) async {
    calls.add('probe ${u.host}');
    return u.host == 'ok';
  }

  setUp(calls.clear);

  test('uses the first source of links when its best URL serves, and does not ask the others', () async {
    final r = await firstServable([
      () async {
        calls.add('load 1');
        return [c('https://ok/a')];
      },
      () async {
        calls.add('load 2');
        return [c('https://ok/b')];
      },
    ], serves);
    expect(r.single.url.path, '/a');
    expect(calls, ['load 1', 'probe ok']);
  });

  test('a 403 on the first source moves on to the next (the songs that used to be skipped)', () async {
    final r = await firstServable([
      () async => [c('https://blocked/a')],
      () async => [c('https://ok/b')],
    ], serves);
    expect(r.single.url.path, '/b');
  });

  test('a source that throws or offers nothing is skipped', () async {
    final r = await firstServable([
      () async => throw Exception('manifest failed'),
      () async => <AudioCandidate>[],
      () async => [c('https://ok/c')],
    ], serves);
    expect(r.single.url.path, '/c');
  });

  test(
    'only the best stream of a list is probed (the one the player will pick)',
    () async {
      await firstServable([
        () async => [
          c('https://blocked/low', kbps: 50),
          c('https://ok/high', kbps: 160),
        ],
      ], serves).then((_) {}, onError: (_) {});
      expect(calls, [
        'probe ok',
      ], reason: 'the 160 kbps URL is the one that gets played');
    },
  );

  test('nothing serves: the error of the first failed source is rethrown so the caller can classify it', () async {
    await expectLater(
      firstServable([
        () async => throw const FormatException('first'),
        () async => [c('https://blocked/x')],
      ], serves),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', 'first'),
      ),
    );
  });

  test('nothing serves and nothing threw: a clear error', () async {
    await expectLater(
      firstServable([
        () async => [c('https://blocked/x')],
      ], serves),
      throwsA(isA<StateError>()),
    );
  });
}
