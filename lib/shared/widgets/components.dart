import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/models/walk.dart';
import '../../domain/services/walk_statistics.dart';
import 'motion.dart';
import 'place_icon.dart';
import '../../app/providers.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Reveal(
    child: Card(
      child: Padding(padding: padding, child: child),
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ?trailing,
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title, message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        if (action != null)
          Padding(padding: const EdgeInsets.only(top: 16), child: action),
      ],
    ),
  );
}

class Metric extends StatelessWidget {
  const Metric(this.label, this.value, {super.key, this.icon});
  final String label, value;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (icon != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Icon(
            icon,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
        ),
      Text(
        value,
        style: Theme.of(context).textTheme.titleLarge,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 6),
      Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class WalkTile extends ConsumerWidget {
  const WalkTile(this.walk, {super.key, required this.onTap});
  final WalkEntry walk;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = (ref.watch(placesProvider).asData?.value ?? [])
        .where((p) => p.id == walk.placeId)
        .firstOrNull;
    return PressScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: place != null
                    ? PlaceIcon(
                        iconKey: place.iconKey,
                        colorArgb: place.colorArgb,
                        size: 24,
                      )
                    : Icon(
                        walk.walkType == 'morning'
                            ? Icons.wb_sunny_outlined
                            : walk.walkType == 'evening'
                            ? Icons.nights_stay_outlined
                            : Icons.pets_outlined,
                        size: 21,
                        color: Theme.of(context).colorScheme.primary,
                      ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      walk.placeName,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${DateFormat('HH:mm').format(walk.localStart)} · ${walkTypeLabel(walk.walkType)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                durationText(walk.durationMs),
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String readableError(Object error) => error.toString().replaceFirst(
  RegExp(r'^(Bad state: |Invalid argument\(s\): |FormatException: )'),
  '',
);
String qualityLabel(String quality) => switch (quality) {
  'reboot_estimate' => 'После перезапуска время восстановлено приблизительно. При необходимости уточните длительность.',
  'needs_review' =>
    'Проверьте длительность: надёжный интервал времени определить не удалось.',
  'clock_changed' => 'Системные часы менялись. Длительность сохранена по монотонному секундомеру.',
  _ => '',
};
