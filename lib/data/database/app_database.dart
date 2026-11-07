import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';
part 'app_database.g.dart';

@DataClassName('WalkRecord')
class Walks extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  IntColumn get startedAtUtcMs => integer()();
  IntColumn get endedAtUtcMs => integer().nullable()();
  TextColumn get localStartDate => text()();
  TextColumn get timezoneId => text()();
  IntColumn get startOffsetMinutes => integer()();
  IntColumn get endOffsetMinutes => integer()();
  TextColumn get walkType => text()();
  TextColumn get placeName => text()();
  TextColumn get placeId => text().nullable().references(Places, #id)();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get status => text()();
  IntColumn get steps => integer().nullable()();
  BoolColumn get stepsPartial => boolean().withDefault(const Constant(false))();
  TextColumn get trackingToken => text().withDefault(const Constant(''))();
  BoolColumn get recordRoute => boolean().withDefault(const Constant(false))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get accumulatedMs => integer().withDefault(const Constant(0))();
  IntColumn get anchorMonoMs => integer()();
  IntColumn get checkpointWallMs => integer()();
  IntColumn get bootCount => integer()();
  TextColumn get timeQuality => text()();
  BoolColumn get finishDraft => boolean().withDefault(const Constant(false))();
  IntColumn get createdAtMs => integer()();
  IntColumn get updatedAtMs => integer()();
  IntColumn get deletedAtMs => integer().nullable()();
  TextColumn get deviceId => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  @override
  Set<Column> get primaryKey => {id};
  @override
  List<String> get customConstraints => [
    'CHECK(duration_ms >= 0)',
    "CHECK(status IN ('active','completed'))",
    "CHECK(walk_type IN ('morning','evening','other'))",
  ];
}

class WalkRoutes extends Table {
  TextColumn get walkId => text().references(Walks, #id)();
  TextColumn get pointsJson => text()();
  @override
  Set<Column> get primaryKey => {walkId};
}

@DataClassName('SettingRecord')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('PlaceRecord')
class Places extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get normalizedName => text().unique()();
  TextColumn get iconKey => text().withDefault(const Constant('pin'))();
  IntColumn get colorArgb =>
      integer().withDefault(const Constant(0xFF718C79))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
}

class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get walkId => text().references(Walks, #id)();
  TextColumn get operation => text()();
  TextColumn get payload => text()();
  IntColumn get createdAtMs => integer()();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

class Devices extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get createdAtMs => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

class SyncConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get walkId => text()();
  TextColumn get localPayload => text()();
  TextColumn get remotePayload => text()();
  IntColumn get createdAtMs => integer()();
  IntColumn get resolvedAtMs => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Walks,
    WalkRoutes,
    Places,
    AppSettings,
    SyncOutbox,
    Devices,
    SyncMetadata,
    SyncConflicts,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(String path)
    : super(
        NativeDatabase.createInBackground(
          File(path),
          setup: (db) {
            db.execute('PRAGMA journal_mode=WAL');
            db.execute('PRAGMA synchronous=FULL');
            db.execute('PRAGMA foreign_keys=ON');
            db.execute('PRAGMA busy_timeout=3000');
          },
        ),
      );
  AppDatabase.forTesting(super.executor);
  @override
  int get schemaVersion => 4;
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(
        "CREATE UNIQUE INDEX one_active_per_device ON walks(device_id) WHERE status='active' AND deleted_at_ms IS NULL",
      );
      await customStatement(
        'CREATE INDEX walks_local_date ON walks(local_start_date,started_at_utc_ms)',
      );
      await customStatement(
        'CREATE INDEX walks_status ON walks(status,finish_draft,deleted_at_ms)',
      );
      await customStatement(
        'CREATE INDEX outbox_walk ON sync_outbox(walk_id,created_at_ms)',
      );
    },
    onUpgrade: (m, from, to) async {
      if (from < 1 || from > 3 || to != 4) {
        throw StateError('Нет миграции базы $from → $to. Данные не изменены.');
      }
      await transaction(() async {
        if (from < 2) {
          await m.createTable(places);
          await m.addColumn(walks, walks.placeId);
          final rows = await customSelect(
            "SELECT DISTINCT place_name FROM walks WHERE trim(place_name)<>''",
          ).get();
          final ids = <String, String>{};
          for (final row in rows) {
            final oldName = row.read<String>('place_name'),
                name = oldName.trim(),
                normalized = name.toLowerCase();
            var id = ids[normalized];
            if (id == null) {
              id = const Uuid().v4();
              ids[normalized] = id;
              await customStatement(
                'INSERT INTO places(id,name,normalized_name) VALUES(?,?,?)',
                [id, name, normalized],
              );
            }
            await customStatement(
              'UPDATE walks SET place_id=? WHERE place_name=?',
              [id, oldName],
            );
          }
        }
        if (from < 3) {
          await m.addColumn(walks, walks.steps);
          await m.addColumn(walks, walks.stepsPartial);
          await m.addColumn(walks, walks.trackingToken);
          await customStatement(
            "UPDATE walks SET tracking_token=id WHERE status='active'",
          );
        }
        await m.addColumn(walks, walks.recordRoute);
        await m.createTable(walkRoutes);
      });
    },
  );
}
