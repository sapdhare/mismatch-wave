@Tags(['live'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/stream_selector.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';

void main() {
  final yt = YouTubeSource();
  tearDownAll(yt.close);

  test('search → audio candidates → the URL really serves audio', () async {
    final results = await yt.search('Daft Punk Get Lucky');
    expect(results, isNotEmpty);
    final first = results.first;
    expect(first.source, SourceId.youtube);
    expect(first.duration, isNotNull);
    final audio = await yt.audioCandidates(first);
    // Audio-only streams when YouTube serves them; otherwise the combined 360p stream (audio inside an mp4).
    expect(audio, isNotEmpty);
    final m4a = audio.firstWhere((a) => a.codec == AudioCodec.aac);
    expect(m4a.expiresAt, isNotNull);
    final r = await http.get(m4a.url, headers: {'Range': 'bytes=0-1023'});
    expect(r.statusCode, 206);
    expect(
      r.headers['content-type'],
      anyOf(startsWith('audio/'), startsWith('video/mp4')),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('trending returns the global chart', () async {
    expect((await yt.trending()).length, greaterThan(20));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('related returns a mix without the seed', () async {
    final seed = (await yt.search('Daft Punk Get Lucky')).first;
    final rel = await yt.related(seed);
    expect(rel, isNotEmpty);
    expect(rel.any((t) => t.id == seed.id), isFalse);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('an unavailable video maps to SourceErrorKind.unavailable', () async {
    const gone = Track(
      source: SourceId.youtube,
      id: 'aaaaaaaaaaa',
      title: 'x',
      artist: 'y',
      url: 'u',
    );
    await expectLater(
      yt.audioCandidates(gone),
      throwsA(
        isA<SourceException>().having(
          (e) => e.kind,
          'kind',
          SourceErrorKind.unavailable,
        ),
      ),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));

  // YouTube randomly answers 403 for the audio-only link of one client or the other (seen on device: 4 of 17 songs).
  // Whatever the source hands to the player must actually serve bytes.
  test('the chosen audio URL serves bytes even when a client gets 403 (regression: songs skipped on device)', () async {
    const ids = [
      'tZnNLoPKriU',
      'ZdFIOTWP4Og',
      'sTmgaP2gYsk',
      'H0v7G8aQDE0',
      'vEe-UgJvUHE',
      'CCHdMIEGaaM',
    ];
    for (final id in ids) {
      final t = Track(
        source: SourceId.youtube,
        id: id,
        title: 't',
        artist: 'a',
        url: 'https://www.youtube.com/watch?v=$id',
      );
      final pick = StreamSelector.forPlayback(
        await yt.audioCandidates(t),
        AudioQuality.best,
      );
      expect(pick, isNotNull, reason: id);
      // Ask the way the player does: open-ended range. (A 2-byte range is answered 206 even for links that 403 the player.)
      final client = http.Client();
      final res = await client.send(
        http.Request('GET', pick!.url)..headers['Range'] = 'bytes=0-',
      );
      unawaited(res.stream.listen((_) {}).cancel());
      client.close();
      expect(
        res.statusCode,
        anyOf(200, 206),
        reason: '$id -> ${pick.codec.name} ${pick.bitrateKbps}k',
      );
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
