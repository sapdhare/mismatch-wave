@Tags(['live'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/sources/youtube/youtube_source.dart';

// Regression: the youtube_explode search parser crashes on live streams, so these used to fail with
// "NoSuchMethodError ... getT". YouTube searches for them always include a live stream.
void main() {
  for (final q in ['lofi', 'lofi chill', 'lofi hip hop radio']) {
    test(
      'YouTube search "$q" returns songs (live streams are skipped, not fatal)',
      () async {
        final s = YouTubeSource();
        try {
          final r = await s.search(q);
          expect(r, isNotEmpty);
          expect(
            r.every((t) => t.duration != null),
            isTrue,
            reason: 'live streams have no length and must be skipped',
          );
        } finally {
          s.close();
        }
      },
    );
  }
}
