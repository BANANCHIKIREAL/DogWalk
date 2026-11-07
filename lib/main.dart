import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/dogwalk_app.dart';
import 'app/providers.dart';
import 'data/database/app_database.dart';
import 'data/repositories/walk_repository.dart';
import 'data/repositories/route_journal.dart';
import 'platform/android/android_bridge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru');
  AppDatabase? database;
  try {
    final bridge = AndroidBridge();
    final configuration = await bridge.initialize();
    database = AppDatabase(configuration['databasePath'] as String);
    final repository = WalkRepository(
      database,
      bridge,
      onCommitted: bridge.refreshWidget,
      onAchievement: bridge.notifyAchievement,
      routeJournal: RouteJournal(configuration['routeJournalPath'] as String),
    );
    await repository.initialize();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Inter',
      ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    });
    runApp(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          bridgeProvider.overrideWithValue(bridge),
          tileCachePathProvider.overrideWithValue(
            configuration['tileCachePath'] as String,
          ),
          appVersionProvider.overrideWithValue(
            configuration['version'] as String? ?? '0.1.0',
          ),
        ],
        child: const DogWalkApp(),
      ),
    );
  } catch (error, stack) {
    await database?.close();
    debugPrint('$error\n$stack');
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Не удалось открыть сохранённые данные.',
                    style: TextStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 16),
                  const Text('База не удалена. Можно повторить открытие.'),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: main, child: const Text('Повторить')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
