import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'db.g.dart';

@DataClassName('TrackRow')
class Tracks extends Table {
  TextColumn get id => text()();
  TextColumn get source => text()();
  TextColumn get title => text()();
  TextColumn get artist => text()();
  TextColumn get url => text()();
  TextColumn get artworkUrl => text().nullable()();
  IntColumn get durationMs => integer().nullable()();
  TextColumn get genre => text().nullable()();
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  TextColumn get localPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {id, source};
}

class Favorites extends Table {
  TextColumn get trackId => text()();
  TextColumn get trackSource => text()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {trackId, trackSource};
}

class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class PlaylistItems extends Table {
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  TextColumn get trackId => text()();
  TextColumn get trackSource => text()();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {playlistId, position};
}

@DataClassName('HistoryRow')
class History extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get trackId => text()();
  TextColumn get trackSource => text()();
  DateTimeColumn get playedAt => dateTime().withDefault(currentDateAndTime)();
}

class TrackAlternates extends Table {
  TextColumn get trackId => text()();
  TextColumn get trackSource => text()();
  TextColumn get altId => text()();
  TextColumn get altSource => text()();
  RealColumn get score => real()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {trackId, trackSource, altId, altSource};
}

@DriftDatabase(
  tables: [
    Tracks,
    Favorites,
    Playlists,
    PlaylistItems,
    History,
    TrackAlternates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e])
    : super(e ?? driftDatabase(name: 'mismatch_wave'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    beforeOpen: (_) async => customStatement(
      'PRAGMA foreign_keys = ON',
    ), // needed for the playlist cascade
  );
}
