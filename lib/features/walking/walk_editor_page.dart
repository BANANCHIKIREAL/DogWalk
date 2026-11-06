import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/models/walk.dart';
import '../../domain/services/walk_statistics.dart';
import '../../shared/widgets/components.dart';
import '../places/place_choices.dart';

class WalkEditorPage extends ConsumerStatefulWidget {
  const WalkEditorPage({super.key, this.walkId});
  final String? walkId;
  @override
  ConsumerState<WalkEditorPage> createState() => _WalkEditorState();
}

class _WalkEditorState extends ConsumerState<WalkEditorPage> {
  final form = GlobalKey<FormState>();
  final place = TextEditingController(), notes = TextEditingController();
  WalkEntry? original;
  String? selectedPlaceId;
  DateTime start = DateTime.now(), end = DateTime.now();
  String type = 'other', timezoneId = '';
  int durationMs = 0;
  bool loaded = false,
      busy = false,
      timesChanged = false,
      durationChanged = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final reading = await ref.read(bridgeProvider).read();
      timezoneId = reading.timezoneId;
      if (widget.walkId != null) {
        original = await ref.read(repositoryProvider).find(widget.walkId!);
        if (original == null) throw StateError('Прогулка не найдена');
        if (original!.isActive) throw StateError('Сначала завершите прогулку');
        final w = original!;
        final a = w.localStart, b = w.localEnd!;
        start = DateTime(a.year, a.month, a.day, a.hour, a.minute, a.second);
        end = DateTime(b.year, b.month, b.day, b.hour, b.minute, b.second);
        durationMs = w.durationMs;
        type = w.walkType;
        place.text = w.placeName;
        selectedPlaceId = w.placeId;
        notes.text = w.notes;
      } else {
        end = DateTime.now();
        start = end.subtract(const Duration(minutes: 30));
        durationMs = end.difference(start).inMilliseconds;
        type = suggestedType(
          start,
          ref.read(settingsProvider).asData?.value ?? {},
        );
        timesChanged = true;
      }
      if (mounted) setState(() => loaded = true);
    } catch (e) {
      if (mounted) setState(() => error = readableError(e));
    }
  }

  @override
  void dispose() {
    place.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> pickDate(bool isStart) async {
    final current = isStart ? start : end;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    setTime(
      isStart,
      DateTime(
        date.year,
        date.month,
        date.day,
        current.hour,
        current.minute,
        current.second,
      ),
    );
  }

  Future<void> pickTime(bool isStart) async {
    final current = isStart ? start : end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setTime(
      isStart,
      DateTime(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  void setTime(bool isStart, DateTime value) {
    setState(() {
      if (isStart) {
        start = value;
      } else {
        end = value;
      }
      timesChanged = true;
      if (!durationChanged) durationMs = end.difference(start).inMilliseconds;
    });
  }

  Future<void> editDuration() async {
    final hours = TextEditingController(text: '${durationMs ~/ 3600000}');
    final minutes = TextEditingController(text: '${durationMs ~/ 60000 % 60}');
    final seconds = TextEditingController(text: '${durationMs ~/ 1000 % 60}');
    final key = GlobalKey<FormState>();
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Длительность'),
        content: Form(
          key: key,
          child: Row(
            children: [
              for (final item in [
                (hours, 'Часы', 9999),
                (minutes, 'Минуты', 59),
                (seconds, 'Секунды', 59),
              ])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: TextFormField(
                      controller: item.$1,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: item.$2),
                      validator: (value) {
                        final n = int.tryParse(value ?? '');
                        return n == null || n < 0 || n > item.$3
                            ? 'Проверьте'
                            : null;
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(
                  context,
                  (int.parse(hours.text) * 3600 +
                          int.parse(minutes.text) * 60 +
                          int.parse(seconds.text)) *
                      1000,
                );
              }
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    hours.dispose();
    minutes.dispose();
    seconds.dispose();
    if (result != null && mounted) {
      setState(() {
        durationMs = result;
        durationChanged = true;
      });
    }
  }

  Future<void> save({bool resuming = false}) async {
    if (busy || !form.currentState!.validate()) return;
    if ((timesChanged && end.isBefore(start)) || durationMs < 0) {
      showMessage(
        context,
        'Время завершения должно быть позже начала. Проверьте также дату.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      final old = original;
      final edit = WalkEdit(
        startedAtUtcMs: !timesChanged && old != null
            ? old.startedAtUtcMs
            : start.toUtc().millisecondsSinceEpoch,
        endedAtUtcMs: !timesChanged && old != null
            ? old.endedAtUtcMs!
            : end.toUtc().millisecondsSinceEpoch,
        localStartDate: !timesChanged && old != null
            ? old.localStartDate
            : dateKey(start),
        timezoneId: !timesChanged && old != null ? old.timezoneId : timezoneId,
        startOffsetMinutes: !timesChanged && old != null
            ? old.startOffsetMinutes
            : start.timeZoneOffset.inMinutes,
        endOffsetMinutes: !timesChanged && old != null
            ? old.endOffsetMinutes
            : end.timeZoneOffset.inMinutes,
        durationMs: durationMs,
        walkType: type,
        placeName: place.text,
        placeId: selectedPlaceId,
        notes: notes.text,
        timeQuality: timesChanged || durationChanged
            ? 'manual'
            : old?.timeQuality ?? 'manual',
      );
      if (resuming && old != null) {
        await ref.read(repositoryProvider).resume(old.id, edit: edit);
        if (mounted) context.go('/');
      } else {
        final id = await ref.read(repositoryProvider).save(edit, id: old?.id);
        if (mounted) context.go('/walk/$id');
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        showMessage(context, readableError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          original?.finishDraft ?? false
              ? 'Сохранить прогулку'
              : widget.walkId == null
              ? 'Добавить прогулку'
              : 'Изменить прогулку',
        ),
        leading: BackButton(onPressed: () => context.go('/')),
      ),
      body: error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(error!),
              ),
            )
          : !loaded
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
                children: [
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
                        const SizedBox(height: 8),
                        Text(
                          timerText(durationMs < 0 ? 0 : durationMs),
                          style: Theme.of(context).textTheme.headlineLarge
                              ?.copyWith(fontSize: 40),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: editDuration,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Уточнить длительность'),
                          ),
                        ),
                        if (original != null &&
                            qualityLabel(original!.timeQuality).isNotEmpty)
                          Text(
                            qualityLabel(original!.timeQuality),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  const SectionHeading('Когда гуляли'),
                  Panel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 5,
                    ),
                    child: Column(
                      children: [
                        _TimeRow(
                          'Начало',
                          start,
                          onDate: () => pickDate(true),
                          onTime: () => pickTime(true),
                        ),
                        const Divider(),
                        _TimeRow(
                          'Завершение',
                          end,
                          onDate: () => pickDate(false),
                          onTime: () => pickTime(false),
                        ),
                      ],
                    ),
                  ),
                  const SectionHeading('О прогулке'),
                  TextFormField(
                    controller: place,
                    onChanged: (_) => setState(() => selectedPlaceId = null),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Место',
                      prefixIcon: Icon(Icons.location_on_outlined),
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Укажите место прогулки'
                        : null,
                  ),
                  PlaceChoices(
                    selectedId: selectedPlaceId,
                    onSelected: (p) => setState(() {
                      selectedPlaceId = p.id;
                      place.text = p.name;
                    }),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(
                      labelText: 'Тип прогулки',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'morning',
                        child: Text('Утренняя'),
                      ),
                      DropdownMenuItem(
                        value: 'evening',
                        child: Text('Вечерняя'),
                      ),
                      DropdownMenuItem(value: 'other', child: Text('Другая')),
                    ],
                    onChanged: (v) => setState(() => type = v!),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: notes,
                    minLines: 3,
                    maxLines: 7,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Комментарий',
                      hintText: 'Как прошла прогулка?',
                    ),
                  ),
                  const SizedBox(height: 26),
                  if (original?.finishDraft ?? false) ...[
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => save(resuming: true),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Продолжить прогулку'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    onPressed: busy ? null : save,
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(busy ? 'Сохраняем…' : 'Сохранить прогулку'),
                  ),
                  if (original?.finishDraft ?? false)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'На паузе. Время остановки не войдёт в прогулку.',
                        style: Theme.of(context).textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow(
    this.label,
    this.time, {
    required this.onDate,
    required this.onTime,
  });
  final String label;
  final DateTime time;
  final VoidCallback onDate, onTime;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: onDate,
                child: Text(DateFormat('d MMMM yyyy', 'ru').format(time)),
              ),
            ),
            TextButton(
              onPressed: onTime,
              child: Text(
                DateFormat('HH:mm').format(time),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
