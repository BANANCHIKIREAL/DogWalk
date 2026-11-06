import 'package:flutter/material.dart';

import '../../domain/services/walk_goal.dart';

class WalkProgress extends StatelessWidget {
  const WalkProgress({super.key, required this.elapsedMs, this.color});
  final int elapsedMs;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final goal = WalkGoal(elapsedMs),
        accent = color ?? Theme.of(context).colorScheme.primary;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label:
          'Прогулка ${goal.minutes} минут. Минимум 20 минут, норма 30 минут.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AnimatedSwitcher(
                duration: Duration(milliseconds: reduced ? 0 : 280),
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, .2),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: Text(
                  '${goal.minutes} мин',
                  key: ValueKey(goal.minutes),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedSwitcher(
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerRight,
                    children: [...previous, ?current],
                  ),
                  duration: Duration(milliseconds: reduced ? 0 : 300),
                  child: Text(
                    goal.normalReached
                        ? 'Норма достигнута'
                        : goal.minimumReached
                        ? 'Минимум достигнут'
                        : 'Время прогулки',
                    key: ValueKey(
                      goal.minimumReached.toString() +
                          goal.normalReached.toString(),
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.end,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) => Stack(
              clipBehavior: Clip.none,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: goal.progress),
                  duration: Duration(milliseconds: reduced ? 0 : 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                    color: accent,
                    backgroundColor: accent.withValues(alpha: .12),
                  ),
                ),
                Positioned(
                  left: constraints.maxWidth * 2 / 3 - 1,
                  top: -3,
                  child: Container(
                    width: 2,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('0', style: Theme.of(context).textTheme.bodySmall),
              const Spacer(),
              Text(
                '20 мин\nМинимум',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: goal.minimumReached ? accent : null),
              ),
              const SizedBox(width: 20),
              Text(
                '30 мин\nНорма',
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: goal.normalReached ? accent : null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
