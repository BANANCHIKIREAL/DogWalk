import '../models/walk.dart';

class ClockReading {
  const ClockReading({
    required this.wallMs,
    required this.monoMs,
    required this.bootCount,
    required this.timezoneId,
    required this.offsetMinutes,
    this.stepWalkId,
    this.stepToken,
    this.steps,
    this.stepsPartial = false,
    this.stepStatus = 'unknown',
    this.routeWalkId,
    this.routeToken,
    this.routeStatus,
  });
  final int wallMs, monoMs, bootCount, offsetMinutes;
  final String timezoneId;
  final String? stepWalkId, stepToken;
  final int? steps;
  final bool stepsPartial;
  final String stepStatus;
  final String? routeWalkId, routeToken, routeStatus;
  DateTime get civil => DateTime.fromMillisecondsSinceEpoch(
    wallMs + offsetMinutes * 60000,
    isUtc: true,
  );
  String get localDate => civil.toIso8601String().substring(0, 10);
}

abstract interface class ClockSource {
  Future<ClockReading> read();
}

class TimerReading {
  const TimerReading(this.elapsedMs, this.quality);
  final int elapsedMs;
  final String quality;
}

TimerReading measureWalk(WalkEntry walk, ClockReading now) {
  if (!walk.isActive) return TimerReading(walk.durationMs, walk.timeQuality);
  if (walk.bootCount >= 0 &&
      walk.bootCount == now.bootCount &&
      now.monoMs >= walk.anchorMonoMs) {
    final delta = now.monoMs - walk.anchorMonoMs;
    final wallDrift = now.wallMs - walk.checkpointWallMs - delta;
    final quality = wallDrift.abs() > 5000 && walk.timeQuality == 'precise'
        ? 'clock_changed'
        : walk.timeQuality;
    return TimerReading(walk.accumulatedMs + delta, quality);
  }
  if (walk.bootCount >= 0 &&
      now.bootCount >= 0 &&
      walk.bootCount != now.bootCount) {
    final gap = now.wallMs - walk.checkpointWallMs;
    return TimerReading(
      walk.accumulatedMs + (gap < 0 ? 0 : gap),
      gap < 0 ? 'needs_review' : 'reboot_estimate',
    );
  }
  final delta = now.monoMs - walk.anchorMonoMs;
  return TimerReading(
    walk.accumulatedMs + (delta < 0 ? 0 : delta),
    'needs_review',
  );
}

int? measuredSteps(WalkEntry walk, ClockReading now) {
  if (now.stepWalkId == walk.id &&
      now.stepToken == walk.trackingToken &&
      now.steps != null) {
    final sensor = now.steps!;
    return sensor > (walk.steps ?? 0) ? sensor : (walk.steps ?? 0);
  }
  return walk.steps;
}

bool measuredStepsPartial(WalkEntry walk, ClockReading now) =>
    walk.stepsPartial ||
    (now.stepWalkId == walk.id &&
        now.stepToken == walk.trackingToken &&
        now.stepsPartial);
