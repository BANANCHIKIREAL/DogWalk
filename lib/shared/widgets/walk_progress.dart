import 'package:flutter/material.dart';

import '../../domain/services/walk_goal.dart';

class WalkProgress extends StatelessWidget {
  const WalkProgress({super.key, required this.elapsedMs});
  final int elapsedMs;

  @override
  Widget build(BuildContext context) {
    final goal = WalkGoal(elapsedMs);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final muted = theme.colorScheme.onSurfaceVariant;
    final accent = Color(dark ? 0xFFAED8AE : 0xFF38654E);
    final track = Color(dark ? 0xFF303A34 : 0xFFE8EFE9);
    final status = goal.normalReached
        ? 'Норма достигнута'
        : goal.minimumReached
        ? 'Минимум достигнут'
        : 'До минимума';
    final duration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 450,
    );
    return Semantics(
      label:
          'Прогулка ${goal.minutes} минут. Минимум 20 минут, норма 30 минут.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedSwitcher(
                duration: duration,
                child: Text(
                  '${goal.minutes} мин',
                  key: ValueKey(goal.minutes),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedSwitcher(
                    duration: duration,
                    child: Container(
                      key: ValueKey(status),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: track,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: accent,
                        ),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          TweenAnimationBuilder<double>(
            tween: Tween(end: goal.progress * WalkGoal.normalMinutes),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (context, minutes, _) => Row(
              children: [
                Expanded(
                  flex: WalkGoal.minimumMinutes,
                  child: _Segment(
                    value: (minutes / WalkGoal.minimumMinutes).clamp(0.0, 1.0),
                    track: track,
                    colors: const [Color(0xFF4C785E), Color(0xFF79AC83)],
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: WalkGoal.normalMinutes - WalkGoal.minimumMinutes,
                  child: _Segment(
                    value:
                        ((minutes - WalkGoal.minimumMinutes) /
                                (WalkGoal.normalMinutes -
                                    WalkGoal.minimumMinutes))
                            .clamp(0.0, 1.0),
                    track: track,
                    colors: const [Color(0xFF79AC83), Color(0xFFB5DFAA)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: WalkGoal.minimumMinutes,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '0',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    Flexible(
                      child: Text(
                        '20 мин\nМинимум',
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: goal.minimumReached ? accent : muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: WalkGoal.normalMinutes - WalkGoal.minimumMinutes,
                child: Text(
                  '30 мин\nНорма',
                  textAlign: TextAlign.right,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: goal.normalReached ? accent : muted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.value,
    required this.track,
    required this.colors,
  });
  final double value;
  final Color track;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: SizedBox(
      height: 12,
      child: LayoutBuilder(
        builder: (context, constraints) => ColoredBox(
          color: track,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: constraints.maxWidth * value,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colors.first,
                        Color.lerp(colors.first, colors.last, value)!,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
