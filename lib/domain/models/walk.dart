class WalkEntry {
  const WalkEntry({
    required this.id,
    required this.startedAtUtcMs,
    required this.endedAtUtcMs,
    required this.localStartDate,
    required this.timezoneId,
    required this.startOffsetMinutes,
    required this.endOffsetMinutes,
    required this.walkType,
    required this.placeName,
    required this.notes,
    required this.status,
    required this.durationMs,
    required this.accumulatedMs,
    required this.anchorMonoMs,
    required this.checkpointWallMs,
    required this.bootCount,
    required this.timeQuality,
    required this.finishDraft,
    required this.createdAtMs,
    required this.updatedAtMs,
    required this.deletedAtMs,
    required this.deviceId,
    required this.version,
    this.placeId,
    this.steps,
    this.stepsPartial = false,
    this.trackingToken = '',
    this.recordRoute = false,
  });
  final String id, localStartDate, timezoneId, walkType, placeName, notes;
  final String status, timeQuality, deviceId;
  final String? placeId;
  final int? steps;
  final bool stepsPartial;
  final String trackingToken;
  final bool recordRoute;
  final int startedAtUtcMs, startOffsetMinutes, endOffsetMinutes;
  final int durationMs,
      accumulatedMs,
      anchorMonoMs,
      checkpointWallMs,
      bootCount;
  final int createdAtMs, updatedAtMs, version;
  final int? endedAtUtcMs, deletedAtMs;
  final bool finishDraft;
  bool get isActive => status == 'active' && deletedAtMs == null;
  bool get isCompleted =>
      status == 'completed' && !finishDraft && deletedAtMs == null;
  DateTime get localStart => DateTime.fromMillisecondsSinceEpoch(
    startedAtUtcMs + startOffsetMinutes * 60000,
    isUtc: true,
  );
  DateTime? get localEnd => endedAtUtcMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          endedAtUtcMs! + endOffsetMinutes * 60000,
          isUtc: true,
        );
  factory WalkEntry.fromSql(Map<String, dynamic> row) => WalkEntry(
    steps: row['steps'] as int?,
    stepsPartial: row['steps_partial'] == 1 || row['steps_partial'] == true,
    trackingToken: row['tracking_token'] as String? ?? '',
    recordRoute: row['record_route'] == 1 || row['record_route'] == true,
    id: row['id'] as String,
    startedAtUtcMs: row['started_at_utc_ms'] as int,
    endedAtUtcMs: row['ended_at_utc_ms'] as int?,
    localStartDate: row['local_start_date'] as String,
    timezoneId: row['timezone_id'] as String,
    startOffsetMinutes: row['start_offset_minutes'] as int,
    endOffsetMinutes: row['end_offset_minutes'] as int,
    walkType: row['walk_type'] as String,
    placeName: row['place_name'] as String,
    placeId: row['place_id'] as String?,
    notes: row['notes'] as String,
    status: row['status'] as String,
    durationMs: row['duration_ms'] as int,
    accumulatedMs: row['accumulated_ms'] as int,
    anchorMonoMs: row['anchor_mono_ms'] as int,
    checkpointWallMs: row['checkpoint_wall_ms'] as int,
    bootCount: row['boot_count'] as int,
    timeQuality: row['time_quality'] as String,
    finishDraft: row['finish_draft'] == 1 || row['finish_draft'] == true,
    createdAtMs: row['created_at_ms'] as int,
    updatedAtMs: row['updated_at_ms'] as int,
    deletedAtMs: row['deleted_at_ms'] as int?,
    deviceId: row['device_id'] as String,
    version: row['version'] as int,
  );
  Map<String, Object?> toSql() => {
    'steps': steps,
    'steps_partial': stepsPartial ? 1 : 0,
    'tracking_token': trackingToken,
    'record_route': recordRoute ? 1 : 0,
    'id': id,
    'user_id': null,
    'started_at_utc_ms': startedAtUtcMs,
    'ended_at_utc_ms': endedAtUtcMs,
    'local_start_date': localStartDate,
    'timezone_id': timezoneId,
    'start_offset_minutes': startOffsetMinutes,
    'end_offset_minutes': endOffsetMinutes,
    'walk_type': walkType,
    'place_name': placeName,
    'place_id': placeId,
    'notes': notes,
    'status': status,
    'duration_ms': durationMs,
    'accumulated_ms': accumulatedMs,
    'anchor_mono_ms': anchorMonoMs,
    'checkpoint_wall_ms': checkpointWallMs,
    'boot_count': bootCount,
    'time_quality': timeQuality,
    'finish_draft': finishDraft ? 1 : 0,
    'created_at_ms': createdAtMs,
    'updated_at_ms': updatedAtMs,
    'deleted_at_ms': deletedAtMs,
    'device_id': deviceId,
    'version': version,
    'sync_status': 'pending',
  };
}

class WalkEdit {
  const WalkEdit({
    required this.startedAtUtcMs,
    required this.endedAtUtcMs,
    required this.localStartDate,
    required this.timezoneId,
    required this.startOffsetMinutes,
    required this.endOffsetMinutes,
    required this.durationMs,
    required this.walkType,
    required this.placeName,
    required this.notes,
    required this.timeQuality,
    this.placeId,
  });
  final int startedAtUtcMs,
      endedAtUtcMs,
      startOffsetMinutes,
      endOffsetMinutes,
      durationMs;
  final String? placeId;
  final String localStartDate,
      timezoneId,
      walkType,
      placeName,
      notes,
      timeQuality;
}
