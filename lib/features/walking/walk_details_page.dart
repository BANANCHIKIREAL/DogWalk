import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import 'route_card.dart';

class WalkDetailsPage extends ConsumerWidget {
  const WalkDetailsPage({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(walksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Итоги прогулки'),
        leading: BackButton(onPressed: () => context.go('/history')),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(readableError(e))),
        data: (walks) {
          final walk = walks.where((w) => w.id == id).firstOrNull;
          if (walk == null) {
            return const Center(child: Text('Прогулка не найдена'));
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 30,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      walk.placeName,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      DateFormat('d MMMM yyyy', 'ru').format(walk.localStart),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(
                      timerText(walk.durationMs),
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(fontSize: 42),
                    ),
                    const SizedBox(height: 4),
                    const Text('Время вместе'),
                    if (walk.steps != null) ...[
                      const SizedBox(height: 20),
                      Metric(
                        walk.stepsPartial
                            ? 'Шаги · частично'
                            : 'Шаги за прогулку',
                        NumberFormat.decimalPattern('ru').format(walk.steps),
                        icon: Icons.directions_walk_rounded,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Panel(
                child: Column(
                  children: [
                    _Info('Тип прогулки', walkTypeLabel(walk.walkType)),
                    const Divider(),
                    _Info(
                      'Начало',
                      DateFormat('d MMM, HH:mm', 'ru').format(walk.localStart),
                    ),
                    const Divider(),
                    _Info(
                      'Завершение',
                      walk.localEnd == null
                          ? '—'
                          : DateFormat(
                              'd MMM, HH:mm',
                              'ru',
                            ).format(walk.localEnd!),
                    ),
                  ],
                ),
              ),
              if (walk.recordRoute)
                RouteCard(key: ValueKey(walk.id), walk: walk),
              if (walk.notes.isNotEmpty) ...[
                const SectionHeading('Впечатления'),
                Panel(
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      walk.notes,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ),
              ],
              if (qualityLabel(walk.timeQuality).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    qualityLabel(walk.timeQuality),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 28),
              OutlinedButton.icon(
                onPressed: () => context.push('/walk/$id/edit'),
                icon: const Icon(Icons.edit_outlined, size: 19),
                label: const Text('Редактировать'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final remove = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Удалить прогулку?'),
                      content: const Text(
                        'Запись будет удалена из истории и статистики.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('Отмена'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Удалить'),
                        ),
                      ],
                    ),
                  );
                  if (remove != true || !context.mounted) return;
                  try {
                    await ref.read(repositoryProvider).delete(id);
                    if (context.mounted) context.go('/history');
                  } catch (e) {
                    if (context.mounted) showMessage(context, readableError(e));
                  }
                },
                child: Text(
                  'Удалить прогулку',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ],
    ),
  );
}
