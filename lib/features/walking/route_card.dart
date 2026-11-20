import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../data/repositories/street_tiles.dart';
import '../../domain/models/walk.dart';
import '../../domain/models/walk_route.dart';
import '../../shared/widgets/components.dart';

class WalkRoutePage extends ConsumerWidget {
  const WalkRoutePage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Маршрут прогулки')),
    body: ref
        .watch(walksProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text(readableError(error))),
          data: (walks) {
            final walk = walks.where((walk) => walk.id == id).firstOrNull;
            if (walk == null) {
              return const Center(child: Text('Прогулка не найдена'));
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  walk.placeName,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                RouteCard(walk: walk),
              ],
            );
          },
        ),
  );
}

class RouteCard extends ConsumerStatefulWidget {
  const RouteCard({super.key, required this.walk});
  final WalkEntry walk;

  @override
  ConsumerState<RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends ConsumerState<RouteCard> {
  bool streets = false;
  StreetTiles? tiles;

  @override
  void dispose() {
    tiles?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionHeading('Маршрут'),
      ref
          .watch(
            widget.walk.isActive
                ? liveWalkRouteProvider(widget.walk.id)
                : walkRouteProvider(widget.walk.id),
          )
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Panel(child: Text(readableError(error))),
            data: (route) => route == null
                ? const Panel(
                    child: Text('GPS не успел записать точки этой прогулки.'),
                  )
                : _body(context, route),
          ),
    ],
  );

  Widget _body(BuildContext context, WalkRoute route) {
    final metrics = route.metrics;
    final distance = metrics.meters < 1000
        ? '${metrics.meters.round()} м'
        : '${NumberFormat('0.00', 'ru').format(metrics.meters / 1000)} км';
    final secondsPerKm = metrics.meters > 0
        ? (metrics.milliseconds / metrics.meters).round()
        : null;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Metric('По GPS', distance, icon: Icons.route_outlined),
              ),
              if (secondsPerKm != null)
                Expanded(
                  child: Metric(
                    'Темп по GPS',
                    '${secondsPerKm ~/ 60}:${(secondsPerKm % 60).toString().padLeft(2, '0')} / км',
                    icon: Icons.speed_outlined,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1.25,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final projection = _RouteProjection(
                    route,
                    constraints.biggest,
                  );
                  final colors = Theme.of(context).colorScheme;
                  return InteractiveViewer(
                    maxScale: 5,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: colors.surfaceContainerHighest),
                        if (streets && tiles != null)
                          _StreetLayer(projection: projection, tiles: tiles!),
                        CustomPaint(
                          painter: _RoutePainter(
                            projection,
                            colors.primary,
                            colors.surface,
                            colors.outlineVariant,
                            grid: !streets,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          if (route.points.length == 1) ...[
            const SizedBox(height: 8),
            Text(
              'Записана одна точка GPS',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (streets)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => ref.read(bridgeProvider).openMapAttribution(),
                child: const Text('© OpenStreetMap contributors'),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  streets = !streets;
                  if (streets) {
                    tiles ??= StreetTiles(ref.read(tileCachePathProvider));
                  }
                }),
                icon: const Icon(Icons.map_outlined),
                label: Text(streets ? 'Схема без карты' : 'Загрузить карту'),
              ),
              TextButton.icon(
                onPressed: () async {
                  try {
                    final saved = await ref
                        .read(bridgeProvider)
                        .exportFile(
                          route.toGpx(),
                          'application/gpx+xml',
                          'DogWalk-${widget.walk.localStartDate}.gpx',
                        );
                    if (saved && context.mounted) {
                      showMessage(context, 'Маршрут сохранён в GPX');
                    }
                  } catch (error) {
                    if (context.mounted) {
                      showMessage(context, readableError(error));
                    }
                  }
                },
                icon: const Icon(Icons.download_outlined),
                label: const Text('GPX'),
              ),
            ],
          ),
          if (!streets)
            Text(
              'Карта улиц загружается из OpenStreetMap по запросу.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _RouteProjection {
  _RouteProjection(WalkRoute route, this.size) {
    final originX = (route.points.first.longitude + 180) / 360;
    runs = route.segments
        .map(
          (run) => run.map((point) {
            final x = (point.longitude + 180) / 360;
            final sin = math.sin(
              point.latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180,
            );
            return Offset(
              x + (originX - x).round(),
              .5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi),
            );
          }).toList(),
        )
        .toList();
    var left = runs.first.first.dx, right = left;
    var top = runs.first.first.dy, bottom = top;
    for (final point in runs.expand((run) => run)) {
      left = math.min(left, point.dx);
      right = math.max(right, point.dx);
      top = math.min(top, point.dy);
      bottom = math.max(bottom, point.dy);
    }
    const maxScale = 256.0 * (1 << 19);
    scale = math
        .min(
          (size.width - 52).clamp(1, double.infinity) /
              math.max(right - left, 1 / maxScale),
          (size.height - 52).clamp(1, double.infinity) /
              math.max(bottom - top, 1 / maxScale),
        )
        .clamp(256.0, maxScale);
    origin =
        size.center(Offset.zero) -
        Rect.fromLTRB(left, top, right, bottom).center * scale;
    zoom = (math.log(scale / 256) / math.ln2).floor().clamp(0, 19);
  }

  final Size size;
  late final List<List<Offset>> runs;
  late final Offset origin;
  late final double scale;
  late final int zoom;
  Offset project(Offset world) => origin + world * scale;

  Iterable<({int x, int y, Rect bounds})> get visibleTiles sync* {
    final count = 1 << zoom;
    final width = scale / count;
    final left = (-origin.dx / width).floor(),
        right = ((size.width - origin.dx) / width).ceil();
    final top = (-origin.dy / width).floor().clamp(0, count),
        bottom = ((size.height - origin.dy) / width).ceil().clamp(0, count);
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        yield (
          x: x % count,
          y: y,
          bounds: Rect.fromLTWH(
            origin.dx + x * width,
            origin.dy + y * width,
            width + .2,
            width + .2,
          ),
        );
      }
    }
  }
}

