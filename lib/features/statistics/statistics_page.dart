import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import 'places_statistics_panel.dart';
import 'week_summary_card.dart';

class StatisticsPage extends ConsumerStatefulWidget {
  const StatisticsPage({super.key});
  @override
  ConsumerState<StatisticsPage> createState() => _StatisticsState();
}

class _StatisticsState extends ConsumerState<StatisticsPage> {
  StatsPeriod period = StatsPeriod.week;
  DateTime anchor = DateTime.now();
  DateTime shift(int direction) => switch (period) {
    StatsPeriod.day => DateTime(
      anchor.year,
      anchor.month,
      anchor.day + direction,
    ),
    StatsPeriod.week => DateTime(
      anchor.year,
      anchor.month,
      anchor.day + 7 * direction,
    ),
    StatsPeriod.month => DateTime(anchor.year, anchor.month + direction),
    StatsPeriod.year => DateTime(anchor.year + direction),
    StatsPeriod.all => anchor,
  };
  String title(StatsWindow window) => switch (period) {
    StatsPeriod.day => DateFormat('d MMMM yyyy', 'ru').format(anchor),
    StatsPeriod.week =>
      '${DateFormat('d MMM', 'ru').format(window.start!)} — ${DateFormat('d MMM yyyy', 'ru').format(DateTime(window.end!.year, window.end!.month, window.end!.day - 1))}',
    StatsPeriod.month => DateFormat('LLLL yyyy', 'ru').format(anchor),
    StatsPeriod.year => '${anchor.year} год',
    StatsPeriod.all => 'Вся история прогулок',
  };
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Итоги и статистика')),
      body: ref
          .watch(walksProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(readableError(e))),
            data: (all) {
              final window = StatsWindow.forPeriod(period, anchor),
                  stats = WalkStats(all, StatsWindow.forPeriod(period, anchor));
              final previous = WalkStats(
                all,
                StatsWindow.forPeriod(period, shift(-1)),
              );
              final labels = <String>[], values = <int>[];
              if (period == StatsPeriod.day) {
                for (var h = 0; h < 24; h++) {
                  labels.add('$h');
                  values.add(
                    stats.walks
                        .where((w) => w.localStart.hour == h)
                        .fold(0, (v, w) => v + w.durationMs),
                  );
                }
              } else if (period == StatsPeriod.week ||
                  period == StatsPeriod.month) {
                final count = period == StatsPeriod.week
                    ? 7
                    : DateTime(anchor.year, anchor.month + 1, 0).day;
                for (var i = 0; i < count; i++) {
                  final day = DateTime(
                    window.start!.year,
                    window.start!.month,
                    window.start!.day + i,
                  );
                  labels.add(
                    period == StatsPeriod.week
                        ? DateFormat('E', 'ru').format(day)
                        : '${day.day}',
                  );
                  values.add(stats.byDay[dateKey(day)] ?? 0);
                }
              } else {
                final first = period == StatsPeriod.year
                    ? DateTime(anchor.year)
                    : DateTime(DateTime.now().year, DateTime.now().month - 11);
                for (var i = 0; i < 12; i++) {
                  final month = DateTime(first.year, first.month + i);
                  labels.add(
                    DateFormat('MMM', 'ru').format(month).replaceAll('.', ''),
                  );
                  values.add(
                    stats.byMonth[dateKey(month).substring(0, 7)] ?? 0,
                  );
                }
              }
              final bestKey =
                  period == StatsPeriod.year || period == StatsPeriod.all
                  ? stats.bestMonth
                  : stats.bestDay;
              final best = bestKey == null
                  ? 'Пока нет данных'
                  : DateFormat(
                      period == StatsPeriod.year || period == StatsPeriod.all
                          ? 'LLLL yyyy'
                          : 'd MMMM',
                      'ru',
                    ).format(
                      DateTime.parse(
                        bestKey.length == 7 ? '$bestKey-01' : bestKey,
                      ),
                    );
              final yearGroups = <String, List<WalkEntry>>{};
              for (final w in all.where((w) => w.isCompleted)) {
                yearGroups
                    .putIfAbsent(w.localStartDate.substring(0, 4), () => [])
                    .add(w);
              }
              final years = yearGroups.keys.toList()
                ..sort((a, b) => b.compareTo(a));
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final pair in [
                          (StatsPeriod.day, 'День'),
                          (StatsPeriod.week, 'Неделя'),
                          (StatsPeriod.month, 'Месяц'),
                          (StatsPeriod.year, 'Год'),
                          (StatsPeriod.all, 'Всё время'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(pair.$2),
                              selected: period == pair.$1,
                              onSelected: (_) =>
                                  setState(() => period = pair.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      if (period != StatsPeriod.all)
                        IconButton(
                          tooltip: 'Предыдущий период',
                          onPressed: () => setState(() => anchor = shift(-1)),
                          icon: const Icon(Icons.chevron_left),
                        ),
                      Expanded(
                        child: Text(
                          title(window),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (period != StatsPeriod.all)
                        IconButton(
                          tooltip: 'Следующий период',
                          onPressed: () => setState(() => anchor = shift(1)),
                          icon: const Icon(Icons.chevron_right),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (period == StatsPeriod.week)
                    WeekSummaryCard(
                      stats: stats,
                      previous: previous,
                      window: window,
                      places: ref.watch(placesProvider).asData?.value ?? [],
                      settings: ref.watch(settingsProvider).asData?.value ?? {},
                    )
                  else
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Время вместе',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            durationText(stats.totalMs),
                            style: Theme.of(context).textTheme.headlineLarge
                                ?.copyWith(fontSize: 36),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${stats.count} прогулок',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          if (period != StatsPeriod.all)
                            Padding(
                              padding: const EdgeInsets.only(top: 13),
                              child: Text(
                                previous.totalMs == 0
                                    ? (previous.count == 0
                                          ? 'В предыдущем периоде прогулок не было'
                                          : 'В предыдущем периоде: ${durationText(previous.totalMs)}')
                                    : '${stats.totalMs >= previous.totalMs ? '+' : ''}${((stats.totalMs - previous.totalMs) / previous.totalMs * 100).round()}% к предыдущему периоду',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  Panel(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Metric(
                                'Средняя',
                                durationText(stats.averageMs),
                                icon: Icons.timelapse_outlined,
                              ),
                            ),
                            Expanded(
                              child: Metric(
                                'Самая длинная',
                                durationText(stats.longestMs),
                                icon: Icons.route_outlined,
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
                                'Дней с прогулками',
                                '${stats.activeDays}',
                              ),
                            ),
                            Expanded(
                              child: Metric(
                                period == StatsPeriod.year ||
                                        period == StatsPeriod.all
                                    ? 'Активный месяц'
                                    : 'Активный день',
                                best,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SectionHeading(
                    period == StatsPeriod.year || period == StatsPeriod.all
                        ? 'По месяцам'
                        : 'Ритм прогулок',
                  ),
                  Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          period == StatsPeriod.all
                              ? 'Последние 12 месяцев · минуты'
                              : 'Продолжительность · минуты',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 180,
                          child: _DurationChart(values: values, labels: labels),
                        ),
                        if (stats.count == 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 15),
                            child: Text(
                              'В этом периоде ещё нет сохранённых прогулок.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (stats.walks.any((w) => w.steps != null)) ...[
                    const SectionHeading('Шаги'),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Metric(
                            'За выбранный период',
                            NumberFormat.decimalPattern('ru').format(
                              stats.walks.fold<int>(
                                0,
                                (sum, w) => sum + (w.steps ?? 0),
                              ),
                            ),
                            icon: Icons.directions_walk_rounded,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'С данными: ${stats.walks.where((w) => w.steps != null).length} из ${stats.count} прогулок${stats.walks.any((w) => w.stepsPartial) ? ' · есть неполные показания' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                  PlacesStatisticsPanel(walks: stats.walks),
                  if (stats.byDay.isNotEmpty) ...[
                    const SectionHeading('По дням'),
                    Panel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          for (final entry
                              in (stats.byDay.entries.toList()
                                    ..sort((a, b) => b.key.compareTo(a.key)))
                                  .take(31))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      DateFormat(
                                        'd MMMM yyyy',
                                        'ru',
                                      ).format(DateTime.parse(entry.key)),
                                    ),
                                  ),
                                  Text(
                                    durationText(entry.value),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if ((period == StatsPeriod.year ||
                          period == StatsPeriod.all) &&
                      years.isNotEmpty) ...[
                    const SectionHeading('Сравнение по годам'),
                    Panel(
                      child: Column(
                        children: [
                          for (final year in years)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      year,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  Text(
                                    '${yearGroups[year]!.length} прогулок · ${durationText(yearGroups[year]!.fold(0, (v, w) => v + w.durationMs))}',
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
    );
  }
}

class _DurationChart extends StatelessWidget {
  const _DurationChart({required this.values, required this.labels});
  final List<int> values;
  final List<String> labels;
  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold<int>(0, math.max) / 60000;
    final maxY = math.max(5.0, (maxValue / 5).ceil() * 5.0);
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'Длительность прогулок: ${values.map(durationText).join(', ')}',
      child: BarChart(
        BarChartData(
          minY: 0,
          maxY: maxY * 1.15,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(enabled: false),
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 4,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: Theme.of(context).dividerColor, strokeWidth: 1),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (value, meta) {
                  final i = value.round();
                  if (i < 0 || i >= labels.length) {
                    return const SizedBox.shrink();
                  }
                  if (labels.length > 12 &&
                      i % 5 != 0 &&
                      i != labels.length - 1) {
                    return const SizedBox.shrink();
                  }
                  if (labels.length == 12 && i % 2 != 0 && i != 11) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      labels[i],
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: List.generate(
            values.length,
            (i) => BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: values[i] / 60000,
                  width: values.length > 20
                      ? 5
                      : values.length > 10
                      ? 10
                      : 18,
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ),
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 450,
        ),
        curve: Curves.easeOutCubic,
      ),
    );
  }
}
