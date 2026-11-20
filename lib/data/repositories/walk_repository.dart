import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/walk.dart';
import '../../domain/models/walk_route.dart';
import '../../domain/models/place.dart';
import '../../domain/services/walk_clock.dart';
import '../../domain/services/walk_achievements.dart';
import '../../domain/services/walk_statistics.dart';
import '../database/app_database.dart' show AppDatabase;
import 'route_journal.dart';

class WalkRepository {
  WalkRepository(
    this.db,
    this.clock, {
    this.onCommitted,
    this.onAchievement,
    this.routeJournal,
  });
  final AppDatabase db;
  final ClockSource clock;
  final Future<void> Function()? onCommitted;
  final Future<bool> Function(WalkAchievement)? onAchievement;
  final RouteJournal? routeJournal;
  bool _deliveringAchievements = false;
  static const _uuid = Uuid();
  String? platformWarning;
  late String deviceId;
  Stream<List<WalkPlace>> watchPlaces() => db
      .customSelect(
        'SELECT * FROM places ORDER BY archived,name',
        readsFrom: {db.places},
      )
      .watch()
      .map((rows) => rows.map((r) => WalkPlace.fromSql(r.data)).toList());
  Future<List<WalkPlace>> listPlaces() async =>
      (await db
              .customSelect('SELECT * FROM places ORDER BY archived,name')
              .get())
          .map((r) => WalkPlace.fromSql(r.data))
          .toList();
  Future<WalkPlace> _resolvePlace(String name, {String? id}) async {
    final places = await listPlaces();
    final byId = places.where((p) => p.id == id).firstOrNull;
    if (byId != null && !byId.archived) return byId;
    final normalized = name.trim().toLowerCase();
    final existing = places
        .where((p) => p.name.trim().toLowerCase() == normalized)
        .firstOrNull;
    if (existing != null) {
      if (existing.archived) {
        await db.customStatement('UPDATE places SET archived=0 WHERE id=?', [
          existing.id,
        ]);
      }
      return WalkPlace(
        id: existing.id,
        name: existing.name,
        iconKey: existing.iconKey,
        colorArgb: existing.colorArgb,
      );
    }
    final key = _uuid.v4();
    await db.customStatement(
      'INSERT INTO places(id,name,normalized_name) VALUES(?,?,?)',
      [key, name.trim(), normalized],
    );
    if (!places.any((p) => !p.archived)) {
      await db.customStatement(
        "INSERT INTO app_settings(key,value) VALUES('default_place_id',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        [key],
      );
    }
    return WalkPlace(
      id: key,
      name: name.trim(),
      iconKey: 'pin',
      colorArgb: WalkPlace.defaultColor,
    );
  }

  Future<WalkPlace> savePlace({
    String? id,
    required String name,
    required String iconKey,
    required int colorArgb,
    bool makeDefault = false,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 80) {
      throw ArgumentError('Название: от 1 до 80 символов');
    }
    if (!WalkPlace.icons.contains(iconKey) ||
        colorArgb < 0xFF000000 ||
        colorArgb > 0xFFFFFFFF) {
      throw ArgumentError('Выберите иконку и непрозрачный цвет');
    }
    late WalkPlace result;
    await db.transaction(() async {
      final all = await listPlaces();
      if (all.any(
        (p) => p.id != id && p.name.toLowerCase() == clean.toLowerCase(),
      )) {
        throw ArgumentError('Место с таким названием уже существует');
      }
      if (id != null && !all.any((p) => p.id == id)) {
        throw StateError('Место не найдено');
      }
      final key = id ?? _uuid.v4();
      await db.customStatement(
        'INSERT INTO places(id,name,normalized_name,icon_key,color_argb,archived) VALUES(?,?,?,?,?,0) ON CONFLICT(id) DO UPDATE SET name=excluded.name,normalized_name=excluded.normalized_name,icon_key=excluded.icon_key,color_argb=excluded.color_argb,archived=0',
        [key, clean, clean.toLowerCase(), iconKey, colorArgb],
      );
      if (makeDefault || !all.any((p) => !p.archived)) {
        await db.customStatement(
          "INSERT INTO app_settings(key,value) VALUES('default_place_id',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
          [key],
        );
      } else {
        await db.customStatement(
          "DELETE FROM app_settings WHERE key='default_place_id' AND value=?",
          [key],
        );
      }
      result = WalkPlace(
        id: key,
        name: clean,
        iconKey: iconKey,
        colorArgb: colorArgb,
      );
    });
    await _changed();
    return result;
  }

