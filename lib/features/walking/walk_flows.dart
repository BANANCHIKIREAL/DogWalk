import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../shared/widgets/components.dart';
import '../places/place_choices.dart';

Future<void> beginWalk(BuildContext context, WidgetRef ref) async {
  final repository = ref.read(repositoryProvider);
  try {
    final walks = await repository.allWalks();
    if (!context.mounted) return;
    for (final walk in walks) {
      if (walk.isActive) {
        context.go('/');
        return;
      }
      if (walk.finishDraft) {
        context.go('/walk/${walk.id}/edit');
        return;
      }
    }
    final started = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _StartSheet(),
    );
    if (started == true && context.mounted) context.go('/');
  } catch (error) {
    if (context.mounted) showMessage(context, readableError(error));
  }
}

Future<void> resumeWalk(
  BuildContext context,
  WidgetRef ref, {
  String? id,
}) async {
  try {
    final repo = ref.read(repositoryProvider);
    final draft =
        id ??
        (await repo.allWalks()).where((w) => w.finishDraft).firstOrNull?.id;
    if (draft != null) await repo.resume(draft);
    if (context.mounted) context.go('/');
  } catch (e) {
    if (context.mounted) showMessage(context, readableError(e));
  }
}

Future<void> finishWalk(BuildContext context, WidgetRef ref) async {
  try {
    final repository = ref.read(repositoryProvider);
    final active = await repository.active();
    final walk = active != null
        ? await repository.stop()
        : (await repository.allWalks()).where((w) => w.finishDraft).firstOrNull;
    if (!context.mounted) return;
    if (walk == null) {
      context.go('/');
      return;
    }
    context.go('/walk/${walk.id}/edit');
  } catch (error) {
    if (context.mounted) showMessage(context, readableError(error));
  }
}

class _StartSheet extends ConsumerStatefulWidget {
  const _StartSheet();
  @override
  ConsumerState<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends ConsumerState<_StartSheet> {
  final place = TextEditingController();
  final form = GlobalKey<FormState>();
  late String type;
  bool busy = false;
  bool recordRoute = false;
  bool checkingGps = false;
  String? selectedPlaceId;
  @override
  void initState() {
    super.initState();
    type = suggestedType(
      DateTime.now(),
      ref.read(settingsProvider).asData?.value ?? {},
    );
    loadDefault();
  }

  Future<void> loadDefault() async {
    final repository = ref.read(repositoryProvider);
    final values = await repository.settings(),
        places = await repository.listPlaces();
    final selected = places
        .where((p) => p.id == values['default_place_id'] && !p.archived)
        .firstOrNull;
    if (mounted && place.text.isEmpty && selected != null) {
      setState(() {
        selectedPlaceId = selected.id;
        place.text = selected.name;
      });
    }
  }

  @override
  void dispose() {
    place.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (busy || checkingGps || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final bridge = ref.read(bridgeProvider);
      if (recordRoute) {
        final permission = await bridge.enableRoute();
        if (!mounted) return;
        if (permission == 'gps_off') {
          await promptForGps();
          if (mounted) setState(() => busy = false);
          return;
        }
        if (permission != 'enabled') {
          setState(() => busy = false);
          showMessage(
            context,
            'Разреши точную геопозицию или выключи запись маршрута',
          );
          return;
        }
      }
      await bridge.enableSteps();
      if (!mounted) return;
      await ref
          .read(repositoryProvider)
          .start(
            place.text,
            type,
            placeId: selectedPlaceId,
            recordRoute: recordRoute,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() => busy = false);
        showMessage(context, readableError(error));
      }
    }
  }

  Future<void> toggleRoute(bool enabled) async {
    setState(() {
      recordRoute = enabled;
      checkingGps = enabled;
    });
    if (!enabled) return;
    try {
      final available = await ref.read(bridgeProvider).isGpsEnabled();
      if (mounted && !available) await promptForGps();
    } catch (error) {
      if (mounted) showMessage(context, readableError(error));
    } finally {
      if (mounted) setState(() => checkingGps = false);
    }
  }

  Future<void> promptForGps() async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Геолокация выключена'),
        content: const Text(
          'Включи геолокацию в настройках Android, чтобы записать маршрут.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, 'without'),
            child: const Text('Без маршрута'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, 'settings'),
            child: const Text('Открыть настройки'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'settings') {
      await ref.read(bridgeProvider).openLocationSettings();
    }
    if (action == 'without') setState(() => recordRoute = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Куда идём?',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Место можно изменить после прогулки.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 22),
              TextFormField(
                controller: place,
                autofocus: false,
                onChanged: (_) => setState(() => selectedPlaceId = null),
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Место прогулки',
                  hintText: 'Например, парк у дома',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Укажите, где будете гулять'
                    : null,
                onFieldSubmitted: (_) => start(),
              ),
              PlaceChoices(
                selectedId: selectedPlaceId,
                onSelected: (p) => setState(() {
                  selectedPlaceId = p.id;
                  place.text = p.name;
                }),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Тип прогулки'),
                items: const [
                  DropdownMenuItem(value: 'morning', child: Text('Утренняя')),
                  DropdownMenuItem(value: 'evening', child: Text('Вечерняя')),
                  DropdownMenuItem(value: 'other', child: Text('Другая')),
                ],
                onChanged: busy ? null : (v) => setState(() => type = v!),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.route_outlined),
                title: const Text('Записать маршрут'),
                subtitle: const Text('GPS во время этой прогулки'),
                value: recordRoute,
                onChanged: busy || checkingGps ? null : toggleRoute,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: busy || checkingGps ? null : start,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(busy ? 'Начинаем…' : 'Начать прогулку'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
