import '../core/models.dart';

/// Spec section 4 step 2 and section 6 (download formats).
abstract final class StreamSelector {
  static const _codecRank = {
    AudioCodec.opus: 3,
    AudioCodec.aac: 2,
    AudioCodec.mp3: 1,
    AudioCodec.other: 0,
  };

  static AudioCandidate? _pick(List<AudioCandidate> c, AudioQuality q) {
    if (c.isEmpty) return null;
    int byCodec(AudioCandidate x, AudioCandidate y) =>
        _codecRank[y.codec]!.compareTo(_codecRank[x.codec]!);
    final desc = [...c]
      ..sort((x, y) {
        final b = y.bitrateKbps.compareTo(x.bitrateKbps);
        return b != 0 ? b : byCodec(x, y);
      });
    if (q == AudioQuality.best) return desc.first;
    final ok = desc.where((x) => x.bitrateKbps >= 64).toList();
    if (ok.isEmpty) return desc.first;
    final lowest = ok.last.bitrateKbps;
    return (ok.where((x) => x.bitrateKbps == lowest).toList()..sort(byCodec))
        .first;
  }

  static AudioCandidate? forPlayback(List<AudioCandidate> c, AudioQuality q) =>
      _pick(c, q);

  /// Only AAC/MP3 so tags can be embedded; progressive preferred over HLS.
  static AudioCandidate? forDownload(List<AudioCandidate> c, AudioQuality q) {
    final taggable = c
        .where((x) => x.codec == AudioCodec.aac || x.codec == AudioCodec.mp3)
        .toList();
    final progressive = taggable.where((x) => !x.isHls).toList();
    return _pick(progressive.isNotEmpty ? progressive : taggable, q);
  }
}