  Future<void> archivePlace(String id) async {
    await db.transaction(() async {
      await db.customStatement('UPDATE places SET archived=1 WHERE id=?', [id]);
      await db.customStatement(
        "DELETE FROM app_settings WHERE key='default_place_id' AND value=?",
        [id],
      );
    });
    await _changed();
  }

  Future<void> initialize() async {
    await db.transaction(() async {
      final rows = await db
          .customSelect("SELECT value FROM app_settings WHERE key='device_id'")
          .get();
      deviceId = rows.isEmpty ? _uuid.v4() : rows.first.read<String>('value');
      final reading = await clock.read();
      await db.customStatement(
        'INSERT OR IGNORE INTO app_settings(key,value) VALUES(?,?)',
        ['device_id', deviceId],
      );
      await db.customStatement(
        'INSERT OR IGNORE INTO devices(id,name,created_at_ms) VALUES(?,?,?)',
        [deviceId, 'Android', reading.wallMs],
      );
      for (final setting in {
        'theme': 'system',
        'morning_start': '300',
        'morning_end': '720',
        'evening_start': '1020',
        'evening_end': '1380',
      }.entries) {
        await db.customStatement(
          'INSERT OR IGNORE INTO app_settings(key,value) VALUES(?,?)',
          [setting.key, setting.value],
        );
      }
    });
    await db.transaction(() => _recordAchievements(notify: false));
    await checkpoint();
  }

  Stream<List<WalkEntry>> watchWalks() => db
      .customSelect(
        'SELECT * FROM walks WHERE deleted_at_ms IS NULL ORDER BY started_at_utc_ms DESC',
        readsFrom: {db.walks},
      )
      .watch()
      .map((rows) => rows.map((r) => WalkEntry.fromSql(r.data)).toList());
  Stream<Map<String, String>> watchSettings() => db
      .customSelect('SELECT * FROM app_settings', readsFrom: {db.appSettings})
      .watch()
      .map(
        (rows) => {
          for (final r in rows) r.read<String>('key'): r.read<String>('value'),
        },
      );
  Future<List<WalkEntry>> allWalks() async =>
      (await db
              .customSelect(
                'SELECT * FROM walks WHERE deleted_at_ms IS NULL ORDER BY started_at_utc_ms DESC',
              )
              .get())
          .map((r) => WalkEntry.fromSql(r.data))
          .toList();
  Future<WalkEntry?> find(String id) async {
    final rows = await db
        .customSelect(
          'SELECT * FROM walks WHERE id=?',
          variables: [Variable.withString(id)],
        )
        .get();
    return rows.isEmpty ? null : WalkEntry.fromSql(rows.first.data);
  }

  Future<WalkEntry?> active() async {
    final rows = await db
        .customSelect(
          "SELECT * FROM walks WHERE device_id=? AND status='active' AND deleted_at_ms IS NULL",
          variables: [Variable.withString(deviceId)],
        )
        .get();
    return rows.isEmpty ? null : WalkEntry.fromSql(rows.first.data);
  }

  Future<Map<String, String>> settings() async => {
    for (final row in await db.customSelect('SELECT * FROM app_settings').get())
      row.read<String>('key'): row.read<String>('value'),
  };
  Future<void> setSettings(Map<String, String> values) async {
    await db.transaction(() async {
      for (final row in values.entries) {
        await db.customStatement(
          'INSERT INTO app_settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
          [row.key, row.value],
        );
      }
    });
    await _changed();
  }

  Future<void> _changed() async {
    db.markTablesUpdated([db.walks, db.appSettings, db.places]);
    try {
      await onCommitted?.call();
      platformWarning = null;
    } catch (_) {
      platformWarning = 'Android не включил фоновое сопровождение. Откройте DogWalk; данные прогулки сохранены.';
    }
  }

