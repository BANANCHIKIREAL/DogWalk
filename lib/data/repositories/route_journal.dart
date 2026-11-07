import 'dart:convert';
import 'dart:io';

import '../../domain/models/walk_route.dart';

/// Reads the app-private journal produced by the foreground Android service.
class RouteJournal {
  const RouteJournal(this.directory);
  final String directory;

  File _file(String walkId) {
    if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(walkId)) {
      throw ArgumentError('Некорректный идентификатор прогулки');
    }
    return File('$directory/$walkId.ndjson');
  }

  Future<WalkRoute> read(String walkId) async {
    final file = _file(walkId);
    if (!await file.exists()) return WalkRoute([]);
    final points = <RoutePoint>[];
    await for (final line
        in file
            .openRead()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      try {
        final point = RoutePoint.parse(jsonDecode(line));
        if (point != null) points.add(point);
        if (points.length >= WalkRoute.maxPoints) break;
      } on FormatException {
        // A process interruption can leave a partial line in the journal.
      }
    }
    return WalkRoute(points);
  }

  Future<void> clear(String walkId) async {
    final file = _file(walkId);
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // The SQLite transaction is already committed. Cleanup can be retried.
    }
  }
}
