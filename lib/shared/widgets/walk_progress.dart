import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/services/walk_goal.dart';
import '../../domain/services/walk_statistics.dart';

class WalkProgress extends ConsumerStatefulWidget {
  const WalkProgress({super.key, required this.goal});
  final WalkGoal goal;

  @override
  ConsumerState<WalkProgress> createState() => _WalkProgressState();
}

class _WalkProgressState extends ConsumerState<WalkProgress>
    with SingleTickerProviderStateMixin {
  late final particles = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void dispose() {
    particles.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final moving =
        ref.watch(foregroundProvider) &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (moving && !particles.isAnimating) particles.repeat();
    if (!moving && particles.isAnimating) particles.stop();
    final goal = widget.goal;
    final status = goal.normalReached
        ? 'Норма достигнута'
        : goal.minimumReached
        ? 'Минимум достигнут'
        : 'Время вместе';
    final elapsed = timerText(goal.elapsedMs);
    final display = elapsed.startsWith('00:') ? elapsed.substring(3) : elapsed;
    return Semantics(
      label:
          'Прогулка ${goal.minutes} минут. '
          'Минимум ${goal.minimumMinutes} минут, норма 30 минут.',
      child: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = math.min(constraints.maxWidth, 252.0);
            return RepaintBoundary(
              child: SizedBox.square(
                dimension: side,
                child: CustomPaint(
                  painter: _WalkRingPainter(
                    goal: goal,
                    phase: particles,
                    accent: theme.colorScheme.primary,
                    track: theme.colorScheme.primary.withValues(alpha: .15),
                    text: theme.colorScheme.onSurface,
                    muted: theme.colorScheme.onSurfaceVariant,
                    labelBackground: Color.alphaBlend(
                      theme.colorScheme.primary.withValues(alpha: .1),
                      theme.colorScheme.surface,
                    ),
                    textScaler: MediaQuery.textScalerOf(context),
                  ),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: side * .19),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              display,
                              style: TextStyle(
                                fontSize: elapsed.startsWith('00:') ? 52 : 43,
                                fontWeight: FontWeight.w400,
                                letterSpacing: -2,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            status,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: goal.minimumReached
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WalkRingPainter extends CustomPainter {
  _WalkRingPainter({
    required this.goal,
    required this.phase,
    required this.accent,
    required this.track,
    required this.text,
    required this.muted,
    required this.labelBackground,
    required this.textScaler,
  }) : super(repaint: phase);

  final WalkGoal goal;
  final Animation<double> phase;
  final Color accent, track, text, muted, labelBackground;
  final TextScaler textScaler;
  static const start = math.pi * 2 / 3;
  static const sweep = math.pi * 5 / 3;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .335;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(bounds, start, sweep, false, stroke);
    if (goal.progress > 0) {
      stroke.color = accent;
      canvas.drawArc(bounds, start, sweep * goal.progress, false, stroke);
      final glow = Paint()
        ..color = accent.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      final count = (goal.progress * 16).ceil().clamp(1, 16);
      for (var index = 0; index < count; index++) {
        final fraction = (index / count + phase.value) % 1;
        final angle = start + fraction * sweep * goal.progress;
        final drift = math.sin(index * 2.4 + phase.value * math.pi * 2) * 6;
        final position =
            center +
            Offset(math.cos(angle), math.sin(angle)) * (radius + drift);
        canvas.drawCircle(position, 2.5, glow);
        canvas.drawCircle(
          position,
          1 + index % 3 * .45,
          Paint()..color = accent.withValues(alpha: .35 + fraction * .55),
        );
      }
      final head = start + sweep * goal.progress;
      canvas.drawCircle(
        center + Offset(math.cos(head), math.sin(head)) * radius,
        4,
        Paint()..color = accent,
      );
    }
    for (final minutes in [0, goal.minimumMinutes, WalkGoal.normalMinutes]) {
      final angle = start + sweep * minutes / WalkGoal.normalMinutes;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final reached = goal.elapsedMs >= minutes * 60000;
      canvas.drawLine(
        center + direction * (radius - 7),
        center + direction * (radius + 7),
        Paint()
          ..color = reached ? accent : muted
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      final caption = minutes == 0
          ? 'начало'
          : minutes == WalkGoal.normalMinutes
          ? 'норма'
          : 'минимум';
      final label = TextPainter(
        text: TextSpan(
          style: TextStyle(fontFamily: 'Inter', color: reached ? accent : text),
          children: [
            TextSpan(
              text: '$minutes мин\n',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            TextSpan(
              text: caption,
              style: TextStyle(fontSize: 11, height: 1.4, color: muted),
            ),
          ],
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        textScaler: textScaler,
      )..layout(maxWidth: size.width / 3 - 14);
      final anchor = center + direction * (radius + 42);
      final width = label.width + 14;
      final height = label.height + 10;
      final box = Rect.fromLTWH(
        (anchor.dx - width / 2).clamp(3, size.width - width - 3),
        (anchor.dy - height / 2).clamp(3, size.height - height - 3),
        width,
        height,
      );
      canvas.drawLine(
        center + direction * (radius + 8),
        box.center,
        Paint()
          ..color = muted.withValues(alpha: .5)
          ..strokeWidth = 1,
      );
      final rounded = RRect.fromRectAndRadius(box, const Radius.circular(10));
      canvas.drawRRect(rounded, Paint()..color = labelBackground);
      canvas.drawRRect(
        rounded,
        Paint()
          ..color = (reached ? accent : muted).withValues(alpha: .25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      label.paint(canvas, box.topLeft + const Offset(7, 5));
    }
  }

  @override
  bool shouldRepaint(_WalkRingPainter old) =>
      old.goal != goal ||
      old.accent != accent ||
      old.track != track ||
      old.text != text ||
      old.muted != muted ||
      old.labelBackground != labelBackground ||
      old.textScaler != textScaler;
}
