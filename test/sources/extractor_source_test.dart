import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/extractor/extractor_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('mismatch_wave/extractor');
  final now = DateTime.utc(2026, 9, 26, 12);
  late ExtractorSource sc;
  late ExtractorSource bc;
  final calls = <MethodCall>[];
  Future<Object?> Function(MethodCall) handler = (_) async => null;

  setUp(() {
    calls.clear();
    sc = ExtractorSource(SourceId.soundcloud, clock: () => now);
    bc = ExtractorSource(SourceId.bandcamp, clock: () => now);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          calls.add(call);
          return handler(call);
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  final item = {
    'url': 'https://synthwavegoose.bandcamp.com/track/blade-runner-2049',
    'title': 'Blade Runner 2049',
    'artist': 'Synthwave Goose',
    'durationSec': -1,
    'artworkUrl': 'https://f4.bcbits.com/img/a1_10.jpg',
  };

  test('search sends the service name and maps tracks (unknown duration becomes null)', () async {
    handler = (_) async => [item];
    final r = await bc.search('synthwave');
    expect(calls.single.method, 'search');
    expect(calls.single.arguments, {
      'service': 'bandcamp',
      'query': 'synthwave',
    });
    expect(r.single.title, 'Blade Runner 2049');
    expect(r.single.source, SourceId.bandcamp);
    expect(r.single.id, item['url']);
    expect(r.single.duration, isNull);
  });

  test('platform error codes map to source error kinds', () async {
    for (final e in {
      'unavailable': SourceErrorKind.unavailable,
      'network': SourceErrorKind.network,
      'extractor_error': SourceErrorKind.extractor,
    }.entries) {
      handler = (_) async => throw PlatformException(code: e.key, message: 'm');
      await expectLater(
        sc.search('x'),
        throwsA(
          isA<SourceException>()
              .having((x) => x.kind, 'kind', e.value)
              .having((x) => x.source, 'source', SourceId.soundcloud),
        ),
      );
    }
  });

  Map<String, Object?> audio(
    String url,
    String format,
    int kbps,
    String delivery,
  ) => {
    'url': url,
    'isUrl': true,
    'format': format,
    'bitrate': kbps,
    'delivery': delivery,
  };

  test(
    'audio candidates: progressive wins over HLS, codecs and expiry are mapped',
    () async {
      handler = (_) async => {
        'audio': [
          audio('https://h/a.m3u8', 'm4a', 160, 'HLS'),
          audio('https://h/b.mp3', 'mp3', 128, 'PROGRESSIVE_HTTP'),
        ],
      };
      final c = await sc.audioCandidates(
        Track(
          source: SourceId.soundcloud,
          id: 'u',
          title: 't',
          artist: 'a',
          url: 'https://sc/u',
        ),
      );
      expect(c, hasLength(1));
      expect(c.single.codec, AudioCodec.mp3);
      expect(c.single.isHls, isFalse);
      expect(c.single.bitrateKbps, 128);
      expect(c.single.expiresAt, now.add(const Duration(minutes: 100)));
    },
  );

  test('audio candidates: HLS is kept when it is all there is; Bandcamp URLs live longer', () async {
    handler = (_) async => {
      'audio': [audio('https://h/a.m3u8', 'm4a', 160, 'HLS')],
    };
    final t = Track(
      source: SourceId.bandcamp,
      id: 'u',
      title: 't',
      artist: 'a',
      url: 'https://bc/u',
    );
    final c = await bc.audioCandidates(t);
    expect(c.single.isHls, isTrue);
    expect(c.single.codec, AudioCodec.aac);
    expect(c.single.expiresAt, now.add(const Duration(hours: 20)));
  });

}
