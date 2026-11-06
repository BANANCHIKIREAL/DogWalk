import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/place_statistics.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import '../../shared/widgets/place_icon.dart';

class PlacesStatisticsPanel extends ConsumerWidget {
  const PlacesStatisticsPanel({super.key, required this.walks});
  final List<WalkEntry> walks;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = statisticsByPlace(
      walks,
      ref.watch(placesProvider).asData?.value ?? [],
    );
    final total = rows.fold(0, (n, row) => n + row.totalMs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('Где гуляли'),
        if (rows.isEmpty)
          const Panel(child: Text('В этом периоде прогулок пока нет.'))
        else
          Panel(
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Divider(),
                    ),
                  Row(
                    children: [
                      PlaceIcon(
                        iconKey: rows[i].place.iconKey,
                        colorArgb: rows[i].place.colorArgb,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rows[i].place.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${rows[i].count} прогулок · ${durationText(rows[i].totalMs)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Доля времени',
                        child: Text(
                          '${total == 0 ? 0 : (rows[i].totalMs / total * 100).round()}%',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: total == 0 ? 0 : rows[i].totalMs / total,
                    ),
                    duration: Duration(
                      milliseconds: MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : 600,
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 6,
                      color: Color(rows[i].place.colorArgb),
                      backgroundColor: Color(rows[i].place.colorArgb)
                          .withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
