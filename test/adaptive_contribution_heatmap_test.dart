import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/adaptive_contribution_heatmap.dart';

void main() {
  test('date labels use high-contrast colors for light and dark cells', () {
    expect(
      adaptiveHeatmapDateTextColor(const Color(0xFFE8F5E8)),
      AppColors.greydark,
    );
    expect(
      adaptiveHeatmapDateTextColor(const Color(0xFF0D4F14)),
      AppColors.white,
    );
  });
}