  // Call inside the transaction that saved the walk so a failed save never unlocks a medal.
  Future<void> _recordAchievements({
    required bool notify,
    String? earnedOn,
  }) async {
    final values = await settings();
    final locked = WalkAchievement.catalog
        .where((goal) => !values.containsKey(goal.settingKey))
        .toList();
    if (locked.isEmpty) return;
    final progress = achievementProgress(
      WalkStats(await allWalks(), const StatsWindow(null, null)),
    );
    for (final goal in locked) {
      if (progress[goal.metric]! >= goal.target) {
        await db.customStatement(
          'INSERT INTO app_settings(key,value) VALUES(?,?)',
          [goal.settingKey, notify ? 'pending' : 'earned'],
        );
        if (earnedOn != null) {
          await db.customStatement(
            'INSERT INTO app_settings(key,value) VALUES(?,?)',
            ['achievement_date.${goal.id}', earnedOn],
          );
        }
      }
    }
  }

  Future<void> deliverAchievements() async {
    final deliver = onAchievement;
    if (deliver == null || _deliveringAchievements) return;
    _deliveringAchievements = true;
    try {
      while (true) {
        final values = await settings();
        final goal = WalkAchievement.catalog
            .where((goal) => values[goal.settingKey] == 'pending')
            .firstOrNull;
        if (goal == null || !await deliver(goal)) return;
        await db.customStatement(
          'UPDATE app_settings SET value=? WHERE key=?',
          ['earned', goal.settingKey],
        );
      }
    } catch (_) {
      // Android can reject a notification. The committed medal stays available for retry.
    } finally {
      _deliveringAchievements = false;
    }
  }

  Future<void> _insert(Map<String, Object?> values) async {
    final columns = values.keys.toList();
    await db.customStatement(
      'INSERT INTO walks(${columns.join(',')}) VALUES(${List.filled(columns.length, '?').join(',')})',
      values.values.toList(),
    );
  }

  Future<void> _update(String id, Map<String, Object?> values) async {
    final columns = values.keys.toList();
    await db.customStatement(
      'UPDATE walks SET ${columns.map((c) => '$c=?').join(',')} WHERE id=?',
      [...values.values, id],
    );
  }

  Future<void> _queue(String id, String operation, int nowMs) async {
    final walk = await find(id);
    if (walk == null) throw StateError('Запись не найдена');
    await db.customStatement(
      'INSERT INTO sync_outbox(id,walk_id,operation,payload,created_at_ms) VALUES(?,?,?,?,?)',
      [_uuid.v4(), id, operation, jsonEncode(walk.toSql()), nowMs],
    );
  }

  Future<WalkRoute?> route(String walkId) async {
    final row = await db
        .customSelect(
          'SELECT points_json FROM walk_routes WHERE walk_id=?',
          variables: [Variable.withString(walkId)],
        )
        .getSingleOrNull();
    if (row != null) {
      return WalkRoute.parse(jsonDecode(row.read<String>('points_json')));
    }
    return null;
  }

  Future<WalkRoute?> liveRoute(String walkId) async {
    final walk = await find(walkId);
    if (walk != null &&
        walk.recordRoute &&
        (walk.isActive || walk.finishDraft) &&
        routeJournal != null) {
      return routeJournal!.read(walkId);
    }
    return route(walkId);
  }

  Future<void> _storeRoute(String walkId, WalkRoute route) async {
    if (route.points.isEmpty) return;
    await db.customStatement(
      'INSERT INTO walk_routes(walk_id,points_json) VALUES(?,?)',
      [walkId, jsonEncode(route.toJson())],
    );
  }

