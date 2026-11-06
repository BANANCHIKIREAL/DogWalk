import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/walk_clock.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import '../walking/walk_flows.dart';
import '../../shared/widgets/walk_progress.dart';
import '../../shared/widgets/place_icon.dart';
import '../../shared/widgets/motion.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(clockProvider.select((c) => c.asData?.value.localDate));
    final async = ref.watch(walksProvider);
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Text('Не удалось прочитать историю: ${readableError(e)}'),
          ),
          data: (walks) {
            final active = walks.where((w) => w.isActive).firstOrNull;
            final draft = walks.where((w) => w.finishDraft).firstOrNull;
            final today = WalkStats(
              walks,
              StatsWindow.forPeriod(StatsPeriod.day, now),
            );
            final recent = walks.where((w) => w.isCompleted).take(3).toList();
            final morning = today.walks
                .where((w) => w.walkType == 'morning')
                .fold(0, (v, w) => v + w.durationMs);
            final evening = today.walks
                .where((w) => w.walkType == 'evening')
                .fold(0, (v, w) => v + w.durationMs);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.pets_outlined,
                        size: 21,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'DOGWALK',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 27),
                Text(
                  now.hour < 12
                      ? 'Доброе утро'
                      : now.hour < 18
                      ? 'Добрый день'
                      : 'Добрый вечер',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  DateFormat('EEEE, d MMMM', 'ru').format(now),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 25),
                if (active != null)
                  _ActiveCard(active)
                else if (draft != null)
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Прогулка завершена',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          durationText(draft.durationMs),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Сохраните место и впечатления о прогулке.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () =>
                                context.push('/walk/${draft.id}/edit'),
                            child: const Text('Продолжить сохранение'),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.wb_sunny_outlined,
                          size: 30,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Время прогуляться!',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 9),
                        Text(
                          'Свежий воздух и немного времени вместе.',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 26),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => beginWalk(context, ref),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Начать прогулку'),
                          ),
                        ),
                      ],
                    ),
                  ),
                SectionHeading(
                  'Сегодня',
                  trailing: TextButton(
                    onPressed: () => context.go('/statistics'),
                    child: const Text('Все итоги'),
                  ),
                ),
                Panel(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Metric(
                              'Прогулок',
                              '${today.count}',
                              icon: Icons.pets_outlined,
                            ),
                          ),
                          Expanded(
                            child: Metric(
                              'Вместе',
                              durationText(today.totalMs),
                              icon: Icons.schedule_outlined,
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Divider(),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Metric(
                              'Утром',
                              morning == 0
                                  ? 'Ещё не гуляли'
                                  : durationText(morning),
                            ),
                          ),
                          Expanded(
                            child: Metric(
                              'Вечером',
                              evening == 0
                                  ? 'Ещё не гуляли'
                                  : durationText(evening),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SectionHeading(
                  'Последние прогулки',
                  trailing: TextButton(
                    onPressed: () => context.go('/history'),
                    child: const Text('История'),
                  ),
                ),
                if (recent.isEmpty)
                  const EmptyState(
                    icon: Icons.route_outlined,
                    title: 'Первая прогулка впереди',
                    message: 'Завершённые прогулки появятся здесь и сохранятся на телефоне.',
                  )
                else
                  Panel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 3,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < recent.length; i++) ...[
                          WalkTile(
                            recent[i],
                            onTap: () => context.push('/walk/${recent[i].id}'),
                          ),
                          if (i < recent.length - 1) const Divider(),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ActiveCard extends ConsumerWidget {
  const _ActiveCard(this.walk);
  final WalkEntry walk;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider);
    final reading = now.asData?.value;
    final timer = reading == null ? null : measureWalk(walk, reading);
    final place = (ref.watch(placesProvider).asData?.value ?? [])
        .where((p) => p.id == walk.placeId)
        .firstOrNull;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlaceIcon(
                iconKey: place?.iconKey ?? 'paw',
                colorArgb: place?.colorArgb ?? 0xFF718C79,
                animate: true,
                size: 26,
              ),
              const SizedBox(width: 8),
              Text(
                'Сейчас гуляем',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 22),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              timer == null ? '··:··:··' : timerText(timer.elapsedMs),
              style: TextStyle(
                fontSize: 56,
                fontWeight: FontWeight.w400,
                letterSpacing: -2,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            '${walk.placeName} · с ${DateFormat('HH:mm').format(walk.localStart)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (timer != null && qualityLabel(timer.quality).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                qualityLabel(timer.quality),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 24),
          if (timer != null) ...[
            WalkProgress(
              elapsedMs: timer.elapsedMs,
              color: place == null ? null : Color(place.colorArgb),
            ),
            const SizedBox(height: 24),
          ],
          SizedBox(
            width: double.infinity,
            child: PressScale(
              child: FilledButton.icon(
                onPressed: () => finishWalk(context, ref),
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Завершить прогулку'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
