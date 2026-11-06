import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/services/place_statistics.dart';
import 'package:dogwalk/domain/services/walk_goal.dart';
import 'package:dogwalk/domain/services/walk_statistics.dart';

import 'core_test.dart' show FakeClock, editOf;

void main() {
  late AppDatabase db;
  late WalkRepository repo;
  late FakeClock clock;
  setUp(() async {
    db = AppDatabase.forTesting(
      NativeDatabase.memory(setup: (d) => d.execute('PRAGMA foreign_keys=ON')),
    );
    clock = FakeClock();
    repo = WalkRepository(db, clock);
    await repo.initialize();
  });
  tearDown(() async => db.close());
  test(
    'places keep custom icon/color/default and reject duplicate names',
    () async {
      final park = await repo.savePlace(
        name: 'Парк',
        iconKey: 'park',
        colorArgb: 0xFF557DAD,
        makeDefault: true,
      );
      expect((await repo.settings())['default_place_id'], park.id);
      await expectLater(
        repo.savePlace(name: ' парк ', iconKey: 'home', colorArgb: 0xFF718C79),
        throwsArgumentError,
      );
      final home = await repo.savePlace(
        name: 'Двор',
        iconKey: 'home',
        colorArgb: 0xFFC17D61,
        makeDefault: true,
      );
      expect((await repo.settings())['default_place_id'], home.id);
      final row = (await repo.listPlaces()).firstWhere((p) => p.id == park.id);
      expect(row.iconKey, 'park');
      expect(row.colorArgb, 0xFF557DAD);
      await repo.savePlace(
        id: home.id,
        name: 'Мой двор',
        iconKey: 'home',
        colorArgb: home.colorArgb,
      );
      expect((await repo.settings())['default_place_id'], isNull);
    },
  );
  test('stats group by stable place id across rename, exclude drafts and preserve archived history', () async {
    final park = await repo.savePlace(
      name: 'Парк',
      iconKey: 'park',
      colorArgb: 0xFF557DAD,
    );
    await repo.start('Парк', 'other', placeId: park.id);
    clock.advance(120000);
    final first = await repo.stop();
    await repo.save(editOf(first), id: first.id);
    await repo.savePlace(
      id: park.id,
      name: 'Большой парк',
      iconKey: 'forest',
      colorArgb: 0xFF4A8D78,
    );
    await repo.start('Большой парк', 'other', placeId: park.id);
    clock.advance(60000);
    final second = await repo.stop();
    var rows = statisticsByPlace(
      await repo.allWalks(),
      await repo.listPlaces(),
    );
    expect(rows.single.count, 1);
    await repo.save(editOf(second), id: second.id);
    rows = statisticsByPlace(await repo.allWalks(), await repo.listPlaces());
    expect(rows.single.count, 2);
    expect(rows.single.totalMs, 180000);
    expect(rows.single.place.name, 'Большой парк');
    await repo.archivePlace(park.id);
    expect((await repo.listPlaces()).single.archived, isTrue);
    expect(
      statisticsByPlace(
        await repo.allWalks(),
        await repo.listPlaces(),
      ).single.totalMs,
      180000,
    );
    final day = WalkStats(
      await repo.allWalks(),
      StatsWindow.forPeriod(
        StatsPeriod.day,
        DateTime.parse(first.localStartDate),
      ),
    );
    expect(
      statisticsByPlace(day.walks, await repo.listPlaces()).single.count,
      2,
    );
  });
  test(
    'JSON export/import retains place decorations and no duplicate walks',
    () async {
      final place = await repo.savePlace(
        name: 'Лес',
        iconKey: 'forest',
        colorArgb: 0xFF4A8D78,
      );
      await repo.start(place.name, 'other', placeId: place.id);
      clock.advance(60000);
      final draft = await repo.stop();
      await repo.save(editOf(draft), id: draft.id);
      final json = await repo.exportJson();
      await db.close();
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = WalkRepository(db, clock);
      await repo.initialize();
      expect((await repo.importJson(json)).imported, 1);
      final restored = (await repo.listPlaces()).single;
      expect(restored.iconKey, 'forest');
      expect(restored.colorArgb, 0xFF4A8D78);
      expect((await repo.allWalks()).single.placeId, restored.id);
      expect((await repo.importJson(json)).skipped, 1);
    },
  );
  test('walk progress counts UP from zero with 20/30 minute boundaries', () {
    expect(const WalkGoal(0).minutes, 0);
    expect(const WalkGoal(0).progress, 0);
    expect(const WalkGoal(1199999).minimumReached, isFalse);
    expect(const WalkGoal(1200000).minimumReached, isTrue);
    expect(const WalkGoal(1200000).progress, closeTo(2 / 3, .0001));
    expect(const WalkGoal(1799999).normalReached, isFalse);
    expect(const WalkGoal(1800000).normalReached, isTrue);
    expect(const WalkGoal(2400000).progress, 1);
    expect(const WalkGoal(2400000).minutes, 40);
  });
}
