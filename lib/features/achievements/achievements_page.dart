import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';

class AchievementsPage extends ConsumerWidget {
  const AchievementsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Достижения')),
    body: ref
        .watch(walksProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text(readableError(e))),
          data: (walks) {
            final stats = WalkStats(walks, const StatsWindow(null, null));
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Маленькие шаги, большая история',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Достижения появляются по вашим сохранённым прогулкам.',
                ),
                const SizedBox(height: 24),
                for (final badge in [
                  ('Первая прогулка', 1, stats.count, 'прогулок'),
                  ('Начало пути', 10, stats.count, 'прогулок'),
                  ('Активный хозяин', 50, stats.count, 'прогулок'),
                  ('Профессионал', 100, stats.count, 'прогулок'),
                  ('Марафонец', 600, stats.totalMs ~/ 60000, 'минут'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      child: Row(
                        children: [
                          Icon(
                            badge.$3 >= badge.$2
                                ? Icons.verified_outlined
                                : Icons.lock_outline,
                            color: badge.$3 >= badge.$2
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            size: 29,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  badge.$1,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${badge.$3} / ${badge.$2} ${badge.$4}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 10),
                                LinearProgressIndicator(
                                  value: (badge.$3 / badge.$2).clamp(0, 1),
                                  minHeight: 4,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SectionHeading('Личные рекорды'),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Metric(
                        'Самая длинная прогулка',
                        durationText(stats.longestMs),
                      ),
                      const SizedBox(height: 20),
                      Metric('Дней с прогулками', '${stats.activeDays}'),
                      const SizedBox(height: 20),
                      Metric(
                        'Самый активный день',
                        stats.bestDay ?? 'Ещё впереди',
                      ),
                      const SizedBox(height: 20),
                      Metric(
                        'Самый активный месяц',
                        stats.bestMonth ?? 'Ещё впереди',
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
