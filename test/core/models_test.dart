import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';

void main() {
  const sc = Track(
    source: SourceId.soundcloud,
    id: 'https://soundcloud.com/artist/song',
    title: 'Song',
    artist: 'Artist',
    url: 'https://soundcloud.com/artist/song',
    artworkUrl: 'https://i1.sndcdn.com/a.jpg',
    duration: Duration(seconds: 200),
    genre: 'Lo-fi',
    tags: ['chill', 'study'],
  );

  test('key combines source and id', () {
    expect(sc.key, 'soundcloud:https://soundcloud.com/artist/song');
  });

  test('json round-trip keeps every field', () {
    final back = Track.fromJson(sc.toJson());
    expect(back, sc);
    expect(back.title, 'Song');
    expect(back.artist, 'Artist');
    expect(back.artworkUrl, sc.artworkUrl);
    expect(back.duration, const Duration(seconds: 200));
    expect(back.genre, 'Lo-fi');
    expect(back.tags, ['chill', 'study']);
    expect(back.localPath, isNull);
  });

  test('json round-trip tolerates missing optional fields', () {
    final back = Track.fromJson({
      'source': 'youtube',
      'id': 'dQw4w9WgXcQ',
      'title': 't',
      'artist': 'a',
      'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    });
    expect(back.duration, isNull);
    expect(back.tags, isEmpty);
  });

  test('equality is by key only', () {
    expect(sc.copyWith(localPath: '/x.m4a'), sc);
    expect(sc.copyWith(localPath: '/x.m4a').localPath, '/x.m4a');
  });

  test('unavailable errors do not count against source health', () {
    expect(
      const SourceException(
        SourceId.youtube,
        SourceErrorKind.unavailable,
        'gone',
      ).countsAgainstHealth,
      isFalse,
    );
    expect(
      const SourceException(
        SourceId.youtube,
        SourceErrorKind.network,
        'x',
      ).countsAgainstHealth,
      isTrue,
    );
    expect(
      const SourceException(
        SourceId.youtube,
        SourceErrorKind.extractor,
        'x',
      ).countsAgainstHealth,
      isTrue,
    );
  });

  test('expiryFromUrl reads the YouTube expire parameter (epoch seconds)', () {
    final u = Uri.parse(
      'https://rr1---sn.googlevideo.com/videoplayback?expire=1790000000&itag=251',
    );
    expect(
      AudioCandidate.expiryFromUrl(u),
      DateTime.fromMillisecondsSinceEpoch(1790000000 * 1000, isUtc: true),
    );
    expect(
      AudioCandidate.expiryFromUrl(
        Uri.parse('https://cf-media.sndcdn.com/a.mp3'),
      ),
      isNull,
    );
  });

  test('file extension follows codec', () {
    AudioCandidate c(AudioCodec k) =>
        AudioCandidate(url: Uri.parse('https://x'), codec: k, bitrateKbps: 128);
    expect(c(AudioCodec.aac).fileExtension, 'm4a');
    expect(c(AudioCodec.mp3).fileExtension, 'mp3');
    expect(c(AudioCodec.opus).fileExtension, 'webm');
  });
}
