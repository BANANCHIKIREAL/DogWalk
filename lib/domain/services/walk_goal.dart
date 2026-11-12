import '../models/walk.dart';

class WalkGoal {
  const WalkGoal(this.elapsedMs, {this.minimumMinutes = 20});
  factory WalkGoal.forWalk(WalkEntry walk, int elapsedMs) => WalkGoal(
    elapsedMs,
    minimumMinutes:
        walk.walkType == 'morning' &&
            walk.localStart.weekday <= DateTime.saturday
        ? 15
        : 20,
  );
  final int elapsedMs;
  final int minimumMinutes;
  static const normalMinutes = 30;
  int get minutes => (elapsedMs < 0 ? 0 : elapsedMs) ~/ 60000;
  bool get minimumReached => elapsedMs >= minimumMinutes * 60000;
  bool get normalReached => elapsedMs >= normalMinutes * 60000;
  double get progress => (elapsedMs / (normalMinutes * 60000)).clamp(0.0, 1.0);
}