class _StreetLayer extends StatefulWidget {
  const _StreetLayer({required this.projection, required this.tiles});
  final _RouteProjection projection;
  final StreetTiles tiles;

  @override
  State<_StreetLayer> createState() => _StreetLayerState();
}

class _StreetLayerState extends State<_StreetLayer> {
  late var images = _load();

  Future<List<({Rect rect, Uint8List? bytes})>> _load() => Future.wait([
    for (final tile in widget.projection.visibleTiles)
      widget.tiles
          .get(widget.projection.zoom, tile.x, tile.y)
          .then((bytes) => (rect: tile.bounds, bytes: bytes)),
  ]);

  @override
  void didUpdateWidget(covariant _StreetLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.projection, next = widget.projection;
    if (previous.size != next.size ||
        previous.origin != next.origin ||
        previous.scale != next.scale) {
      images = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder(
      future: images,
      builder: (context, snapshot) {
        final received = snapshot.data ?? [];
        if (received.every((tile) => tile.bytes == null)) {
          return Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                snapshot.connectionState == ConnectionState.waiting
                    ? 'Загружаем карту…'
                    : 'Карта недоступна',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          );
        }
        final layer = Stack(
          children: [
            for (final tile in received)
              if (tile.bytes != null)
                Positioned.fromRect(
                  rect: tile.rect,
                  child: Image.memory(
                    tile.bytes!,
                    fit: BoxFit.fill,
                    errorBuilder: (_, _, _) => const SizedBox.expand(),
                  ),
                ),
          ],
        );
        return dark
            ? ColorFiltered(
                colorFilter: const ColorFilter.matrix([
                  -.72,
                  0,
                  0,
                  0,
                  204,
                  0,
                  -.72,
                  0,
                  0,
                  217,
                  0,
                  0,
                  -.72,
                  0,
                  226,
                  0,
                  0,
                  0,
                  1,
                  0,
                ]),
                child: layer,
              )
            : layer;
      },
    );
  }
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(
    this.projection,
    this.line,
    this.halo,
    this.gridColor, {
    required this.grid,
  });
  final _RouteProjection projection;
  final Color line, halo, gridColor;
  final bool grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (grid) {
      final paint = Paint()..color = gridColor.withValues(alpha: .55);
      for (double x = 16; x < size.width; x += 24) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
      for (double y = 16; y < size.height; y += 24) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final run in projection.runs) {
      final path = Path()
        ..addPolygon(run.map(projection.project).toList(), false);
      canvas.drawPath(
        path,
        stroke
          ..color = halo
          ..strokeWidth = 9,
      );
      canvas.drawPath(
        path,
        stroke
          ..color = line
          ..strokeWidth = 5,
      );
    }
    final start = projection.project(projection.runs.first.first);
    final end = projection.project(projection.runs.last.last);
    canvas.drawCircle(start, 7, Paint()..color = halo);
    canvas.drawCircle(start, 4.5, Paint()..color = line);
    if ((start - end).distance >= 3) {
      canvas.drawCircle(end, 7, Paint()..color = halo);
      canvas.drawCircle(end, 4.5, Paint()..color = const Color(0xFFE99C49));
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.projection != projection ||
      oldDelegate.line != line ||
      oldDelegate.grid != grid ||
      oldDelegate.halo != halo ||
      oldDelegate.gridColor != gridColor;
}
