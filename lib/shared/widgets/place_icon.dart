import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';

const placeIcons = <String, IconData>{
  'pin': Icons.location_on_outlined,
  'park': Icons.park_outlined,
  'forest': Icons.forest_outlined,
  'home': Icons.home_outlined,
  'water': Icons.water_outlined,
  'city': Icons.location_city_outlined,
  'trail': Icons.hiking_outlined,
  'paw': Icons.pets_outlined,
  'beach': Icons.beach_access_outlined,
  'field': Icons.grass_outlined,
  'mountain': Icons.landscape_outlined,
  'flower': Icons.local_florist_outlined,
  'leaf': Icons.eco_outlined,
  'camp': Icons.holiday_village_outlined,
  'bike': Icons.directions_bike_outlined,
  'dog': Icons.cruelty_free_outlined,
  'boat': Icons.sailing_outlined,
  'square': Icons.account_balance_outlined,
  'compass': Icons.explore_outlined,
  'sun': Icons.wb_sunny_outlined,
  'steps': Icons.directions_walk_outlined,
  'yard': Icons.warehouse_outlined,
  'wind': Icons.air_outlined,
  'moon': Icons.nights_stay_outlined,
};
const placeIconNames = <String, String>{
  'pin': 'Метка',
  'park': 'Парк',
  'forest': 'Лес',
  'home': 'Дом',
  'water': 'Вода',
  'city': 'Город',
  'trail': 'Тропа',
  'paw': 'Лапа',
  'beach': 'Пляж',
  'field': 'Луг',
  'mountain': 'Горы',
  'flower': 'Цветы',
  'leaf': 'Лист',
  'camp': 'Кемпинг',
  'bike': 'Велодорожка',
  'dog': 'Собака',
  'boat': 'Берег',
  'square': 'Площадь',
  'compass': 'Компас',
  'sun': 'Солнце',
  'steps': 'Шаги',
  'yard': 'Двор',
  'wind': 'Поле',
  'moon': 'Ночь',
};
const placeColors = <int>[
  0xFFA8D890,
  0xFF78D6A7,
  0xFFA9E46F,
  0xFFD9E877,
  0xFFE8CB79,
  0xFFF1AD78,
  0xFFEF927E,
  0xFFE18199,
  0xFFD59BB7,
  0xFFB79BDD,
  0xFF9FAFF1,
  0xFF81B8EC,
  0xFF7FD4D8,
  0xFF73C1B2,
  0xFFA0B982,
  0xFFC9BE8F,
  0xFFD5A78B,
  0xFFAF9593,
  0xFFB2A7C4,
  0xFFA0B4B9,
  0xFF81A397,
  0xFF8AAB70,
  0xFFC2C6B9,
  0xFFE4E5D3,
];

class PlaceIcon extends ConsumerStatefulWidget {
  const PlaceIcon({
    super.key,
    required this.iconKey,
    required this.colorArgb,
    this.size = 28,
    this.animate = true,
  });
  final String iconKey;
  final int colorArgb;
  final double size;
  final bool animate;
  @override
  ConsumerState<PlaceIcon> createState() => _PlaceIconState();
}

class _PlaceIconState extends ConsumerState<PlaceIcon>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moving =
        widget.animate &&
        ref.watch(foregroundProvider) &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (moving && !controller.isAnimating) controller.repeat();
    if (!moving && controller.isAnimating) {
      controller.stop();
      controller.value = 0;
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final phase = math.sin(controller.value * 2 * math.pi);
        final sway = {
          'park',
          'forest',
          'field',
          'beach',
        }.contains(widget.iconKey);
        return Transform.translate(
          offset: Offset(
            widget.iconKey == 'water' ? phase * 2 : 0,
            widget.iconKey == 'paw' ? -phase.abs() * 3 : 0,
          ),
          child: Transform.rotate(
            angle: sway ? phase * .10 : 0,
            child: Transform.scale(
              scale: widget.iconKey == 'pin' || widget.iconKey == 'home'
                  ? 1 + phase * .05
                  : 1,
              child: child,
            ),
          ),
        );
      },
      child: Icon(
        placeIcons[widget.iconKey] ?? Icons.location_on_outlined,
        color: Color(widget.colorArgb),
        size: widget.size,
      ),
    );
  }
}
