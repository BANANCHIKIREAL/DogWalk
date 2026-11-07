import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/services/walk_achievements.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import '../../shared/widgets/motion.dart';

class AchievementsPage extends ConsumerWidget {
  const AchievementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('Достижения'),
      actions: [
        IconButton(
          tooltip: 'Уведомления о достижениях',
          icon: const Icon(Icons.notifications_outlined),
          onPressed: () async {
            final repository = ref.read(repositoryProvider);
            try {
              await ref
                  .read(bridgeProvider)
                  .configureAchievementNotifications();
              await repository.deliverAchievements();
            } catch (error) {
              if (context.mounted) showMessage(context, readableError(error));
            }
          },
        ),
      ],
    ),
    body: ref
        .watch(walksProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text(readableError(error))),
          data: (walks) {
            final settings = ref.watch(settingsProvider).asData?.value ?? {};
            final stats = WalkStats(walks, const StatsWindow(null, null));
            final progress = achievementProgress(stats);
            final badges = [
              for (final goal in WalkAchievement.catalog)
                (
                  goal: goal,
                  current: progress[goal.metric]!,
                  earned:
                      settings.containsKey(goal.settingKey) ||
                      progress[goal.metric]! >= goal.target,
                ),
            ];
            final earned = badges.where((badge) => badge.earned).toList();
            final locked = badges.where((badge) => !badge.earned).toList()
              ..sort(
                (a, b) => (b.current / b.goal.target).compareTo(
                  a.current / a.goal.target,
                ),
              );
            final colors = Theme.of(context).colorScheme;
            final type = Theme.of(context).textTheme;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
              children: [
                Reveal(
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF233B31), Color(0xFF456A53)],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Коллекция наград',
                                style: type.titleMedium?.copyWith(
                                  color: const Color(0xFFE3F0E6),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${earned.length} / ${badges.length}',
                                style: type.headlineLarge?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              LinearProgressIndicator(
                                value: earned.length / badges.length,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(6),
                                color: const Color(0xFFBDE7BA),
                                backgroundColor: Colors.white24,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        const Icon(
                          Icons.emoji_events_rounded,
                          color: Color(0xFFFFDB91),
                          size: 56,
                        ),
                      ],
                    ),
                  ),
                ),
                if (locked.isNotEmpty) ...[
                  const SectionHeading('Следующая цель'),
                  _MedalCard(
                    locked.first.goal,
                    locked.first.current,
                    false,
                    featured: true,
                  ),
                ],
                if (earned.isNotEmpty) ...[
                  const SectionHeading('Получено'),
                  for (final badge in earned)
                    _MedalCard(badge.goal, badge.current, true),
                ],
                if (locked.length > 1) ...[
                  const SectionHeading('Впереди'),
                  for (final badge in locked.skip(1))
                    _MedalCard(badge.goal, badge.current, false),
                ],
                const SectionHeading('Личные рекорды'),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Metric(
                        'Самая длинная прогулка',
                        durationText(stats.longestMs),
                        icon: Icons.timer_outlined,
                      ),
                      const SizedBox(height: 18),
                      Metric(
                        'Серия дней подряд',
                        '${progress[AchievementMetric.streak]}',
                        icon: Icons.local_fire_department_outlined,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Дней с прогулками · ${stats.activeDays}',
                        style: type.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (stats.bestDay != null)
                        Text(
                          'Самый активный день · ${stats.bestDay}',
                          style: type.bodyMedium,
                        ),
                      if (stats.bestMonth != null)
                        Text(
                          'Самый активный месяц · ${stats.bestMonth}',
                          style: type.bodyMedium,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
  );
}

class _MedalCard extends StatelessWidget {
  const _MedalCard(
    this.goal,
    this.current,
    this.earned, {
    this.featured = false,
  });
  final WalkAchievement goal;
  final int current;
  final bool earned, featured;

  @override
  Widget build(BuildContext context) {
    final (icon, accent) = switch (goal.metric) {
      AchievementMetric.walks => (Icons.pets_rounded, const Color(0xFF648A6E)),
      AchievementMetric.minutes => (
        Icons.emoji_events_rounded,
        const Color(0xFFB98644),
      ),
      AchievementMetric.longest => (
        Icons.timelapse_rounded,
        const Color(0xFF6789AA),
      ),
      AchievementMetric.streak => (
        Icons.local_fire_department_rounded,
        const Color(0xFFC67959),
      ),
      AchievementMetric.places => (
        Icons.explore_rounded,
        const Color(0xFF6B938F),
      ),
      AchievementMetric.steps => (
        Icons.directions_walk_rounded,
        const Color(0xFF927AB1),
      ),
    };
    final type = Theme.of(context).textTheme;
    final motion = !MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                color: accent.withValues(alpha: earned || featured ? .22 : .09),
                border: Border.all(color: accent.withValues(alpha: .22)),
              ),
              child: Center(
                child: MotionIcon(
                  icon: icon,
                  color: accent,
                  identity: (goal.id, earned),
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(goal.title, style: type.titleMedium),
                  const SizedBox(height: 3),
                  Text(goal.description, style: type.bodySmall),
                  if (!earned) ...[
                    const SizedBox(height: 8),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: (current / goal.target).clamp(0.0, 1.0),
                      ),
                      duration: Duration(milliseconds: motion ? 520 : 0),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(6),
                        color: accent,
                        backgroundColor: accent.withValues(alpha: .14),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('$current / ${goal.target}', style: type.bodySmall),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              earned ? Icons.verified_rounded : Icons.lock_outline_rounded,
              size: 19,
              color: accent,
            ),
          ],
        ),
      ),
    );
  }
}
