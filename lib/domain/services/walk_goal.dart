class WalkGoal {
  const WalkGoal(this.elapsedMs);
  final int elapsedMs;
  static const minimumMinutes = 20, normalMinutes = 30;
  int get minutes => (elapsedMs < 0 ? 0 : elapsedMs) ~/ 60000;
  bool get minimumReached => elapsedMs >= minimumMinutes * 60000;
  bool get normalReached => elapsedMs >= normalMinutes * 60000;
  double get progress => (elapsedMs / (normalMinutes * 60000)).clamp(0.0, 1.0);
}
