import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/walk_clock.dart';
import '../../domain/services/walk_goal.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import '../walking/walk_flows.dart';
import '../walking/route_card.dart';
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
              padding: EdgeInsets.fromLTRB(
                20,
                active == null ? 20 : 10,
                20,
                28,
              ),
              children: [
                Row(
                  children: [
                    Container(
                      width: active == null ? 38 : 28,
                      height: active == null ? 38 : 28,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: .13),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.pets_outlined,
                        size: active == null ? 21 : 17,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'DogWalk',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: active == null ? 27 : 14),
                Text(
                  active != null
                      ? '${walkTypeLabel(active.walkType)} прогулка'
                      : now.hour < 12
                      ? 'Доброе утро'
                      : now.hour < 18
                      ? 'Добрый день'
                      : 'Добрый вечер',
                  style: active == null
                      ? Theme.of(context).textTheme.headlineLarge
                      : Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  DateFormat('EEEE, d MMMM', 'ru').format(now),
                  style:
                      (active == null
                              ? Theme.of(context).textTheme.bodyLarge
                              : Theme.of(context).textTheme.bodySmall)
                          ?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                ),
                SizedBox(height: active == null ? 25 : 8),
                if (active != null)
                  _ActiveCard(active)
                else if (draft != null)
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Прогулка на паузе',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          durationText(draft.durationMs),
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Можно продолжить или сохранить результат.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () =>
                                resumeWalk(context, ref, id: draft.id),
                            child: const Text('Продолжить прогулку'),
                          ),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: () =>
                                context.push('/walk/${draft.id}/edit'),
                            child: const Text('Сохранить результат'),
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
                        PlaceIcon(
                          iconKey: 'paw',
                          size: 36,
                          colorArgb: Theme.of(context).colorScheme.primary
                              .toARGB32(),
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
    final reading = ref.watch(clockProvider).asData?.value;
    final timer = reading == null ? null : measureWalk(walk, reading);
    final place = (ref.watch(placesProvider).asData?.value ?? [])
        .where((p) => p.id == walk.placeId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/places'),
            icon: PlaceIcon(
              iconKey: place?.iconKey ?? 'pin',
              colorArgb: place?.colorArgb ?? 0xFFA8D890,
              size: 20,
            ),
            label: Text(
              walk.placeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Сейчас гуляем',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    'с ${DateFormat('HH:mm').format(walk.localStart)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (timer != null)
                WalkProgress(goal: WalkGoal.forWalk(walk, timer.elapsedMs))
              else
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (timer != null && qualityLabel(timer.quality).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    qualityLabel(timer.quality),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (ref.read(repositoryProvider).platformWarning != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    ref.read(repositoryProvider).platformWarning!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const Divider(),
              const SizedBox(height: 16),
              _ActiveMetrics(walk: walk, reading: reading),
              if (walk.recordRoute) ...[
                const SizedBox(height: 10),
                _RouteStatus(walk: walk, reading: reading),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: PressScale(
                      child: FilledButton.icon(
                        onPressed: () => finishWalk(context, ref),
                        icon: const Icon(Icons.stop_rounded, size: 18),
                        label: const Text('Завершить прогулку'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Приостановить прогулку',
                    onPressed: () async {
                      try {
                        await ref.read(repositoryProvider).stop();
                      } catch (error) {
                        if (context.mounted) {
                          showMessage(context, readableError(error));
                        }
                      }
                    },
                    icon: const Icon(Icons.pause_rounded),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(50, 54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (walk.recordRoute) RouteCard(walk: walk),
      ],
    );
  }
}

class _RouteStatus extends ConsumerWidget {
  const _RouteStatus({required this.walk, required this.reading});
  final WalkEntry walk;
  final ClockReading? reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status =
        reading?.routeWalkId == walk.id &&
            reading?.routeToken == walk.trackingToken
        ? reading?.routeStatus
        : 'waiting';
    final label = switch (status) {
      'recording' => 'Маршрут записывается',
      'searching' => 'Поиск сигнала GPS',
      'full' => 'Достигнут предел записи маршрута',
      'storage' => 'Не удалось записать точку GPS',
      _ => 'GPS ожидает разрешения или включения',
    };
    return Row(
      children: [
        const Icon(Icons.route_outlined, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        if (status == 'waiting')
          TextButton(
            onPressed: () async {
              final bridge = ref.read(bridgeProvider);
              try {
                final result = await bridge.enableRoute();
                if (result == 'enabled') {
                  await bridge.refreshWidget();
                } else if (context.mounted) {
                  showMessage(
                    context,
                    result == 'gps_off'
                        ? 'Включи геолокацию в Android'
                        : 'Разреши точную геопозицию в настройках Android',
                  );
                }
              } catch (error) {
                if (context.mounted) showMessage(context, readableError(error));
              }
            },
            child: const Text('Включить'),
          ),
      ],
    );
  }
}

class _ActiveMetrics extends ConsumerWidget {
  const _ActiveMetrics({required this.walk, required this.reading});
  final WalkEntry walk;
  final ClockReading? reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = reading == null ? walk.steps : measuredSteps(walk, reading!);
    final partial = reading == null
        ? walk.stepsPartial
        : measuredStepsPartial(walk, reading!);
    final route = walk.recordRoute
        ? ref.watch(liveWalkRouteProvider(walk.id)).asData?.value
        : null;
    final metrics = route?.metrics;
    final distance = metrics == null || metrics.meters == 0
        ? '—'
        : metrics.meters < 1000
        ? '${metrics.meters.round()} м'
        : '${NumberFormat('0.0', 'ru').format(metrics.meters / 1000)} км';
    final pace = metrics != null && metrics.meters > 0
        ? (metrics.milliseconds / metrics.meters).round()
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Metric(
                partial ? 'Шаги · частично' : 'Шаги',
                steps == null
                    ? '—'
                    : NumberFormat.decimalPattern('ru').format(steps),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Metric('Расстояние', distance)),
            const SizedBox(width: 10),
            Expanded(
              child: Metric(
                'Мин/км',
                pace == null
                    ? '—'
                    : '${pace ~/ 60}:${(pace % 60).toString().padLeft(2, '0')}',
              ),
            ),
          ],
        ),
        if (reading?.stepStatus == 'no_sensor')
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Нет датчика шагов', style: TextStyle(fontSize: 11)),
          ),
        if (reading?.stepStatus == 'permission')
          TextButton.icon(
            onPressed: () async {
              try {
                final result = await ref.read(bridgeProvider).enableSteps();
                if (context.mounted && result != 'enabled') {
                  showMessage(
                    context,
                    'Разрешите распознавание физической активности в настройках Android',
                  );
                }
              } catch (error) {
                if (context.mounted) showMessage(context, readableError(error));
              }
            },
            icon: const Icon(Icons.directions_walk_outlined, size: 16),
            label: const Text('Включить шаги'),
          ),
      ],
    );
  }
}
