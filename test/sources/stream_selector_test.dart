import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/stream_selector.dart';

AudioCandidate a(AudioCodec c, int kbps, {bool hls = false}) => AudioCandidate(
  url: Uri.parse('https://x/${c.name}$kbps$hls'),
  codec: c,
  bitrateKbps: kbps,
  isHls: hls,
);

void main() {
  final yt = [
    a(AudioCodec.aac, 48),
    a(AudioCodec.opus, 50),
    a(AudioCodec.opus, 70),
    a(AudioCodec.aac, 128),
    a(AudioCodec.opus, 160),
  ];

  test('best = highest bitrate', () {
    expect(StreamSelector.forPlayback(yt, AudioQuality.best), yt.last);
  });

  test('best ties prefer opus over aac over mp3', () {
    final c = [
      a(AudioCodec.mp3, 128),
      a(AudioCodec.aac, 128),
      a(AudioCodec.opus, 128),
    ];
    expect(
      StreamSelector.forPlayback(c, AudioQuality.best)!.codec,
      AudioCodec.opus,
    );
  });

  test('data saver = lowest bitrate that is at least 64 kbps', () {
    expect(
      StreamSelector.forPlayback(yt, AudioQuality.dataSaver)!.bitrateKbps,
      70,
    );
  });

  test('data saver falls back to the highest when all are below 64', () {
    final low = [a(AudioCodec.aac, 32), a(AudioCodec.opus, 48)];
    expect(
      StreamSelector.forPlayback(low, AudioQuality.dataSaver)!.bitrateKbps,
      48,
    );
  });

  test('HLS is allowed for playback', () {
    final sc = [a(AudioCodec.aac, 160, hls: true), a(AudioCodec.mp3, 128)];
    expect(StreamSelector.forPlayback(sc, AudioQuality.best)!.isHls, isTrue);
  });

  test('download never picks opus/webm and prefers progressive over HLS', () {
    expect(
      StreamSelector.forDownload(yt, AudioQuality.best)!.codec,
      AudioCodec.aac,
    );
    expect(StreamSelector.forDownload(yt, AudioQuality.best)!.bitrateKbps, 128);
    final sc = [a(AudioCodec.aac, 160, hls: true), a(AudioCodec.mp3, 128)];
    expect(
      StreamSelector.forDownload(sc, AudioQuality.best)!.codec,
      AudioCodec.mp3,
    );
    final hlsOnly = [
      a(AudioCodec.aac, 160, hls: true),
      a(AudioCodec.opus, 64, hls: true),
    ];
    expect(
      StreamSelector.forDownload(hlsOnly, AudioQuality.best)!.codec,
      AudioCodec.aac,
    );
    expect(
      StreamSelector.forDownload([a(AudioCodec.opus, 160)], AudioQuality.best),
      isNull,
    );
  });

  test('empty input gives null', () {
    expect(StreamSelector.forPlayback(const [], AudioQuality.best), isNull);
  });
}
