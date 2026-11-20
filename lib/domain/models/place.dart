class WalkPlace {
  const WalkPlace({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.colorArgb,
    this.archived = false,
  });
  final String id, name, iconKey;
  final int colorArgb;
  final bool archived;
  static const defaultColor = 0xFF718C79;
  static const icons = [
    'pin',
    'park',
    'forest',
    'home',
    'water',
    'city',
    'trail',
    'paw',
    'beach',
    'field',
    'mountain',
    'flower',
    'leaf',
    'camp',
    'bike',
    'dog',
    'boat',
    'square',
    'compass',
    'sun',
    'steps',
    'yard',
    'wind',
    'moon',
  ];
  factory WalkPlace.fromSql(Map<String, dynamic> row) => WalkPlace(
    id: row['id'] as String,
    name: row['name'] as String,
    iconKey: row['icon_key'] as String,
    colorArgb: row['color_argb'] as int,
    archived: row['archived'] == 1 || row['archived'] == true,
  );
  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'icon_key': iconKey,
    'color_argb': colorArgb,
    'archived': archived ? 1 : 0,
  };
}
