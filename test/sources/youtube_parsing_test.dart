import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/sources/youtube/youtube_parsing.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  test('parseClock handles m:ss, h:mm:ss and junk', () {
    expect(parseClock('4:08'), const Duration(minutes: 4, seconds: 8));
    expect(
      parseClock('1:02:03'),
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
    expect(parseClock('LIVE'), isNull);
    expect(parseClock(null), isNull);
    expect(parseClock(''), isNull);
  });

  test('youtubeTrack builds id, url and hq thumbnail', () {
    final t = youtubeTrack(
      id: 'CCHdMIEGaaM',
      title: 'Get Lucky',
      author: 'Daft Punk',
      duration: const Duration(seconds: 248),
    );
    expect(t.source, SourceId.youtube);
    expect(t.url, 'https://www.youtube.com/watch?v=CCHdMIEGaaM');
    expect(t.artworkUrl, 'https://i.ytimg.com/vi/CCHdMIEGaaM/hqdefault.jpg');
    expect(t.key, 'youtube:CCHdMIEGaaM');
  });

  test('extractInitialData finds ytInitialData JSON in a page', () {
    const html = '<script>var ytInitialData = {"a":{"b":1}};</script><p>x</p>';
    expect(extractInitialData(html), {
      'a': {'b': 1},
    });
    expect(extractInitialData('<html></html>'), isNull);
  });

  test('tracksFromLockups reads the 2026 playlist lockup format', () {
    final data = {
      'contents': [
        {
          'lockupViewModel': {
            'rendererContext': {
              'commandContext': {
                'onTap': {
                  'innertubeCommand': {
                    'watchEndpoint': {'videoId': 'fcnDmrtj6Sk'},
                  },
                },
              },
            },
            'metadata': {
              'lockupMetadataViewModel': {
                'title': {
                  'content': 'Shakira, Burna Boy - Dai Dai (Official Video)',
                },
                'metadata': {
                  'contentMetadataViewModel': {
                    'metadataRows': [
                      {
                        'metadataParts': [
                          {
                            'text': {'content': 'Shakira'},
                          },
                        ],
                      },
                    ],
                  },
                },
              },
            },
            'contentImage': {
              'thumbnailViewModel': {
                'overlays': [
                  {
                    'thumbnailBottomOverlayViewModel': {
                      'badges': [
                        {
                          'thumbnailBadgeViewModel': {'text': '4:01'},
                        },
                      ],
                    },
                  },
                ],
              },
            },
          },
        },
        {
          'lockupViewModel': {'noVideoId': true},
        },
      ],
    };
    final t = tracksFromLockups(data);
    expect(t, hasLength(1));
    expect(t.single.id, 'fcnDmrtj6Sk');
    expect(t.single.artist, 'Shakira');
    expect(t.single.duration, const Duration(minutes: 4, seconds: 1));
  });

  test('tracksFromMix drops the seed video', () {
    Map item(String id, String title) => {
      'playlistPanelVideoRenderer': {
        'videoId': id,
        'title': {'simpleText': title},
        'shortBylineText': {
          'runs': [
            {'text': 'Artist $id'},
          ],
        },
        'lengthText': {'simpleText': '3:00'},
      },
    };
    final resp = {
      'contents': {
        'twoColumnWatchNextResults': {
          'playlist': {
            'playlist': {
              'contents': [
                item('seed', 'Seed'),
                item('a', 'A'),
                item('b', 'B'),
              ],
            },
          },
        },
      },
    };
    final t = tracksFromMix(resp, seedId: 'seed');
    expect(t.map((e) => e.id), ['a', 'b']);
    expect(t.first.artist, 'Artist a');
    expect(tracksFromMix(<String, dynamic>{}, seedId: 'x'), isEmpty);
  });

  test('tracksFromSearch keeps songs, skips live streams (the shape that crashes the library) and non-videos', () {
    Map video(String id, String title, {String? length, bool live = false}) => {
      'videoRenderer': {
        'videoId': id,
        'title': {
          'runs': [
            {'text': title},
          ],
        },
        'ownerText': {
          'runs': [
            {'text': 'Owner $id'},
          ],
        },
        'lengthText': ?(length == null ? null : {'simpleText': length}),
        'viewCountText': live
            ? {
                'runs': [
                  {'text': '12,345'},
                  {'text': ' watching'},
                ],
              }
            : {'simpleText': '1,000 views'},
      },
    };
    final resp = {
      'contents': {
        'twoColumnSearchResultsRenderer': {
          'primaryContents': {
            'sectionListRenderer': {
              'contents': [
                {
                  'itemSectionRenderer': {
                    'contents': [
                      video('song1', 'Kesariya', length: '4:28'),
                      video('live1', 'lofi hip hop radio', live: true),
                      {
                        'channelRenderer': {'channelId': 'c'},
                      },
                      video('song2', 'Tum Hi Ho', length: '1:02:03'),
                      {
                        'videoRenderer': {'title': 'broken, no id'},
                      },
                    ],
                  },
                },
              ],
            },
          },
        },
      },
    };
    final t = tracksFromSearch(resp);
    expect(t.map((e) => e.id), ['song1', 'song2']);
    expect(t.first.title, 'Kesariya');
    expect(t.first.artist, 'Owner song1');
    expect(t.first.duration, const Duration(minutes: 4, seconds: 28));
    expect(t.first.views, 1000, reason: 'plays, for sorting by popularity');
    expect(tracksFromSearch(<String, dynamic>{}), isEmpty);
    expect(tracksFromSearch('junk'), isEmpty);
  });

  test(
    'mapYoutubeError sorts failures into unavailable / network / extractor',
    () {
      expect(
        mapYoutubeError(VideoUnavailableException('gone')).kind,
        SourceErrorKind.unavailable,
      );
      expect(
        mapYoutubeError(TimeoutException('t')).kind,
        SourceErrorKind.network,
      );
      expect(
        mapYoutubeError(const SocketException('no route')).kind,
        SourceErrorKind.network,
      );
      expect(
        mapYoutubeError(YoutubeExplodeException('403')).kind,
        SourceErrorKind.network,
      );
      expect(
        mapYoutubeError(const FormatException('Streamed')).kind,
        SourceErrorKind.extractor,
      );
    },
  );

  test(
    'parseSuggestions reads YouTube search suggestions and survives junk',
    () {
      expect(parseSuggestions('["kes",["kesariya","kesariya lofi"],[],{}]'), [
        'kesariya',
        'kesariya lofi',
      ]);
      expect(parseSuggestions('junk'), isEmpty);
      expect(parseSuggestions('{}'), isEmpty);
      expect(parseSuggestions('["kes",[1,"ok"]]'), ['ok']);
    },
  );

  test('searchContinuation finds the next-page token (first page and later pages), or null', () {
    final first = {
      'contents': {
        'sectionListRenderer': {
          'contents': [
            {
              'itemSectionRenderer': {'contents': []},
            },
            {
              'continuationItemRenderer': {
                'continuationEndpoint': {
                  'continuationCommand': {'token': 'PAGE2'},
                },
              },
            },
          ],
        },
      },
    };
    final later = {
      'onResponseReceivedCommands': [
        {
          'appendContinuationItemsAction': {
            'continuationItems': [
              {
                'continuationItemRenderer': {
                  'continuationEndpoint': {
                    'continuationCommand': {'token': 'PAGE3'},
                  },
                },
              },
            ],
          },
        },
      ],
    };
    expect(searchContinuation(first), 'PAGE2');
    expect(searchContinuation(later), 'PAGE3');
    expect(searchContinuation({'contents': {}}), isNull);
  });

  test('addPlaylistWindow merges overlapping watch-panel windows into one ordered list', () {
    Track t(String id) => youtubeTrack(id: id, title: id, author: 'a');
    final into = <String, (int, Track)>{};
    expect(addPlaylistWindow(into, 0, [t('a'), t('b'), t('c')]), 3);
    expect(
      addPlaylistWindow(into, 1, [t('b'), t('c'), t('d'), t('e')]),
      2,
      reason: 'only d and e are new',
    );
    expect(addPlaylistWindow(into, 2, [t('c'), t('d')]), 0);
    expect(playlistInOrder(into).map((t) => t.id), ['a', 'b', 'c', 'd', 'e']);
  });
}
