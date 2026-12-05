import 'package:flutter/material.dart';

class CategoryVisuals {
  static const Map<String, IconData> iconMap = {
    'star': Icons.star_rounded,
    'local_parking': Icons.local_parking_rounded,
    'restaurant': Icons.restaurant_rounded,
    'person': Icons.person_rounded,
    'work': Icons.work_rounded,
    'flight': Icons.flight_rounded,
    'priority_high': Icons.priority_high_rounded,
    'place': Icons.place_rounded,
    'hiking': Icons.hiking_rounded,
    'camera': Icons.camera_alt_rounded,
    'shopping': Icons.shopping_bag_rounded,
    'home': Icons.home_rounded,
  };

  static const List<int> palette = [
    0xFFE53935,
    0xFF1E88E5,
    0xFFFB8C00,
    0xFF8E24AA,
    0xFF546E7A,
    0xFF00897B,
    0xFFD81B60,
    0xFF43A047,
  ];

  static IconData iconFor(String? key) => iconMap[key] ?? Icons.place_rounded;

  static Color colorFor(int? colorValue, BuildContext context) {
    if (colorValue != null) return Color(colorValue);
    return Theme.of(context).colorScheme.primary;
  }

  static String hexColorFor(int? colorValue) {
    final c = colorValue ?? 0xFF0E7490;
    final rgb = c & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
