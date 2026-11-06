import '../models/walk.dart';

enum StatsPeriod { day, week, month, year, all }

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
String dateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

class StatsWindow {
  const StatsWindow(this.start, this.end);
  final DateTime? start, end;
  factory StatsWindow.forPeriod(StatsPeriod period, DateTime anchor) {
    final day = dateOnly(anchor);
    return switch (period) {
      StatsPeriod.day => StatsWindow(
        day,
        DateTime(day.year, day.month, day.day + 1),
      ),
      StatsPeriod.week => StatsWindow(
        DateTime(day.year, day.month, day.day - day.weekday + 1),
        DateTime(day.year, day.month, day.day + 8 - day.weekday),
      ),
      StatsPeriod.month => StatsWindow(
        DateTime(day.year, day.month),
        DateTime(day.year, day.month + 1),
      ),
      StatsPeriod.year => StatsWindow(
        DateTime(day.year),
        DateTime(day.year + 1),
      ),
      StatsPeriod.all => const StatsWindow(null, null),
    };
  }
  bool includes(WalkEntry walk) =>
      walk.isCompleted &&
      (start == null || walk.localStartDate.compareTo(dateKey(start!)) >= 0) &&
      (end == null || walk.localStartDate.compareTo(dateKey(end!)) < 0);
}

class WalkStats {
  WalkStats(Iterable<WalkEntry> source, StatsWindow window)
    : walks = source.where(window.includes).toList();
  final List<WalkEntry> walks;
  int get count => walks.length;
  int get totalMs => walks.fold(0, (sum, w) => sum + w.durationMs);
  int get averageMs => count == 0 ? 0 : (totalMs / count).round();
  int get longestMs =>
      walks.fold(0, (best, w) => w.durationMs > best ? w.durationMs : best);
  int get activeDays => walks.map((w) => w.localStartDate).toSet().length;
  Map<String, int> get byDay {
    final result = <String, int>{};
    for (final w in walks) {
      result.update(
        w.localStartDate,
        (v) => v + w.durationMs,
        ifAbsent: () => w.durationMs,
      );
    }
    return result;
  }

  Map<String, int> get byMonth {
    final result = <String, int>{};
    for (final w in walks) {
      final key = w.localStartDate.substring(0, 7);
      result.update(key, (v) => v + w.durationMs, ifAbsent: () => w.durationMs);
    }
    return result;
  }

  String? get bestDay => _best(byDay);
  String? get bestMonth => _best(byMonth);
  static String? _best(Map<String, int> values) {
    final entries = values.entries.toList()
      ..sort(
        (a, b) => b.value == a.value
            ? a.key.compareTo(b.key)
            : b.value.compareTo(a.value),
      );
    return entries.isEmpty ? null : entries.first.key;
  }
}

String walkTypeLabel(String type) => switch (type) {
  'morning' => 'Утренняя',
  'evening' => 'Вечерняя',
  _ => 'Другая',
};
String timerText(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${(seconds ~/ 3600).toString().padLeft(2, '0')}:${(seconds ~/ 60 % 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String durationText(int ms) {
  final minutes = ms ~/ 60000, hours = minutes ~/ 60;
  if (hours > 0) return '$hours ч ${minutes % 60} мин';
  if (minutes > 0) return '$minutes мин';
  return '${ms ~/ 1000} с';
}
