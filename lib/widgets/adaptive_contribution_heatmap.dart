import 'package:contribution_heatmap/contribution_heatmap.dart';
import 'package:flutter/material.dart';
import 'package:track/theme/colors.dart';

class AdaptiveContributionHeatmap extends StatelessWidget {
  const AdaptiveContributionHeatmap({
    super.key,
    required this.entries,
    required this.minDate,
    required this.maxDate,
    required this.monthTextStyle,
    required this.onCellTap,
  });

  final List<ContributionEntry> entries;
  final DateTime minDate;
  final DateTime maxDate;
  final TextStyle monthTextStyle;
  final void Function(DateTime date, int value)? onCellTap;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final textScaler = MediaQuery.textScalerOf(context);

    return Stack(
      children: [
        ContributionHeatmap(
          minDate: minDate,
          maxDate: maxDate,
          heatmapColor: HeatmapColor.green,
          showMonthLabels: true,
          showWeekdayLabels: false,
          showCellDate: false,
          cellSize: 24,
          cellSpacing: 3,
          padding: const EdgeInsets.all(16),
          splittedMonthView: true,
          startWeekday: DateTime.monday,
          monthTextStyle: monthTextStyle,
          entries: entries,
          onCellTap: onCellTap,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _HeatmapDatePainter(
                entries: entries,
                minDate: _HeatmapDatePainter._dayKey(minDate),
                maxDate: _HeatmapDatePainter._dayKey(maxDate),
                monthTextStyle: monthTextStyle.copyWith(height: 1),
                textScaler: textScaler,
                locale: locale,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeatmapDatePainter extends CustomPainter {
  _HeatmapDatePainter({
    required this.entries,
    required this.minDate,
    required this.maxDate,
    required this.monthTextStyle,
    required this.textScaler,
    required this.locale,
  }) : _valuesByDate = {
         for (final entry in entries) _dayKey(entry.date): entry.count,
       },
       _maximumValue = entries.isEmpty
           ? 0
           : entries
                 .map((entry) => entry.count)
                 .reduce((left, right) => left > right ? left : right);

  final List<ContributionEntry> entries;
  final DateTime minDate;
  final DateTime maxDate;
  final TextStyle monthTextStyle;
  final TextScaler textScaler;
  final Locale locale;

  final Map<DateTime, int> _valuesByDate;
  final int _maximumValue;

  static const double _cellSize = 24;
  static const double _cellSpacing = 3;
  static const double _padding = 16;
  // The package exposes one date-label color for every cell, so mirror its
  // green scale here.
  static const List<Color> _greenPalette = [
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

  @override
  void paint(Canvas canvas, Size size) {
    final monthLabelPainter = TextPainter(
      text: TextSpan(text: 'MMM', style: monthTextStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      locale: locale,
    )..layout();
    final gridTop = _padding + monthLabelPainter.height + 6;

    final dates = _dateSequence();
    final dateStyle = const TextStyle(
      fontFamily: 'schibstedGrotesk',
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1,
    );

    for (var index = 0; index < dates.length; index++) {
      final date = dates[index];
      if (date == null) {
        continue;
      }

      final value = _valuesByDate[date] ?? 0;
      final background = _colorForValue(value);
      final foreground = _bestContrastColor(background);
      final painter = TextPainter(
        text: TextSpan(
          text: date.day.toString(),
          style: dateStyle.copyWith(color: foreground),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        locale: locale,
      )..layout();

      if (painter.width > _cellSize - 2 || painter.height > _cellSize - 2) {
        continue;
      }

      final column = index ~/ 7;
      final row = index % 7;
      final cellLeft = _padding + column * (_cellSize + _cellSpacing);
      final cellTop = gridTop + row * (_cellSize + _cellSpacing);
      painter.paint(
        canvas,
        Offset(
          cellLeft + (_cellSize - painter.width) / 2,
          cellTop + (_cellSize - painter.height) / 2,
        ),
      );
    }
  }

  List<DateTime?> _dateSequence() {
    final sequence = <DateTime?>[];
    final leadingEmptyCells = minDate.weekday - DateTime.monday;
    sequence.addAll(List<DateTime?>.filled(leadingEmptyCells, null));

    var cursor = minDate;
    var previousMonth = minDate.month;
    while (!cursor.isAfter(maxDate)) {
      if (cursor.month != previousMonth) {
        sequence.addAll(List<DateTime?>.filled(7, null));
        previousMonth = cursor.month;
      }
      sequence.add(cursor);
      cursor = cursor.add(const Duration(days: 1));
    }

    final trailingEmptyCells = DateTime.sunday - maxDate.weekday;
    sequence.addAll(List<DateTime?>.filled(trailingEmptyCells, null));
    return sequence;
  }

  Color _colorForValue(int value) {
    if (_maximumValue <= 0 || value <= 0) {
      return _greenPalette.first;
    }
    final intensity = (value / _maximumValue).clamp(0.0, 1.0);
    final colorIndex = (intensity * 10).round().clamp(0, 10);
    return _greenPalette[colorIndex];
  }

  Color _bestContrastColor(Color background) {
    return adaptiveHeatmapDateTextColor(background);
  }

  static DateTime _dayKey(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  @override
  bool shouldRepaint(covariant _HeatmapDatePainter oldDelegate) {
    return oldDelegate.entries != entries ||
        oldDelegate.minDate != minDate ||
        oldDelegate.maxDate != maxDate ||
        oldDelegate.monthTextStyle != monthTextStyle ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.locale != locale;
  }
}

Color adaptiveHeatmapDateTextColor(Color cellColor) {
  final luminance = cellColor.computeLuminance();
  final darkContrast = (luminance + 0.05) / 0.05;
  final lightContrast = 1.05 / (luminance + 0.05);
  return lightContrast > darkContrast ? AppColors.white : AppColors.greydark;
}
