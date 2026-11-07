import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dogwalk/data/database/app_database.dart';

// Independent SQL fixture matching the shipped v1 schema, not v2-generated SQL.
const v1 = '''
CREATE TABLE walks(id TEXT PRIMARY KEY,user_id TEXT,started_at_utc_ms INTEGER NOT NULL,ended_at_utc_ms INTEGER,local_start_date TEXT NOT NULL,timezone_id TEXT NOT NULL,start_offset_minutes INTEGER NOT NULL,end_offset_minutes INTEGER NOT NULL,walk_type TEXT NOT NULL,place_name TEXT NOT NULL,notes TEXT NOT NULL DEFAULT '',status TEXT NOT NULL,duration_ms INTEGER NOT NULL DEFAULT 0,accumulated_ms INTEGER NOT NULL DEFAULT 0,anchor_mono_ms INTEGER NOT NULL,checkpoint_wall_ms INTEGER NOT NULL,boot_count INTEGER NOT NULL,time_quality TEXT NOT NULL,finish_draft INTEGER NOT NULL DEFAULT 0,created_at_ms INTEGER NOT NULL,updated_at_ms INTEGER NOT NULL,deleted_at_ms INTEGER,device_id TEXT NOT NULL,version INTEGER NOT NULL DEFAULT 1,sync_status TEXT NOT NULL DEFAULT 'pending');
CREATE TABLE app_settings(key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE devices(id TEXT PRIMARY KEY,name TEXT NOT NULL,created_at_ms INTEGER NOT NULL);
CREATE TABLE sync_outbox(id TEXT PRIMARY KEY,walk_id TEXT NOT NULL REFERENCES walks(id),operation TEXT NOT NULL,payload TEXT NOT NULL,created_at_ms INTEGER NOT NULL,attempt_count INTEGER NOT NULL DEFAULT 0);
CREATE TABLE sync_metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE sync_conflicts(id TEXT PRIMARY KEY,walk_id TEXT NOT NULL,local_payload TEXT NOT NULL,remote_payload TEXT NOT NULL,created_at_ms INTEGER NOT NULL,resolved_at_ms INTEGER);
CREATE UNIQUE INDEX one_active_per_device ON walks(device_id) WHERE status='active' AND deleted_at_ms IS NULL;
INSERT INTO walks VALUES('old-walk',NULL,1000,61000,'2026-11-06','Europe/Minsk',180,180,'other','Парк','Сохранить комментарий','completed',60000,60000,100,1000,92,'precise',0,1000,61000,NULL,'phone',7,'pending');
INSERT INTO sync_outbox VALUES('queued','old-walk','upsert','original-payload',61000,0);
INSERT INTO app_settings VALUES('theme','dark');
PRAGMA user_version=1;
''';
void main() {
  test(
    'v1 → v4 preserves history, outbox/settings and adds linked places',
    () async {
      final db = AppDatabase.forTesting(
        NativeDatabase.memory(
          setup: (d) {
            d.execute(v1);
            d.execute('PRAGMA foreign_keys=ON');
          },
        ),
      );
      try {
        final walk =
            (await db.customSelect('SELECT * FROM walks').get()).single;
        expect(walk.read<int>('duration_ms'), 60000);
        expect(walk.read<int>('version'), 7);
        expect(walk.read<String>('notes'), 'Сохранить комментарий');
        final place =
            (await db.customSelect('SELECT * FROM places').get()).single;
        expect(place.read<String>('name'), 'Парк');
        expect(walk.read<String>('place_id'), place.read<String>('id'));
        expect(
          (await db.customSelect('SELECT payload FROM sync_outbox').get())
              .single
              .read<String>('payload'),
          'original-payload',
        );
        expect(
          (await db
                  .customSelect(
                    "SELECT value FROM app_settings WHERE key='theme'",
                  )
                  .get())
              .single
              .read<String>('value'),
          'dark',
        );
        expect(
          (await db.customSelect('PRAGMA integrity_check').get())
              .single
              .data
              .values
              .single,
          'ok',
        );
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(
          (await db.customSelect('PRAGMA user_version').get())
              .single
              .data
              .values
              .single,
          4,
        );
      } finally {
        await db.close();
      }
    },
  );
}
