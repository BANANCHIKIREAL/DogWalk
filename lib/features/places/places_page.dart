import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/models/place.dart';
import '../../shared/widgets/components.dart';
import '../../shared/widgets/place_icon.dart';
import '../../shared/widgets/motion.dart';

Future<WalkPlace?> editPlace(
  BuildContext context, {
  WalkPlace? place,
  bool isDefault = false,
}) => showModalBottomSheet<WalkPlace>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _PlaceEditor(place: place, isDefault: isDefault),
);

class PlacesPage extends ConsumerWidget {
  const PlacesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defaultId = ref
        .watch(settingsProvider)
        .asData
        ?.value['default_place_id'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Места'),
        actions: [
          IconButton(
            tooltip: 'Добавить место',
            onPressed: () => editPlace(context),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editPlace(context),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Добавить место'),
      ),
      body: ref
          .watch(placesProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(readableError(e))),
            data: (all) {
              final places = all.where((p) => !p.archived).toList();
              if (places.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: EmptyState(
                    icon: Icons.add_location_alt_outlined,
                    title: 'Ваши места',
                    message: 'Добавьте место, иконку и цвет.',
                    action: FilledButton(
                      onPressed: () => editPlace(context, isDefault: true),
                      child: const Text('Добавить место'),
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                children: [
                  for (final p in places)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Panel(
                        child: Row(
                          children: [
                            PlaceIcon(
                              iconKey: p.iconKey,
                              colorArgb: p.colorArgb,
                              animate: p.id == defaultId,
                              size: 32,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: InkWell(
                                onTap: () => editPlace(
                                  context,
                                  place: p,
                                  isDefault: p.id == defaultId,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (p.id == defaultId)
                                      Text(
                                        'По умолчанию',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: p.id == defaultId
                                  ? 'Отключить выбор по умолчанию'
                                  : 'Выбирать по умолчанию',
                              onPressed: () async {
                                await ref.read(repositoryProvider).setSettings({
                                  'default_place_id': p.id == defaultId
                                      ? ''
                                      : p.id,
                                });
                              },
                              icon: MotionIcon(
                                icon: p.id == defaultId
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: p.id == defaultId
                                    ? Color(p.colorArgb)
                                    : null,
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) async {
                                if (action == 'edit') {
                                  await editPlace(
                                    context,
                                    place: p,
                                    isDefault: p.id == defaultId,
                                  );
                                  return;
                                }
                                final remove = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: Text('Убрать «${p.name}»?'),
                                    content: const Text(
                                      'Прогулки и статистика сохранятся.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(c, false),
                                        child: const Text('Отмена'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('Убрать'),
                                      ),
                                    ],
                                  ),
                                );
                                if (remove == true) {
                                  await ref
                                      .read(repositoryProvider)
                                      .archivePlace(p.id);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Изменить'),
                                ),
                                PopupMenuItem(
                                  value: 'archive',
                                  child: Text('Убрать из выбора'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
    );
  }
}

class _PlaceEditor extends ConsumerStatefulWidget {
  const _PlaceEditor({this.place, required this.isDefault});
  final WalkPlace? place;
  final bool isDefault;
  @override
  ConsumerState<_PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends ConsumerState<_PlaceEditor> {
  late final name = TextEditingController(text: widget.place?.name ?? '');
  late String icon = widget.place?.iconKey ?? 'pin';
  late int color = widget.place?.colorArgb ?? WalkPlace.defaultColor;
  late bool defaultPlace = widget.isDefault;
  bool busy = false;
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final result = await ref
          .read(repositoryProvider)
          .savePlace(
            id: widget.place?.id,
            name: name.text,
            iconKey: icon,
            colorArgb: color,
            makeDefault: defaultPlace,
          );
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        showMessage(context, readableError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      24,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.place == null ? 'Новое место' : 'Изменить место',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Color(color).withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: PlaceIcon(
                    iconKey: icon,
                    colorArgb: color,
                    animate: true,
                    size: 36,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextFormField(
              key: const ValueKey('place-name'),
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Название'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Введите название' : null,
            ),
            const SectionHeading('Иконка'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final key in WalkPlace.icons)
                  Semantics(
                    label: placeIconNames[key],
                    selected: key == icon,
                    button: true,
                    child: Tooltip(
                      message: placeIconNames[key]!,
                      child: PressScale(
                        child: InkWell(
                          onTap: () => setState(() => icon = key),
                          borderRadius: BorderRadius.circular(16),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: key == icon
                                  ? Color(color).withValues(alpha: .16)
                                  : Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: key == icon
                                    ? Color(color)
                                    : Theme.of(context).dividerColor,
                              ),
                            ),
                            child: PlaceIcon(
                              iconKey: key,
                              colorArgb: color,
                              animate: key == icon,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SectionHeading('Цвет'),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final value in placeColors)
                  Semantics(
                    label: 'Цвет ${placeColors.indexOf(value) + 1}',
                    selected: value == color,
                    button: true,
                    child: InkWell(
                      onTap: () => setState(() => color = value),
                      borderRadius: BorderRadius.circular(24),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: value == color
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: value == color
                              ? const Icon(
                                  Icons.check,
                                  color: Color(0xFF1B2C19),
                                  key: ValueKey('check'),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('По умолчанию'),
              value: defaultPlace,
              onChanged: (v) => setState(() => defaultPlace = v),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Сохраняем…' : 'Сохранить место'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
