import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/models/place.dart';
import '../../domain/services/place_statistics.dart';
import '../../domain/services/walk_achievements.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/place_icon.dart';

class WeekSummaryCard extends StatelessWidget {
  const WeekSummaryCard({
    super.key,
    required this.stats,
    required this.previous,
    required this.window,
    required this.places,
    required this.settings,
  });

  final WalkStats stats, previous;
  final StatsWindow window;
  final List<WalkPlace> places;
  final Map<String, String> settings;

  @override
  Widget build(BuildContext context) {
    final from = dateKey(window.start!), until = dateKey(window.end!);
    final badges = WalkAchievement.catalog.where((goal) {
      final date = settings['achievement_date.${goal.id}'];
      return date != null &&
          date.compareTo(from) >= 0 &&
          date.compareTo(until) < 0;
    }).toList();
    final groups = statisticsByPlace(stats.walks, places)
      ..sort((a, b) {
        final count = b.count.compareTo(a.count);
        if (count != 0) return count;
        final time = b.totalMs.compareTo(a.totalMs);
        return time == 0 ? a.place.name.compareTo(b.place.name) : time;
      });
    final favorite = groups.firstOrNull;
    final recorded = stats.walks.where((walk) => walk.steps != null).toList();
    final steps = recorded.fold<int>(0, (sum, walk) => sum + walk.steps!);
    final type = Theme.of(context).textTheme;
    const ink = Color(0xFFF0FAF1), muted = Color(0xFFC3DAC9);
    final delta = stats.totalMs - previous.totalMs;
    return Reveal(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF243B32), Color(0xFF3C5D49)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_view_week_outlined,
                  color: muted,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Карточка недели',
                    style: type.titleMedium?.copyWith(color: ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              durationText(stats.totalMs),
              style: type.headlineLarge?.copyWith(color: ink),
            ),
            const SizedBox(height: 3),
            Text(
              'Прогулок ${stats.count} · дней на прогулках ${stats.activeDays}',
              style: type.bodySmall?.copyWith(color: muted),
            ),
            if (previous.count > 0 && delta != 0) ...[
              const SizedBox(height: 5),
              Text(
                '${delta > 0 ? '+' : '−'}${durationText(delta.abs())} к прошлой неделе',
                style: type.bodySmall?.copyWith(color: muted),
              ),
            ],
            const SizedBox(height: 15),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recorded.isEmpty
                        ? 'Шаги · пока нет показаний'
                        : '${NumberFormat.decimalPattern('ru').format(steps)} шагов',
                    style: type.titleMedium?.copyWith(color: ink),
                  ),
                  if (recorded.isNotEmpty &&
                      (recorded.length < stats.count ||
                          recorded.any((walk) => walk.stepsPartial)))
                    Text(
                      'Данные по ${recorded.length} из ${stats.count} прогулок',
                      style: type.bodySmall?.copyWith(color: muted),
                    ),
                  if (favorite != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        PlaceIcon(
                          iconKey: favorite.place.iconKey,
                          colorArgb: favorite.place.colorArgb,
                          size: 22,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Самое частое место · ${favorite.count}',
                                style: type.bodySmall?.copyWith(color: muted),
                              ),
                              Text(
                                favorite.place.name,
                                style: type.titleMedium?.copyWith(color: ink),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.emoji_events_outlined,
                  color: Color(0xFFFFD68A),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    badges.isEmpty
                        ? 'Новых наград на этой неделе пока нет'
                        : badges.map((goal) => goal.title).join(' · '),
                    style: type.bodyMedium?.copyWith(color: ink),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