  Future<WalkEntry> start(
    String place,
    String type, {
    String? placeId,
    bool recordRoute = false,
  }) async {
    if (place.trim().isEmpty) throw ArgumentError('Укажите место прогулки');
    final now = await clock.read();
    final id = _uuid.v4();
    await db.transaction(() async {
      if (await active() != null) throw StateError('Прогулка уже началась');
      final drafts = await db
          .customSelect(
            'SELECT id FROM walks WHERE finish_draft=1 AND deleted_at_ms IS NULL LIMIT 1',
          )
          .get();
      if (drafts.isNotEmpty) {
        throw StateError('Сначала сохраните завершённую прогулку');
      }
      final selected = await _resolvePlace(place, id: placeId);
      await _insert({
        'id': id,
        'user_id': null,
        'started_at_utc_ms': now.wallMs,
        'ended_at_utc_ms': null,
        'local_start_date': now.localDate,
        'timezone_id': now.timezoneId,
        'start_offset_minutes': now.offsetMinutes,
        'end_offset_minutes': now.offsetMinutes,
        'walk_type': type,
        'place_name': selected.name,
        'place_id': selected.id,
        'notes': '',
        'tracking_token': _uuid.v4(),
        'record_route': recordRoute ? 1 : 0,
        'status': 'active',
        'duration_ms': 0,
        'accumulated_ms': 0,
        'anchor_mono_ms': now.monoMs,
        'checkpoint_wall_ms': now.wallMs,
        'boot_count': now.bootCount,
        'time_quality': now.bootCount < 0 ? 'needs_review' : 'precise',
        'finish_draft': 0,
        'created_at_ms': now.wallMs,
        'updated_at_ms': now.wallMs,
        'deleted_at_ms': null,
        'device_id': deviceId,
        'version': 1,
        'sync_status': 'local_session',
      });
    });
    await _changed();
    return (await find(id))!;
  }

  Future<void> checkpoint() async {
    final now = await clock.read();
    var changed = false;
    await db.transaction(() async {
      final walk = await active();
      if (walk == null) return;
      final value = measureWalk(walk, now);
      await _update(walk.id, {
        'steps': measuredSteps(walk, now),
        'steps_partial': measuredStepsPartial(walk, now) ? 1 : 0,
        'accumulated_ms': value.elapsedMs,
        'anchor_mono_ms': now.monoMs,
        'checkpoint_wall_ms': now.wallMs,
        'boot_count': now.bootCount,
        'time_quality': value.quality,
      });
      changed = true;
    });
    if (changed) await _changed();
  }

  Future<WalkEntry> stop() async {
    final now = await clock.read();
    late String id;
    await db.transaction(() async {
      final walk = await active();
      if (walk == null) throw StateError('Нет активной прогулки');
      id = walk.id;
      final value = measureWalk(walk, now);
      await _update(id, {
        'status': 'completed',
        'finish_draft': 1,
        'ended_at_utc_ms': now.wallMs,
        'end_offset_minutes': now.offsetMinutes,
        'duration_ms': value.elapsedMs,
        'steps': measuredSteps(walk, now),
        'steps_partial': measuredStepsPartial(walk, now) ? 1 : 0,
        'accumulated_ms': value.elapsedMs,
        'anchor_mono_ms': now.monoMs,
        'checkpoint_wall_ms': now.wallMs,
        'boot_count': now.bootCount,
        'time_quality': value.quality,
        'updated_at_ms': now.wallMs,
        'version': walk.version + 1,
      });
    });
    await _changed();
    return (await find(id))!;
  }

  Future<WalkEntry> resume(String id, {WalkEdit? edit}) async {
    final now = await clock.read();
    await db.transaction(() async {
      if (await active() != null) throw StateError('Прогулка уже идёт');
      final old = await find(id);
      if (old == null || !old.finishDraft || old.deletedAtMs != null) {
        throw StateError(
          'Продолжить можно остановленную несохранённую прогулку',
        );
      }
      final values = <String, Object?>{};
      if (edit != null) {
        if (edit.placeName.trim().isEmpty ||
            edit.durationMs < 0 ||
            !{'morning', 'evening', 'other'}.contains(edit.walkType)) {
          throw ArgumentError('Проверьте место и длительность');
        }
        final place = await _resolvePlace(edit.placeName, id: edit.placeId);
        values.addAll({
          'place_name': place.name,
          'place_id': place.id,
          'notes': edit.notes.trim(),
          'walk_type': edit.walkType,
          'started_at_utc_ms': edit.startedAtUtcMs,
          'local_start_date': edit.localStartDate,
          'timezone_id': edit.timezoneId,
          'start_offset_minutes': edit.startOffsetMinutes,
          'time_quality': edit.timeQuality,
        });
      }
      await _update(id, {
        ...values,
        'status': 'active',
        'finish_draft': 0,
        'ended_at_utc_ms': null,
        'duration_ms': edit?.durationMs ?? old.durationMs,
        'accumulated_ms': edit?.durationMs ?? old.durationMs,
        'anchor_mono_ms': now.monoMs,
        'checkpoint_wall_ms': now.wallMs,
        'boot_count': now.bootCount,
        'tracking_token': _uuid.v4(),
        'updated_at_ms': now.wallMs,
        'version': old.version + 1,
        'sync_status': 'local_session',
      });
    });
    await _changed();
    return (await find(id))!;
  }

