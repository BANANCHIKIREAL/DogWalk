import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dogwalk/data/database/app_database.dart';

import 'migration_v2_test.dart' show v1;

void main() {
  test('shipped v2 → v3 preserves place decoration, defaults, history and pending draft', () async {
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (d) {
          d.execute(v1);
          d.execute("""
CREATE TABLE places(id TEXT NOT NULL PRIMARY KEY,name TEXT NOT NULL,normalized_name TEXT NOT NULL UNIQUE,icon_key TEXT NOT NULL DEFAULT 'pin',color_argb INTEGER NOT NULL DEFAULT 4285631609,archived INTEGER NOT NULL DEFAULT 0);
ALTER TABLE walks ADD COLUMN place_id TEXT REFERENCES places(id);
INSERT INTO places VALUES('saved-place','Парк','парк','park',4283792813,0);
UPDATE walks SET place_id='saved-place',finish_draft=1;
INSERT INTO app_settings VALUES('default_place_id','saved-place');
PRAGMA user_version=2;
""");
          d.execute('PRAGMA foreign_keys=ON');
        },
      ),
    );
    addTearDown(db.close);
    final walk = (await db.customSelect('SELECT * FROM walks').get()).single;
    expect(walk.read<int>('duration_ms'), 60000);
    expect(walk.read<int>('finish_draft'), 1);
    expect(walk.read<String>('place_id'), 'saved-place');
    expect(walk.data['steps'], isNull);
    expect(walk.read<int>('steps_partial'), 0);
    final place = (await db.customSelect('SELECT * FROM places').get()).single;
    expect(place.read<String>('icon_key'), 'park');
    expect(place.read<int>('color_argb'), 4283792813);
    expect(
      (await db
              .customSelect(
                "SELECT value FROM app_settings WHERE key='default_place_id'",
              )
              .get())
          .single
          .read<String>('value'),
      'saved-place',
    );
    expect(
      (await db.customSelect('SELECT payload FROM sync_outbox').get()).single
          .read<String>('payload'),
      'original-payload',
    );
    expect(
      (await db.customSelect('PRAGMA integrity_check').get())
          .single
          .data
          .values
          .single,
      'ok',
    );
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });
}
