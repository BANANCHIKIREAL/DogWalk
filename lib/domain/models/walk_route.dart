import 'dart:math' as math;

class RoutePoint {
  const RoutePoint(this.latitude, this.longitude, this.elapsedMs, this.segment);
  final double latitude, longitude;
  final int elapsedMs;
  final String segment;

  static RoutePoint? parse(Object? value) {
    if (value is! List || value.length != 4) return null;
    final [lat, lon, time, segment] = value;
    if (lat is! num ||
        lon is! num ||
        time is! int ||
        segment is! String ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180 ||
        time < 0 ||
        segment.isEmpty ||
        segment.length > 80) {
      return null;
    }
    return RoutePoint(lat.toDouble(), lon.toDouble(), time, segment);
  }

  List<Object> toJson() => [latitude, longitude, elapsedMs, segment];

  bool follows(RoutePoint previous) {
    final gap = elapsedMs - previous.elapsedMs;
    return segment == previous.segment && gap > 0 && gap <= 120000;
  }

  double distanceFrom(RoutePoint previous) {
    const radians = math.pi / 180;
    final dLat = (latitude - previous.latitude) * radians;
    final dLon = (longitude - previous.longitude) * radians;
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(latitude * radians) *
            math.cos(previous.latitude * radians) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * 6371008.8 * math.asin(math.sqrt(a.clamp(0, 1)));
  }
}

class WalkRoute {
  WalkRoute(Iterable<RoutePoint> points) : points = List.unmodifiable(points);
  final List<RoutePoint> points;
  static const maxPoints = 50000;

  Iterable<List<RoutePoint>> get segments sync* {
    var run = <RoutePoint>[];
    for (final point in points) {
      if (run.isNotEmpty && !point.follows(run.last)) {
        yield run;
        run = [];
      }
      run.add(point);
    }
    if (run.isNotEmpty) yield run;
  }

  ({double meters, int milliseconds}) get metrics {
    var meters = 0.0;
    var milliseconds = 0;
    for (final run in segments) {
      for (var i = 1; i < run.length; i++) {
        meters += run[i].distanceFrom(run[i - 1]);
        milliseconds += run[i].elapsedMs - run[i - 1].elapsedMs;
      }
    }
    return (meters: meters, milliseconds: milliseconds);
  }

  static WalkRoute parse(Object? json) {
    if (json is! List || json.length > maxPoints) {
      throw const FormatException('Некорректный маршрут');
    }
    return WalkRoute(
      json.map(
        (value) =>
            RoutePoint.parse(value) ??
            (throw const FormatException('Некорректная точка маршрута')),
      ),
    );
  }

  List<List<Object>> toJson() => points.map((point) => point.toJson()).toList();

  String toGpx() {
    final xml = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<gpx version="1.1" creator="DogWalk" xmlns="http://www.topografix.com/GPX/1/1">\n<trk><name>DogWalk</name>\n',
    );
    for (final run in segments) {
      xml.writeln('<trkseg>');
      for (final point in run) {
        xml.writeln(
          '<trkpt lat="${point.latitude}" lon="${point.longitude}"/>',
        );
      }
      xml.writeln('</trkseg>');
    }
    xml.write('</trk>\n</gpx>');
    return xml.toString();
  }
}
