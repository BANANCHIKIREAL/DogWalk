import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/services/walk_achievements.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_test.dart' show FakeClock, editOf;

void main() {
  test(
    'medals wait for save, retry after denial and survive edits and deletion',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final clock = FakeClock();
      final delivered = <String>[];
      var allowed = false;
      final repo = WalkRepository(
        db,
        clock,
        onAchievement: (medal) async {
          if (!allowed) return false;
          delivered.add(medal.id);
          return true;
        },
      );
      await repo.initialize();
      await repo.start('Парк', 'other');
      clock.advance(30 * 60000);
      final draft = await repo.stop();
      expect(
        (await repo.settings()).keys.where(
          (key) => key.startsWith('achievement.'),
        ),
        isEmpty,
      );
      await repo.save(editOf(draft), id: draft.id);
      expect((await repo.settings())['achievement.first'], 'pending');
      expect((await repo.settings())['achievement.half_hour'], 'pending');
      expect(delivered, isEmpty);

      allowed = true;
      await Future.wait([
        repo.deliverAchievements(),
        repo.deliverAchievements(),
      ]);
      expect(delivered, ['first', 'half_hour']);
      await repo.save(editOf(draft), id: draft.id);
      await repo.delete(draft.id);
      await repo.initialize();
      await repo.deliverAchievements();
      expect(delivered, ['first', 'half_hour']);
      expect((await repo.settings())['achievement.first'], 'earned');
    },
  );

  test(
    'existing history and imports seed medals without sending notifications',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final importedDb = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      addTearDown(importedDb.close);
      final clock = FakeClock();
      final source = WalkRepository(db, clock);
      await source.initialize();
      await source.start('Парк', 'other');
      clock.advance(100000);
      final draft = await source.stop();
      await source.save(editOf(draft), id: draft.id);
      await db.customStatement(
        "DELETE FROM app_settings WHERE key LIKE 'achievement.%'",
      );

      final attempts = <WalkAchievement>[];
      Future<bool> notify(WalkAchievement medal) async {
        attempts.add(medal);
        return true;
      }

      final upgraded = WalkRepository(db, clock, onAchievement: notify);
      await upgraded.initialize();
      await upgraded.deliverAchievements();
      expect((await upgraded.settings())['achievement.first'], 'earned');

      final target = WalkRepository(importedDb, clock, onAchievement: notify);
      await target.initialize();
      await target.importJson(await upgraded.exportJson());
      await target.deliverAchievements();
      expect((await target.settings())['achievement.first'], 'earned');
      expect(attempts, isEmpty);
    },
  );
}
