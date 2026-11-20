import 'dart:convert';
import 'dart:io';

import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/route_journal.dart';
import 'package:dogwalk/data/repositories/street_tiles.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/models/walk_route.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'core_test.dart' show FakeClock, editOf;

void main() {
  test('cached map tile completes when shared by concurrent callers', () async {
    final directory = await Directory.systemTemp.createTemp('dogwalk-tiles');
    final tiles = StreetTiles(directory.path);
    addTearDown(() async {
      tiles.close();
      await directory.delete(recursive: true);
    });
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jp1sAAAAASUVORK5CYII=',
    );
    await File('${directory.path}/14-1-2.png').writeAsBytes(bytes);
    await File('${directory.path}/14-1-2.json').writeAsString(
      jsonEncode({
        'until': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      }),
    );
    final result = await Future.wait([tiles.get(14, 1, 2), tiles.get(14, 1, 2)])
        .timeout(const Duration(seconds: 3));
    expect(result, [bytes, bytes]);
    expect(
      await tiles.get(14, 1, 2).timeout(const Duration(seconds: 3)),
      bytes,
    );
  });

  test('save, backup and restore route without adding pause distance or syncing points', () async {
    final directory = await Directory.systemTemp.createTemp('dogwalk-route');
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final backupDatabase = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() async {
      await database.close();
      await backupDatabase.close();
      await directory.delete(recursive: true);
    });
    final clock = FakeClock();
    final repository = WalkRepository(
      database,
      clock,
      routeJournal: RouteJournal(directory.path),
    );
    await repository.initialize();
    final started = await repository.start('Парк', 'other', recordRoute: true);
    final journal = File('${directory.path}/${started.id}.ndjson');
    const points = [
      RoutePoint(53.9000, 27.5500, 600000, 'first'),
      RoutePoint(53.9001, 27.5500, 604000, 'first'),
      RoutePoint(53.9200, 27.5500, 700000, 'second'),
      RoutePoint(53.9201, 27.5500, 704000, 'second'),
    ];
    await journal.writeAsString(
      '${points.map((p) => jsonEncode(p.toJson())).join('\n')}\n[truncated',
    );
    clock.advance(105000);
    expect((await repository.liveRoute(started.id))!.points.length, 4);
    final draft = await repository.stop();
    expect(await repository.route(draft.id), isNull);
    await repository.save(editOf(draft), id: draft.id);
    final route = (await repository.route(draft.id))!;
    expect(route.points.length, 4);
    expect(route.metrics.meters, closeTo(22.24, .1));
    expect(route.metrics.milliseconds, 8000);
    expect('<trkseg>'.allMatches(route.toGpx()).length, 2);
    expect(await journal.exists(), isFalse);
    final queued =
        (await database.customSelect('SELECT payload FROM sync_outbox').get())
            .single;
    expect(queued.read<String>('payload'), isNot(contains('27.55')));
    expect(
      (await repository.settings())['achievement_date.first'],
      (await clock.read()).localDate,
    );

    final target = WalkRepository(backupDatabase, clock);
    await target.initialize();
    await target.importJson(await repository.exportJson());
    expect((await target.route(draft.id))!.toJson(), route.toJson());
    await target.delete(draft.id);
    expect(await target.route(draft.id), isNull);
  });
}
