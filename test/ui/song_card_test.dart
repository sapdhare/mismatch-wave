import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mismatch_wave/core/models.dart';
import 'package:mismatch_wave/ui/home_widgets.dart';

void main() {
  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('a song card fits its row at text scale $scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => SizedBox(
                height: shelfRowHeight(c),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    SongCard(
                      Track(
                        source: SourceId.youtube,
                        id: 'a',
                        title: 'A fairly long song title that needs two lines',
                        artist: 'An Artist',
                        url: 'u',
                      ),
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