  Future<String> save(WalkEdit edit, {String? id}) async {
    if (edit.placeName.trim().isEmpty) {
      throw ArgumentError('Укажите место прогулки');
    }
    if (edit.durationMs < 0) {
      throw ArgumentError('Продолжительность не может быть отрицательной');
    }
    if (!{'morning', 'evening', 'other'}.contains(edit.walkType)) {
      throw ArgumentError('Неизвестный тип прогулки');
    }
    final now = await clock.read();
    final key = id ?? _uuid.v4();
    var copiedRoute = false;
    await db.transaction(() async {
      final old = id == null ? null : await find(id);
      if (id != null && old == null) throw StateError('Прогулка не найдена');
      if (old?.isActive ?? false) {
        throw StateError('Сначала завершите прогулку');
      }
      final selected = await _resolvePlace(edit.placeName, id: edit.placeId);
      final values = <String, Object?>{
        'started_at_utc_ms': edit.startedAtUtcMs,
        'ended_at_utc_ms': edit.endedAtUtcMs,
        'local_start_date': edit.localStartDate,
        'timezone_id': edit.timezoneId,
        'start_offset_minutes': edit.startOffsetMinutes,
        'end_offset_minutes': edit.endOffsetMinutes,
        'walk_type': edit.walkType,
        'place_name': selected.name,
        'place_id': selected.id,
        'notes': edit.notes.trim(),
        'status': 'completed',
        'finish_draft': 0,
        'duration_ms': edit.durationMs,
        'time_quality': edit.timeQuality,
        'updated_at_ms': now.wallMs,
        'version': (old?.version ?? 0) + 1,
        'sync_status': 'pending',
      };
      if (old == null) {
        await _insert({
          ...values,
          'id': key,
          'user_id': null,
          'created_at_ms': now.wallMs,
          'deleted_at_ms': null,
          'device_id': deviceId,
          'accumulated_ms': edit.durationMs,
          'anchor_mono_ms': now.monoMs,
          'checkpoint_wall_ms': now.wallMs,
          'boot_count': now.bootCount,
        });
      } else {
        await _update(key, values);
        if (old.finishDraft && old.recordRoute && routeJournal != null) {
          await _storeRoute(key, await routeJournal!.read(key));
          copiedRoute = true;
        }
      }
      await _queue(key, 'upsert', now.wallMs);
      await _recordAchievements(notify: true, earnedOn: now.localDate);
    });
    if (copiedRoute) await routeJournal?.clear(key);
    await _changed();
    await deliverAchievements();
    return key;
  }

  Future<void> delete(String id) async {
    final now = await clock.read();
    var clearRoute = false;
    await db.transaction(() async {
      final walk = await find(id);
      if (walk == null || walk.deletedAtMs != null) return;
      if (walk.isActive) throw StateError('Активную прогулку нельзя удалить');
      await _update(id, {
        'deleted_at_ms': now.wallMs,
        'updated_at_ms': now.wallMs,
        'version': walk.version + 1,
        'sync_status': 'pending',
      });
      await _queue(id, 'delete', now.wallMs);
      await db.customStatement('DELETE FROM walk_routes WHERE walk_id=?', [id]);
      clearRoute = walk.recordRoute;
    });
    if (clearRoute) await routeJournal?.clear(id);
    await _changed();
  }

