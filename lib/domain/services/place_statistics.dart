import '../models/place.dart';
import '../models/walk.dart';

class PlaceStats {
  PlaceStats(this.place);
  final WalkPlace place;
  int count = 0, totalMs = 0;
}

List<PlaceStats> statisticsByPlace(
  Iterable<WalkEntry> walks,
  List<WalkPlace> places,
) {
  final groups = <String, PlaceStats>{};
  final catalog = {for (final p in places) p.id: p};
  for (final w in walks.where((w) => w.isCompleted)) {
    final place =
        catalog[w.placeId] ??
        WalkPlace(
          id: 'legacy:${w.placeName.trim().toLowerCase()}',
          name: w.placeName,
          iconKey: 'pin',
          colorArgb: WalkPlace.defaultColor,
        );
    final row = groups.putIfAbsent(place.id, () => PlaceStats(place));
    row.count++;
    row.totalMs += w.durationMs;
  }
  return groups.values.toList()..sort((a, b) {
    final byTime = b.totalMs.compareTo(a.totalMs);
    return byTime != 0 ? byTime : a.place.name.compareTo(b.place.name);
  });
}
