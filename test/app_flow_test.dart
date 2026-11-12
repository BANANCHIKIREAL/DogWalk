import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:dogwalk/app/dogwalk_app.dart';
import 'package:dogwalk/app/providers.dart';
import 'package:dogwalk/data/database/app_database.dart';
import 'package:dogwalk/data/repositories/walk_repository.dart';
import 'package:dogwalk/domain/services/walk_clock.dart';

class UiClock implements ClockSource {
  int wall = DateTime.now().millisecondsSinceEpoch, mono = 100000;
  @override
  Future<ClockReading> read() async => ClockReading(
    wallMs: wall,
    monoMs: mono,
    bootCount: 1,
    timezoneId: 'Europe/Minsk',
    offsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real SQLite flow: ask place, start, stop, edit, save, history and statistics',
    (tester) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await initializeDateFormatting('ru');
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final clock = UiClock();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dogwalk/platform'),
        (call) async {
          if (call.method == 'isGpsEnabled') return false;
          if (call.method == 'clock') {
            return {
              'wallMs': clock.wall,
              'monoMs': clock.mono,
              'bootCount': 1,
              'timezoneId': 'Europe/Minsk',
              'offsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
            };
          }
          return null;
        },
      );
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final repo = WalkRepository(db, clock);
      await repo.initialize();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const DogWalkApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Начать прогулку'));
      await tester.pumpAndSettle();
      expect(find.text('Куда идём?'), findsOneWidget);
      final routeToggle = find.text('Записать маршрут');
      await tester.ensureVisible(routeToggle);
      await tester.tap(routeToggle);
      await tester.pumpAndSettle();
      expect(find.text('Геолокация выключена'), findsOneWidget);
      expect(await repo.active(), isNull);
      await tester.tap(find.text('Без маршрута'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Сосновый парк');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Начать прогулку').last,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Начать прогулку').last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Сейчас гуляем'), findsOneWidget);
      final originalStart = (await repo.active())!.startedAtUtcMs;
      clock.wall += 65000;
      clock.mono += 65000;
      await tester.ensureVisible(find.text('Завершить прогулку'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Завершить прогулку'));
      await tester.pumpAndSettle();
      expect(find.text('Сохранить прогулку'), findsWidgets);
      clock.wall += 600000;
      clock.mono += 600000;
      await tester.scrollUntilVisible(
        find.text('Продолжить прогулку'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Продолжить прогулку'));
      await tester.pumpAndSettle();
      expect(find.text('Сейчас гуляем'), findsOneWidget);
      expect((await repo.active())!.accumulatedMs, 65000);
      clock.wall += 15000;
      clock.mono += 15000;
      await tester.ensureVisible(find.text('Завершить прогулку'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Завершить прогулку'));
      await tester.pumpAndSettle();
      final durationButton = find.text('Уточнить длительность');
      await tester.ensureVisible(durationButton);
      await tester.tap(durationButton);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Минуты'),
        '21',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Секунды'),
        '0',
      );
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Парк у озера');
      final noteField = find.widgetWithText(TextFormField, 'Комментарий');
      await tester.scrollUntilVisible(
        noteField,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(noteField, 'Спокойная прогулка');
      final save = find.widgetWithText(FilledButton, 'Сохранить прогулку');
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Итоги прогулки'), findsOneWidget);
      expect(find.text('Парк у озера'), findsOneWidget);
      final walks = await repo.allWalks();
      expect(walks.length, 1);
      const correctedDuration = 21 * Duration.millisecondsPerMinute;
      expect(walks.single.durationMs, correctedDuration);
      expect(walks.single.startedAtUtcMs, originalStart);
      expect(walks.single.endedAtUtcMs, originalStart + correctedDuration);
      expect(walks.single.isCompleted, isTrue);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Парк у озера'), findsOneWidget);
      await tester.tap(find.text('Итоги'));
      await tester.pumpAndSettle();
      expect(find.text('Карточка недели'), findsOneWidget);
      expect(find.textContaining('Прогулок 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await db.close();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dogwalk/platform'),
        null,
      );
    },
  );
}
