import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/models/place.dart';
import '../../shared/widgets/place_icon.dart';
import '../../shared/widgets/motion.dart';
import 'places_page.dart';

class PlaceChoices extends ConsumerWidget {
  const PlaceChoices({
    super.key,
    required this.selectedId,
    required this.onSelected,
  });
  final String? selectedId;
  final ValueChanged<WalkPlace> onSelected;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = (ref.watch(placesProvider).asData?.value ?? [])
        .where((p) => !p.archived)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Мои места',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                final added = await editPlace(context);
                if (added != null) onSelected(added);
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить'),
            ),
          ],
        ),
        if (places.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final place in places)
                  Padding(
                    padding: const EdgeInsets.only(right: 10, bottom: 6),
                    child: PressScale(
                      child: InkWell(
                        key: ValueKey('choose-place-${place.id}'),
                        onTap: () => onSelected(place),
                        borderRadius: BorderRadius.circular(16),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: place.id == selectedId
                                ? Color(place.colorArgb).withValues(alpha: .14)
                                : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: place.id == selectedId
                                  ? Color(place.colorArgb)
                                  : Theme.of(context).dividerColor,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PlaceIcon(
                                iconKey: place.iconKey,
                                colorArgb: place.colorArgb,
                                animate: place.id == selectedId,
                                size: 24,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                place.name,
                                style: TextStyle(
                                  fontWeight: place.id == selectedId
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