  Future<String> exportJson() async {
    final walks = (await allWalks())
        .where((w) => w.isCompleted)
        .map((w) => w.toSql())
        .toList();
    final routes = await db
        .customSelect('SELECT walk_id, points_json FROM walk_routes')
        .get();
    final values = (await settings())
      ..remove('device_id')
      ..removeWhere(
        (key, _) =>
            key.startsWith('achievement.') ||
            key.startsWith('achievement_date.'),
      );
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'dogwalk.history',
      'version': 1,
      'walks': walks,
      'routes': {
        for (final row in routes)
          row.read<String>('walk_id'): jsonDecode(
            row.read<String>('points_json'),
          ),
      },
      'places': (await listPlaces()).map((p) => p.toJson()).toList(),
      'settings': values,
    });
  }

  Future<String> exportCsv() async {
    String escape(Object? v) =>
        '"${(v ?? '').toString().replaceAll('"', '""')}"';
    final rows = (await allWalks()).where((w) => w.isCompleted);
    final buffer = StringBuffer(
      '\uFEFFid,local_date,start_utc,end_utc,duration_seconds,type,place,notes,steps,steps_partial\r\n',
    );
    buffer.write(
      rows
          .map(
            (w) => [
              w.id,
              w.localStartDate,
              DateTime.fromMillisecondsSinceEpoch(
                w.startedAtUtcMs,
                isUtc: true,
              ).toIso8601String(),
              DateTime.fromMillisecondsSinceEpoch(
                w.endedAtUtcMs!,
                isUtc: true,
              ).toIso8601String(),
              w.durationMs / 1000,
              w.walkType,
              w.placeName,
              w.notes,
              w.steps,
              w.stepsPartial,
            ].map(escape).join(','),
          )
          .join('\r\n'),
    );
    return buffer.toString();
  }

  Future<({int imported, int skipped})> importJson(String source) async {
    final value = jsonDecode(source);
    if (value is! Map ||
        value['format'] != 'dogwalk.history' ||
        value['version'] != 1 ||
        value['walks'] is! List) {
      throw const FormatException('Неподдерживаемый формат DogWalk JSON');
    }
    final parsed = <WalkEntry>[];
    final rawRoutes = value['routes'];
    final routes = <String, WalkRoute>{};
    if (rawRoutes != null && rawRoutes is! Map) {
      throw const FormatException('Некорректные маршруты');
    }
    for (final raw in value['walks'] as List) {
      if (raw is! Map) throw const FormatException('Некорректная запись');
      final entry = WalkEntry.fromSql(Map<String, dynamic>.from(raw));
      if (!Uuid.isValidUUID(fromString: entry.id) ||
          !entry.isCompleted ||
          entry.endedAtUtcMs == null ||
          entry.durationMs < 0 ||
          (entry.steps != null && entry.steps! < 0) ||
          entry.placeName.trim().isEmpty ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entry.localStartDate) ||
          !{'morning', 'evening', 'other'}.contains(entry.walkType)) {
        throw const FormatException('Некорректные данные прогулки');
      }
      parsed.add(entry);
      if (rawRoutes is Map && rawRoutes.containsKey(entry.id)) {
        routes[entry.id] = WalkRoute.parse(rawRoutes[entry.id]);
      }
    }
    var imported = 0, skipped = 0;
    final now = await clock.read();
    await db.transaction(() async {
      for (final entry in parsed) {
        if (await find(entry.id) != null) {
          skipped++;
          continue;
        }
        final values = entry.toSql()
          ..['device_id'] = deviceId
          ..['sync_status'] = 'pending';
        final rawPlaces = value['places'];
        final catalog = rawPlaces is List
            ? rawPlaces
                  .whereType<Map>()
                  .where((p) => p['id'] == entry.placeId)
                  .firstOrNull
            : null;
        final selected = await _resolvePlace(entry.placeName);
        if (catalog != null &&
            WalkPlace.icons.contains(catalog['icon_key']) &&
            catalog['color_argb'] is int) {
          // Only decorate newly imported names; existing customizations take priority.
          final color = catalog['color_argb'] as int;
          if (color >= 0xFF000000 && color <= 0xFFFFFFFF) {
            await db.customStatement(
              "UPDATE places SET icon_key=?,color_argb=? WHERE id=? AND icon_key='pin' AND color_argb=?",
              [catalog['icon_key'], color, selected.id, WalkPlace.defaultColor],
            );
          }
        }
        values['place_id'] = selected.id;
        if (routes.containsKey(entry.id)) values['record_route'] = 1;
        await _insert(values);
        final track = routes[entry.id];
        if (track != null) await _storeRoute(entry.id, track);
        await _queue(entry.id, 'upsert', now.wallMs);
        imported++;
      }
      if (imported > 0) await _recordAchievements(notify: false);
    });
    await _changed();
    return (imported: imported, skipped: skipped);
  }
}
