import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/services/walk_clock.dart';

import 'core_test.dart' show FakeClock, editOf;

class SensorClock extends FakeClock {
  String? walkId, token;
  int? steps;
  bool partial = false;
  @override
  Future<ClockReading> read() async => ClockReading(
    wallMs: wall,
    monoMs: mono,
    bootCount: boot,
    timezoneId: 'Europe/Minsk',
    offsetMinutes: offset,
    stepWalkId: walkId,
    stepToken: token,
    steps: steps,
    stepsPartial: partial,
  );
}

void main() {
  test('resume preserves UUID, excludes long pause and never queues unfinished walk', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final clock = SensorClock();
    final repository = WalkRepository(db, clock);
    await repository.initialize();
    final first = await repository.start('Парк', 'other');
    clock.advance(65000);
    final stopped = await repository.stop();
    clock.advance(3600000);
    clock.boot++;
    clock.mono = 20000;
    final resumed = await repository.resume(
      first.id,
      edit: editOf(stopped, place: 'Лес'),
    );
    expect(resumed.id, first.id);
    expect(resumed.startedAtUtcMs, first.startedAtUtcMs);
    expect(resumed.trackingToken, isNot(first.trackingToken));
    expect(resumed.placeName, 'Лес');
    expect(resumed.notes, editOf(stopped).notes);
    expect(resumed.finishDraft, isFalse);
    expect(resumed.endedAtUtcMs, isNull);
    expect(measureWalk(resumed, await clock.read()).elapsedMs, 65000);
    await expectLater(repository.resume(first.id), throwsStateError);
    clock.advance(15000);
    final second = await repository.stop();
    expect(second.durationMs, 80000);
    expect(await db.customSelect('SELECT * FROM sync_outbox').get(), isEmpty);
    await repository.save(editOf(second), id: second.id);
    expect((await repository.allWalks()).length, 1);
    await expectLater(repository.resume(first.id), throwsStateError);
  });

  test(
    'step observations are matched by walk + segment, survive reopen and pause',
    () async {
      final dir = await Directory.systemTemp.createTemp('dogwalk-steps-');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/history.sqlite';
      var db = AppDatabase(path);
      final clock = SensorClock();
      var repo = WalkRepository(db, clock);
      await repo.initialize();
      final started = await repo.start('Парк', 'other');
      clock.walkId = started.id;
      clock.token = started.trackingToken;
      clock.steps = 127;
      clock.advance(60000);
      await repo.checkpoint();
      expect((await repo.active())!.steps, 127);
      final draft = await repo.stop();
      expect(draft.steps, 127);
      clock.advance(100000);
      final resumed = await repo.resume(draft.id);
      // Old sensor events from a paused segment must never inflate the resumed walk.
      clock.steps = 900;
      expect(measuredSteps(resumed, await clock.read()), 127);
      clock.token = resumed.trackingToken;
      clock.steps = 134;
      clock.partial = true;
      await repo.checkpoint();
      await db.close();
      db = AppDatabase(path);
      repo = WalkRepository(db, clock);
      await repo.initialize();
      final restored = (await repo.active())!;
      expect(restored.steps, 134);
      expect(restored.stepsPartial, isTrue);
      clock.steps = 12;
      expect(measuredSteps(restored, await clock.read()), 134);
      final stopped = await repo.stop();
      await repo.save(editOf(stopped), id: stopped.id);
      expect((await repo.find(stopped.id))!.steps, 134);
      expect(
        (await db.customSelect('PRAGMA integrity_check').get())
            .single
            .data
            .values
            .single,
        'ok',
      );
      await db.close();
    },
  );
}
