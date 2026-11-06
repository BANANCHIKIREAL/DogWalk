import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/models/walk.dart';
import 'package:dogwalk/domain/services/walk_clock.dart';
import 'package:dogwalk/domain/services/walk_statistics.dart';

class FakeClock implements ClockSource {
  int wall = 1793988000000, mono = 600000, boot = 12, offset = 180;
  void advance(int ms) {
    wall += ms;
    mono += ms;
  }

  @override
  Future<ClockReading> read() async => ClockReading(
    wallMs: wall,
    monoMs: mono,
    bootCount: boot,
    timezoneId: 'Europe/Minsk',
    offsetMinutes: offset,
  );
}

WalkEdit editOf(WalkEntry w, {String? place}) => WalkEdit(
  startedAtUtcMs: w.startedAtUtcMs,
  endedAtUtcMs: w.endedAtUtcMs!,
  localStartDate: w.localStartDate,
  timezoneId: w.timezoneId,
  startOffsetMinutes: w.startOffsetMinutes,
  endOffsetMinutes: w.endOffsetMinutes,
  durationMs: w.durationMs,
  walkType: w.walkType,
  placeName: place ?? w.placeName,
  notes: 'Настоящий комментарий тестовой фикстуры',
  timeQuality: w.timeQuality,
);

