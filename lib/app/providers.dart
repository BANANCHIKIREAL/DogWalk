import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import '../data/repositories/walk_repository.dart';
import '../domain/models/walk.dart';
import '../domain/models/walk_route.dart';
import '../domain/models/place.dart';
import '../domain/services/walk_clock.dart';
import '../platform/android/android_bridge.dart';

final repositoryProvider = Provider<WalkRepository>(
  (ref) => throw StateError('Repository must be initialized'),
);
final bridgeProvider = Provider<AndroidBridge>((ref) => AndroidBridge());
final appVersionProvider = Provider<String>((ref) => '0.1.0');
final tileCachePathProvider = Provider<String?>((ref) => null);
final walkRouteProvider = FutureProvider.autoDispose.family<WalkRoute?, String>(
  (ref, id) => ref.watch(repositoryProvider).route(id),
);
final liveWalkRouteProvider = FutureProvider.autoDispose
    .family<WalkRoute?, String>((ref, id) {
      ref.watch(
        clockProvider.select(
          (value) => (value.asData?.value.monoMs ?? 0) ~/ 15000,
        ),
      );
      return ref.watch(repositoryProvider).liveRoute(id);
    });
final walksProvider = StreamProvider<List<WalkEntry>>(
  (ref) => ref.watch(repositoryProvider).watchWalks(),
);
final placesProvider = StreamProvider<List<WalkPlace>>(
  (ref) => ref.watch(repositoryProvider).watchPlaces(),
);
final settingsProvider = StreamProvider<Map<String, String>>(
  (ref) => ref.watch(repositoryProvider).watchSettings(),
);

class Foreground extends Notifier<bool> {
  @override
  bool build() => true;
  void set(bool value) => state = value;
}

final foregroundProvider = NotifierProvider<Foreground, bool>(Foreground.new);
final clockProvider = StreamProvider.autoDispose<ClockReading>((ref) {
  final foreground = ref.watch(foregroundProvider);
  final bridge = ref.watch(bridgeProvider);
  final stream = StreamController<ClockReading>();
  var disposed = false, reading = false;
  Timer? ticker;
  Future<void> emit() async {
    if (disposed || reading) return;
    reading = true;
    try {
      final value = await bridge.read();
      if (!disposed) stream.add(value);
    } catch (error, stack) {
      if (!disposed) stream.addError(error, stack);
    } finally {
      reading = false;
    }
  }

  ref.onDispose(() {
    disposed = true;
    ticker?.cancel();
    stream.close();
  });
  emit();
  if (foreground) {
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => emit());
  }
  return stream.stream;
});

String suggestedType(DateTime time, Map<String, String> settings) {
  final minute = time.hour * 60 + time.minute;
  bool includes(String start, String end, int fallbackStart, int fallbackEnd) {
    final a = int.tryParse(settings[start] ?? '') ?? fallbackStart;
    final b = int.tryParse(settings[end] ?? '') ?? fallbackEnd;
    return a <= b ? minute >= a && minute < b : minute >= a || minute < b;
  }

  if (includes('morning_start', 'morning_end', 300, 720)) return 'morning';
  if (includes('evening_start', 'evening_end', 1020, 1380)) return 'evening';
  return 'other';
}
