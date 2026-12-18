import 'package:flutter/material.dart';

const List<Color> heatmapGreenPalette = [
  Color(0xFFE8F5E8),
  Color(0xFFC8E6C9),
  Color(0xFFA5D6A7),
  Color(0xFF81C784),
  Color(0xFF66BB6A),
  Color(0xFF4CAF50),
  Color(0xFF43A047),
  Color(0xFF388E3C),
  Color(0xFF2E7D32),
  Color(0xFF1B5E20),
  Color(0xFF0D4F14),
];

Color heatmapColorForValue(int value, {required int maximumValue}) {
  if (maximumValue <= 0 || value <= 0) {
    return heatmapGreenPalette.first;
  }
  final colorIndex = ((value / maximumValue).clamp(0.0, 1.0) * 10)
      .round()
      .clamp(0, 10);
  return heatmapGreenPalette[colorIndex];
}