void main() {
  late AppDatabase db;
  late WalkRepository repo;
  late FakeClock clock;
  var setupDatabaseClosed = false;
  setUp(() async {
    setupDatabaseClosed = false;
    db = AppDatabase.forTesting(
      NativeDatabase.memory(setup: (d) => d.execute('PRAGMA foreign_keys=ON')),
    );
    clock = FakeClock();
    repo = WalkRepository(db, clock);
    await repo.initialize();
  });
  tearDown(() async {
    if (!setupDatabaseClosed) await db.close();
  });
  test('start → durable finish draft → save → history/outbox', () async {
    expect(await repo.allWalks(), isEmpty);
    final started = await repo.start('Парк', 'morning');
    expect((await repo.active())!.id, started.id);
    expect(await db.customSelect('SELECT * FROM sync_outbox').get(), isEmpty);
    clock.advance(65000);
    final stopped = await repo.stop();
    expect(stopped.finishDraft, isTrue);
    expect(stopped.durationMs, 65000);
    expect(
      WalkStats(await repo.allWalks(), const StatsWindow(null, null)).count,
      0,
    );
    await repo.save(editOf(stopped, place: 'Лес'), id: stopped.id);
    final saved = (await repo.find(stopped.id))!;
    expect(saved.placeName, 'Лес');
    expect(saved.isCompleted, isTrue);
    expect(saved.durationMs, 65000);
    final queued = await db.customSelect('SELECT * FROM sync_outbox').get();
    expect(queued.length, 1);
    expect(queued.first.read<String>('walk_id'), started.id);
  });
  test('clock jumps in the same boot do not change elapsed', () async {
    final walk = await repo.start('Двор', 'other');
    clock.advance(4000);
    clock.wall += 3600000;
    final reading = measureWalk(walk, await clock.read());
    expect(reading.elapsedMs, 4000);
    expect(reading.quality, 'clock_changed');
    clock.wall -= 7200000;
    clock.advance(2000);
    expect(measureWalk(walk, await clock.read()).elapsedMs, 6000);
  });
  test('reboot uses saved wall checkpoint and labels an estimate', () async {
    await repo.start('Двор', 'other');
    clock.advance(20000);
    await repo.checkpoint();
    clock.boot++;
    clock.mono = 3000;
    clock.wall += 15000;
    await repo.checkpoint();
    final restored = (await repo.active())!;
    expect(restored.accumulatedMs, 35000);
    expect(restored.timeQuality, 'reboot_estimate');
    clock.advance(5000);
    expect(measureWalk(restored, await clock.read()).elapsedMs, 40000);
  });
  test(
    'negative reboot wall gap is flagged rather than subtracting duration',
    () async {
      await repo.start('Парк', 'other');
      clock.advance(10000);
      await repo.checkpoint();
      final previous = (await repo.active())!;
      clock.boot++;
      clock.mono = 1000;
      clock.wall -= 3600000;
      final measured = measureWalk(previous, await clock.read());
      expect(measured.elapsedMs, 10000);
      expect(measured.quality, 'needs_review');
    },
  );
  test('database prevents two simultaneous active sessions', () async {
    final results = await Future.wait([
      repo.start('А', 'other').then((_) => true).catchError((_) => false),
      repo.start('Б', 'other').then((_) => true).catchError((_) => false),
    ]);
    expect(results.where((v) => v).length, 1);
    expect((await repo.allWalks()).where((w) => w.isActive).length, 1);
  });
  test('outbox failure rolls back walk finalization atomically', () async {
    await repo.start('Двор', 'other');
    clock.advance(1000);
    final draft = await repo.stop();
    await db.customStatement(
      "CREATE TRIGGER reject_outbox BEFORE INSERT ON sync_outbox BEGIN SELECT RAISE(ABORT,'simulated storage failure'); END",
    );
    await expectLater(
      repo.save(editOf(draft), id: draft.id),
      throwsA(anything),
    );
    final after = (await repo.find(draft.id))!;
    expect(after.finishDraft, isTrue);
    expect(after.version, draft.version);
    expect(await db.customSelect('SELECT * FROM sync_outbox').get(), isEmpty);
  });
  test('soft deletion is preserved when importing an old copy', () async {
    await repo.start('Парк', 'morning');
    clock.advance(1000);
    final draft = await repo.stop();
    await repo.save(editOf(draft), id: draft.id);
    final exported = await repo.exportJson();
    final duplicate = await repo.importJson(exported);
    expect(duplicate.skipped, 1);
    expect(duplicate.imported, 0);
    await repo.delete(draft.id);
    expect(await repo.allWalks(), isEmpty);
    final again = await repo.importJson(exported);
    expect(again.skipped, 1);
    expect(await repo.allWalks(), isEmpty);
    expect((await repo.find(draft.id))!.deletedAtMs, isNotNull);
    expect(
      (await db
              .customSelect('SELECT operation FROM sync_outbox ORDER BY rowid')
              .get())
          .last
          .read<String>('operation'),
      'delete',
    );
  });
  test('a new connection preserves session and monotonic duration', () async {
    await db.close();
    setupDatabaseClosed = true;
    final directory = await Directory.systemTemp.createTemp('dogwalk-core-');
    final path = '${directory.path}/walks.sqlite';
    var disk = AppDatabase(path);
    var repository = WalkRepository(disk, clock);
    try {
      await repository.initialize();
      final started = await repository.start('Парк', 'other');
      clock.advance(9000);
      await disk.close();
      disk = AppDatabase(path);
      repository = WalkRepository(disk, clock);
      await repository.initialize();
      expect((await repository.active())!.id, started.id);
      expect(
        measureWalk((await repository.active())!, await clock.read()).elapsedMs,
        9000,
      );
    } finally {
      await disk.close();
      await directory.delete(recursive: true);
    }
  });
  test(
    'statistics use saved local start date when crossing midnight',
    () async {
      clock.wall = DateTime.utc(2026, 11, 6, 20, 50).millisecondsSinceEpoch;
      final started = await repo.start('Парк', 'evening');
      expect(started.localStartDate, '2026-11-06');
      clock.advance(40 * 60000);
      final draft = await repo.stop();
      await repo.save(editOf(draft), id: draft.id);
      final all = await repo.allWalks();
      expect(
        WalkStats(
          all,
          StatsWindow.forPeriod(StatsPeriod.day, DateTime(2026, 11, 6)),
        ).totalMs,
        40 * 60000,
      );
      expect(
        WalkStats(
          all,
          StatsWindow.forPeriod(StatsPeriod.day, DateTime(2026, 11, 7)),
        ).count,
        0,
      );
      expect(
        WalkStats(
          all,
          StatsWindow.forPeriod(StatsPeriod.month, DateTime(2026, 11)),
        ).activeDays,
        1,
      );
    },
  );
  test('week starts Monday and handles a year boundary', () {
    final window = StatsWindow.forPeriod(
      StatsPeriod.week,
      DateTime(2027, 1, 1),
    );
    expect(dateKey(window.start!), '2026-12-28');
    expect(dateKey(window.end!), '2027-01-04');
    final empty = WalkStats([], window);
    expect(empty.count, 0);
    expect(empty.averageMs, 0);
    expect(empty.bestDay, isNull);
  });
}
