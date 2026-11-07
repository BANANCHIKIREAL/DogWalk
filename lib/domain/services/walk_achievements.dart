import '../models/walk.dart';
import 'walk_statistics.dart';

enum AchievementMetric { walks, minutes, longest, streak, places, steps }

class WalkAchievement {
  const WalkAchievement(
    this.id,
    this.title,
    this.description,
    this.metric,
    this.target,
  );
  final String id, title, description;
  final AchievementMetric metric;
  final int target;

  String get settingKey => 'achievement.$id';

  static const catalog = [
    WalkAchievement(
      'first',
      'Первая прогулка',
      'Сохраните первую прогулку',
      AchievementMetric.walks,
      1,
    ),
    WalkAchievement(
      'ten',
      'Начало пути',
      'Сохраните 10 прогулок',
      AchievementMetric.walks,
      10,
    ),
    WalkAchievement(
      'fifty',
      'Активный хозяин',
      'Сохраните 50 прогулок',
      AchievementMetric.walks,
      50,
    ),
    WalkAchievement(
      'hundred',
      'Профессионал',
      'Сохраните 100 прогулок',
      AchievementMetric.walks,
      100,
    ),
    WalkAchievement(
      'half_hour',
      'Полчаса вместе',
      'Гуляйте 30 минут за одну прогулку',
      AchievementMetric.longest,
      30,
    ),
    WalkAchievement(
      'marathon',
      'Марафонец',
      'Наберите 600 минут прогулок',
      AchievementMetric.minutes,
      600,
    ),
    WalkAchievement(
      'week',
      'Неделя на лапах',
      'Гуляйте 7 дней подряд',
      AchievementMetric.streak,
      7,
    ),
    WalkAchievement(
      'explorer',
      'Исследователь',
      'Погуляйте в 5 разных местах',
      AchievementMetric.places,
      5,
    ),
    WalkAchievement(
      'steps',
      'Десять тысяч шагов',
      'Наберите 10 000 записанных шагов',
      AchievementMetric.steps,
      10000,
    ),
  ];
}

Map<AchievementMetric, int> achievementProgress(WalkStats stats) {
  final days = stats.walks.map((walk) => walk.localStartDate).toSet().toList()
    ..sort();
  DateTime? previous;
  var streak = 0, longestStreak = 0;
  for (final date in days) {
    final day = DateTime.tryParse('${date}T00:00:00Z');
    if (day == null) continue;
    streak = previous != null && day.difference(previous).inDays == 1
        ? streak + 1
        : 1;
    if (streak > longestStreak) longestStreak = streak;
    previous = day;
  }
  return {
    AchievementMetric.walks: stats.count,
    AchievementMetric.minutes: stats.totalMs ~/ 60000,
    AchievementMetric.longest: stats.longestMs ~/ 60000,
    AchievementMetric.streak: longestStreak,
    AchievementMetric.places: stats.walks.map(_placeKey).toSet().length,
    AchievementMetric.steps: stats.walks.fold(
      0,
      (total, walk) => total + (walk.steps ?? 0),
    ),
  };
}

String _placeKey(WalkEntry walk) =>
    walk.placeId ?? walk.placeName.trim().toLowerCase();
