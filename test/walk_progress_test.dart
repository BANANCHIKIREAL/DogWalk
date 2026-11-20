import 'package:dogwalk/core/theme/dogwalk_theme.dart';
import 'package:dogwalk/domain/services/walk_goal.dart';
import 'package:dogwalk/shared/widgets/walk_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ring fits small screens and large text with both walk minima', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final minimum in [15, 20]) {
          tester.view.physicalSize = const Size(320, 800);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: dogTheme(brightness),
                home: MediaQuery(
                  data: MediaQueryData(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true,
                  ),
                  child: Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(38),
                      child: WalkProgress(
                        goal: WalkGoal(21 * 60000, minimumMinutes: minimum),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('21:00'), findsOneWidget);
          expect(find.text('Минимум достигнут'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(WalkProgress)).width, 244);
        }
      }
    }
  });

  testWidgets('particle animation stops for background and accessibility', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: WalkProgress(goal: WalkGoal(0))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('00:00'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
