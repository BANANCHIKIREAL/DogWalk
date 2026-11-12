import 'package:flutter/services.dart';

import '../../domain/services/walk_clock.dart';
import '../../domain/services/walk_achievements.dart';

class AndroidBridge implements ClockSource {
  static const channel = MethodChannel('dogwalk/platform');
  Future<Map<String, dynamic>> initialize() async => Map<String, dynamic>.from(
    (await channel.invokeMethod<Map>('initialize'))!,
  );
  @override
  Future<ClockReading> read() async {
    final values = Map<String, dynamic>.from(
      (await channel.invokeMethod<Map>('clock'))!,
    );
    return ClockReading(
      stepWalkId: values['stepWalkId'] as String?,
      stepToken: values['stepToken'] as String?,
      steps: values['steps'] as int?,
      stepsPartial: values['stepsPartial'] == true,
      stepStatus: values['stepStatus'] as String? ?? 'unknown',
      routeWalkId: values['routeWalkId'] as String?,
      routeToken: values['routeToken'] as String?,
      routeStatus: values['routeStatus'] as String?,
      wallMs: values['wallMs'] as int,
      monoMs: values['monoMs'] as int,
      bootCount: values['bootCount'] as int,
      timezoneId: values['timezoneId'] as String,
      offsetMinutes: values['offsetMinutes'] as int,
    );
  }

  Future<String> enableSteps() async =>
      (await channel.invokeMethod<String>('enableSteps')) ?? 'unavailable';
  Future<String> enableRoute() async =>
      (await channel.invokeMethod<String>('enableRoute')) ?? 'permission';
  Future<bool> isGpsEnabled() async =>
      await channel.invokeMethod<bool>('isGpsEnabled') ?? false;
  Future<void> openLocationSettings() =>
      channel.invokeMethod<void>('openLocationSettings');
  Future<void> openWalkNotificationSettings() =>
      channel.invokeMethod<void>('openWalkNotificationSettings');
  Future<bool> openExactAlarmSettings() async =>
      await channel.invokeMethod<bool>('openExactAlarmSettings') ?? false;
  Future<void> openMapAttribution() async =>
      channel.invokeMethod<void>('openMapAttribution');
  Future<void> refreshWidget() async =>
      channel.invokeMethod<void>('refreshWidget');
  Future<void> openReleases() async =>
      channel.invokeMethod<void>('openReleases');
  Future<bool> notifyAchievement(WalkAchievement achievement) async =>
      await channel.invokeMethod<bool>('notifyAchievement', {
        'id': achievement.id,
        'title': achievement.title,
        'description': achievement.description,
      }) ??
      false;
  Future<void> configureAchievementNotifications() async =>
      channel.invokeMethod<void>('configureAchievementNotifications');
  Future<bool> pinWidget() async =>
      (await channel.invokeMethod<bool>('pinWidget')) ?? false;
  Future<String?> pendingAction() async =>
      channel.invokeMethod<String>('pendingAction');
  void listenActions(void Function(String) onAction) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAction' && call.arguments is String) {
        onAction(call.arguments as String);
      }
    });
  }

  Future<bool> exportFile(String text, String mime, String name) async =>
      (await channel.invokeMethod<bool>('exportFile', {
        'text': text,
        'mime': mime,
        'name': name,
      })) ??
      false;
  Future<String?> importFile() async =>
      channel.invokeMethod<String>('importFile');
}
