import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _CalendarState();
}

class _CalendarState extends ConsumerState<CalendarPage> {
  DateTime selected = dateOnly(DateTime.now());
  late DateTime month = DateTime(selected.year, selected.month);
  Future<void> chooseYear() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (date != null && mounted) {
      setState(() {
        selected = date;
        month = DateTime(date.year, date.month);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(walksProvider).asData?.value ?? [];
    final completed = all.where((w) => w.isCompleted).toList();
    final counts = <String, int>{};
    for (final w in completed) {
      counts.update(w.localStartDate, (n) => n + 1, ifAbsent: () => 1);
    }
    final walks = completed
        .where((w) => w.localStartDate == dateKey(selected))
        .toList();
    final offset = (DateTime(month.year, month.month).weekday - 1);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(title: const Text('Календарь')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Panel(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Предыдущий месяц',
                      onPressed: () => setState(
                        () => month = DateTime(month.year, month.month - 1),
                      ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: chooseYear,
                        child: Text(
                          DateFormat('LLLL yyyy', 'ru').format(month),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Следующий месяц',
                      onPressed: () => setState(
                        () => month = DateTime(month.year, month.month + 1),
                      ),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final label in [
                      'ПН',
                      'ВТ',
                      'СР',
                      'ЧТ',
                      'ПТ',
                      'СБ',
                      'ВС',
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: offset + days,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 3,
                  ),
                  itemBuilder: (context, index) {
                    if (index < offset) return const SizedBox.shrink();
                    final date = DateTime(
                      month.year,
                      month.month,
                      index - offset + 1,
                    );
                    final key = dateKey(date);
                    final chosen = key == dateKey(selected);
                    final hasWalks = (counts[key] ?? 0) > 0;
                    return Semantics(
                      label:
                          '${DateFormat('d MMMM', 'ru').format(date)}, ${counts[key] ?? 0} прогулок',
                      button: true,
                      selected: chosen,
                      child: InkWell(
                        onTap: () => setState(() => selected = date),
                        borderRadius: BorderRadius.circular(13),
                        child: Container(
                          decoration: BoxDecoration(
                            color: chosen ? accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${date.day}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: chosen
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: chosen
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: hasWalks
                                      ? (chosen
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .onPrimary
                                            : accent)
                                      : Colors.transparent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          SectionHeading(DateFormat('d MMMM', 'ru').format(selected)),
          if (walks.isEmpty)
            const EmptyState(
              icon: Icons.calendar_today_outlined,
              title: 'В этот день записей нет',
              message: 'Здесь будут прогулки, начавшиеся в выбранную дату.',
            )
          else
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Metric('Прогулок', '${walks.length}')),
                      Expanded(
                        child: Metric(
                          'Всего',
                          durationText(
                            walks.fold(0, (n, w) => n + w.durationMs),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  for (final walk in walks)
                    WalkTile(
                      walk,
                      onTap: () => context.push('/walk/${walk.id}'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
