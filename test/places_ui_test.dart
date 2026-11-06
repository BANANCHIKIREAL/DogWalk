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
import 'package:dogwalk/shared/widgets/place_icon.dart';

import 'app_flow_test.dart' show UiClock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'default place, quick selection and progress from 0 to 20 to 30 minutes',
    (tester) async {
      tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.view.physicalSize = const Size(1080, 2700);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await initializeDateFormatting('ru');
      final clock = UiClock();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dogwalk/platform'),
        (call) async {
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
      final park = await repo.savePlace(
        name: 'Парк',
        iconKey: 'park',
        colorArgb: 0xFF557DAD,
      );
      await repo.savePlace(
        name: 'Двор',
        iconKey: 'home',
        colorArgb: 0xFFC17D61,
        makeDefault: true,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [repositoryProvider.overrideWithValue(repo)],
          child: const DogWalkApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Начать прогулку'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Двор',
      );
      await tester.tap(find.byKey(ValueKey('choose-place-${park.id}')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(FilledButton, 'Начать прогулку').last,
        150,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(
        find.widgetWithText(FilledButton, 'Начать прогулку').last,
      );
      await tester.pumpAndSettle();
      expect((await repo.active())!.placeId, park.id);
      expect(find.text('0 мин'), findsOneWidget);
      clock.wall += 1200000;
      clock.mono += 1200000;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('20 мин'), findsOneWidget);
      expect(find.text('Минимум достигнут'), findsOneWidget);
      clock.wall += 600000;
      clock.mono += 600000;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('30 мин'), findsOneWidget);
      expect(find.text('Норма достигнута'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await db.close();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dogwalk/platform'),
        null,
      );
    },
  );
  testWidgets('place icon animates and stops when app moves to background', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: PlaceIcon(iconKey: 'park', colorArgb: 0xFF557DAD),
          ),
        ),
      ),
    );
    final transforms = find.descendant(
      of: find.byType(PlaceIcon),
      matching: find.byType(Transform),
    );
    final before = tester
        .widget<Transform>(transforms.at(1))
        .transform
        .storage
        .toList();
    await tester.pump(const Duration(milliseconds: 600));
    final after = tester
        .widget<Transform>(transforms.at(1))
        .transform
        .storage
        .toList();
    expect(after, isNot(equals(before)));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PlaceIcon)),
    );
    container.read(foregroundProvider.notifier).set(false);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Transform>(transforms.at(1)).transform.storage.toList(),
      equals(before),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
