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
};
const placeColors = <int>[
  0xFF718C79,
  0xFF4A8D78,
  0xFF557DAD,
  0xFF669FA7,
  0xFFB08351,
  0xFFC17D61,
  0xFFB46C75,
  0xFF9A7E9E,
  0xFF8B9270,
  0xFFB49B50,
  0xFF7B899E,
  0xFF746B60,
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
