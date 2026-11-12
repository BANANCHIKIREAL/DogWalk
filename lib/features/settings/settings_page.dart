import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../shared/widgets/components.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  bool busy = false;
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showMessage(context, readableError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseTime(String key, Map<String, String> values) async {
    final value = int.parse(values[key]!);
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
    );
    if (time == null) return;
    final updated = {...values, key: '${time.hour * 60 + time.minute}'};
    bool inside(int m, int a, int b) =>
        a < b ? m >= a && m < b : m >= a || m < b;
    final a = int.parse(updated['morning_start']!),
        b = int.parse(updated['morning_end']!),
        c = int.parse(updated['evening_start']!),
        d = int.parse(updated['evening_end']!);
    if (a == b ||
        c == d ||
        List.generate(
          1440,
          (i) => i,
        ).any((m) => inside(m, a, b) && inside(m, c, d))) {
      if (mounted) {
        showMessage(
          context,
          'Утренний и вечерний интервалы не должны пересекаться.',
        );
      }
      return;
    }
    await ref.read(repositoryProvider).setSettings({key: updated[key]!});
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).asData?.value;
    if (settings == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    String time(String key) {
      final n = int.parse(settings[key]!);
      return '${(n ~/ 60).toString().padLeft(2, '0')}:${(n % 60).toString().padLeft(2, '0')}';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const SectionHeading('Места'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_location_alt_outlined),
              title: const Text('Мои места'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/places'),
            ),
          ),
          const SectionHeading('Внешний вид'),
          Panel(
            child: Column(
              children: [
                for (final entry in [
                  ('system', 'Как на телефоне'),
                  ('light', 'Светлая'),
                  ('dark', 'Тёмная'),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.$2),
                    trailing: settings['theme'] == entry.$1
                        ? Icon(
                            Icons.check,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        : null,
                    onTap: () => run(
                      () => ref.read(repositoryProvider).setSettings({
                        'theme': entry.$1,
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SectionHeading('Время прогулок'),
          Panel(
            child: Column(
              children: [
                for (final item in [
                  ('morning_start', 'Утро: начало'),
                  ('morning_end', 'Утро: завершение'),
                  ('evening_start', 'Вечер: начало'),
                  ('evening_end', 'Вечер: завершение'),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.$2),
                    trailing: Text(time(item.$1)),
                    onTap: busy
                        ? null
                        : () => run(() => chooseTime(item.$1, settings)),
                  ),
              ],
            ),
          ),
          const SectionHeading('Данные'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('Обновления'),
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
              onTap: () => run(() => ref.read(bridgeProvider).openReleases()),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.directions_walk_rounded),
              title: const Text('Шагомер'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => run(() async {
                final status = await ref.read(bridgeProvider).enableSteps();
                if (context.mounted) {
                  showMessage(context, switch (status) {
                    'enabled' => 'Шагомер включается на время прогулки',
                    'no_sensor' => 'На телефоне нет датчика шагов',
                    _ => 'Разрешите распознавание физической активности в настройках Android',
                  });
                }
              }),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Экспорт JSON с маршрутами'),
                  onTap: busy
                      ? null
                      : () => run(() async {
                          final text = await ref
                              .read(repositoryProvider)
                              .exportJson();
                          final saved = await ref
                              .read(bridgeProvider)
                              .exportFile(
                                text,
                                'application/json',
                                'DogWalk-history.json',
                              );
                          if (saved && context.mounted) {
                            showMessage(context, 'История экспортирована');
                          }
                        }),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.table_chart_outlined),
                  title: const Text('Экспорт CSV'),
                  onTap: busy
                      ? null
                      : () => run(() async {
                          final text = await ref
                              .read(repositoryProvider)
                              .exportCsv();
                          final saved = await ref
                              .read(bridgeProvider)
                              .exportFile(
                                text,
                                'text/csv',
                                'DogWalk-history.csv',
                              );
                          if (saved && context.mounted) {
                            showMessage(context, 'CSV сохранён');
                          }
                        }),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.upload_outlined),
                  title: const Text('Импорт истории JSON'),
                  onTap: busy
                      ? null
                      : () => run(() async {
                          final text = await ref
                              .read(bridgeProvider)
                              .importFile();
                          if (text == null) return;
                          final result = await ref
                              .read(repositoryProvider)
                              .importJson(text);
                          if (context.mounted) {
                            showMessage(
                              context,
                              'Добавлено: ${result.imported}. Пропущено повторов: ${result.skipped}.',
                            );
                          }
                        }),
                ),
              ],
            ),
          ),
          const SectionHeading('Уведомления прогулки'),
          Panel(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Звуки и экран блокировки'),
                  onTap: () => run(
                    () =>
                        ref.read(bridgeProvider).openWalkNotificationSettings(),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.alarm_on_outlined),
                  title: const Text('Точные сигналы'),
                  subtitle: const Text(
                    'Включить сигналы вовремя при выключенном экране',
                  ),
                  onTap: () => run(() async {
                    final opened = await ref
                        .read(bridgeProvider)
                        .openExactAlarmSettings();
                    if (!opened && context.mounted) {
                      showMessage(context, 'Точные сигналы уже доступны');
                    }
                  }),
                ),
              ],
            ),
          ),
          const SectionHeading('Виджет'),
          Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('Добавить на рабочий стол'),
              onTap: () => run(() async {
                final supported = await ref.read(bridgeProvider).pinWidget();
                if (!supported && context.mounted) {
                  showMessage(
                    context,
                    'Добавьте DogWalk через меню виджетов рабочего стола.',
                  );
                }
              }),
            ),
          ),
          const SectionHeading('О приложении'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('DogWalk', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 5),
                Text('Версия ${ref.watch(appVersionProvider)}'),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'DogWalk',
                    applicationVersion: ref.read(appVersionProvider),
                  ),
                  child: const Text('Лицензии компонентов'),
                ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }
}
