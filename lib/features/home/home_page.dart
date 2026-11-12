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
                SizedBox(height: active == null ? 27 : 14),
                Text(
                  now.hour < 12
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
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: active == null ? 25 : 16),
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
          if (ref.read(repositoryProvider).platformWarning != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                ref.read(repositoryProvider).platformWarning!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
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
          _StepsTile(walk: walk, reading: reading),
          if (walk.recordRoute) ...[
            const SizedBox(height: 10),
            _RouteStatus(walk: walk, reading: reading),
          ],
          const SizedBox(height: 20),
          if (timer != null) ...[
            WalkProgress(goal: WalkGoal.forWalk(walk, timer.elapsedMs)),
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

class _StepsTile extends ConsumerWidget {
  const _StepsTile({required this.walk, required this.reading});
  final WalkEntry walk;
  final ClockReading? reading;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = reading == null ? walk.steps : measuredSteps(walk, reading!);
    final partial = reading == null
        ? walk.stepsPartial
        : measuredStepsPartial(walk, reading!);
    final status = reading?.stepStatus ?? 'unknown';
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 350,
      ),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(15),
            ),
            child: MotionIcon(
              icon: Icons.directions_walk_rounded,
              identity: steps,
              color: color,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: Duration(
                    milliseconds: MediaQuery.disableAnimationsOf(context)
                        ? 0
                        : 250,
                  ),
                  child: Text(
                    steps == null
                        ? '—'
                        : NumberFormat.decimalPattern('ru').format(steps),
                    key: ValueKey(steps),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  partial ? 'Шаги · частично' : 'Шаги за прогулку',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (status == 'no_sensor')
                  const Text(
                    'Нет датчика шагов',
                    style: TextStyle(fontSize: 11),
                  ),
              ],
            ),
          ),
          if (status != 'enabled' && status != 'no_sensor')
            TextButton(
              onPressed: () async {
                try {
                  final result = await ref.read(bridgeProvider).enableSteps();
                  if (context.mounted && result != 'enabled') {
                    showMessage(
                      context,
                      result == 'no_sensor' ? 'На телефоне нет датчика шагов' : 'Разрешите распознавание физической активности в настройках Android',
                    );
                  }
                } catch (e) {
                  if (context.mounted) showMessage(context, readableError(e));
                }
              },
              child: const Text('Включить'),
            ),
        ],
      ),
    );
  }
}
