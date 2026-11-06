import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});
  @override
  ConsumerState<HistoryPage> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<HistoryPage> {
  final search = TextEditingController();
  DateTimeRange? range;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDateRange: range,
    );
    if (picked != null && mounted) setState(() => range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(walksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('История'),
        actions: [
          IconButton(
            tooltip: 'Календарь',
            onPressed: () => context.push('/calendar'),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton(
            tooltip: 'Добавить вручную',
            onPressed: () => context.push('/manual'),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(readableError(e))),
        data: (all) {
          final query = search.text.trim().toLowerCase();
          final walks = all
              .where(
                (w) =>
                    w.isCompleted &&
                    (query.isEmpty ||
                        w.placeName.toLowerCase().contains(query) ||
                        w.notes.toLowerCase().contains(query)) &&
                    (range == null ||
                        w.localStartDate.compareTo(dateKey(range!.start)) >=
                                0 &&
                            w.localStartDate.compareTo(dateKey(range!.end)) <=
                                0),
              )
              .toList();
          final groups = <String, List<WalkEntry>>{};
          for (final w in walks) {
            groups.putIfAbsent(w.localStartDate, () => []).add(w);
          }
          final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Найти место или комментарий',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close, size: 18),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: pickRange,
                    icon: const Icon(Icons.date_range_outlined, size: 18),
                    label: Text(
                      range == null
                          ? 'Период'
                          : '${DateFormat('dd.MM').format(range!.start)} — ${DateFormat('dd.MM.yy').format(range!.end)}',
                    ),
                  ),
                  if (range != null)
                    IconButton(
                      tooltip: 'Сбросить период',
                      onPressed: () => setState(() => range = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  const Spacer(),
                  Text(
                    '${walks.length} записей',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (walks.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: EmptyState(
                    icon: Icons.history_rounded,
                    title: all.where((w) => w.isCompleted).isEmpty
                        ? 'История начинается с прогулки'
                        : 'Ничего не найдено',
                    message: query.isNotEmpty || range != null
                        ? 'Попробуйте другое место или период.'
                        : 'Начните прогулку или добавьте уже состоявшуюся вручную.',
                    action: query.isEmpty && range == null
                        ? OutlinedButton(
                            onPressed: () => context.push('/manual'),
                            child: const Text('Добавить вручную'),
                          )
                        : null,
                  ),
                ),
              for (final day in days) ...[
                SectionHeading(
                  DateFormat('d MMMM yyyy', 'ru').format(DateTime.parse(day)),
                ),
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 3,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < groups[day]!.length; i++) ...[
                        WalkTile(
                          groups[day]![i],
                          onTap: () =>
                              context.push('/walk/${groups[day]![i].id}'),
                        ),
                        if (i < groups[day]!.length - 1) const Divider(),
                      ],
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
