import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/theme/heatmap_colors.dart';

class HomeWidgetSnapshot {
  HomeWidgetSnapshot({
    required this.date,
    required this.habits,
    required this.doneCount,
    required this.bestStreak,
    required this.hasHabits,
    required this.hasScheduledHabits,
    required this.heatmapColors,
  }) : totalCount = habits.length;

  final DateTime date;
  final List<HomeWidgetHabit> habits;
  final int doneCount;
  final int totalCount;
  final int bestStreak;
  final bool hasHabits;
  final bool hasScheduledHabits;
  final List<int> heatmapColors;

  Map<String, Object> toJson() => {
    'date': _dateKey(date),
    'habits': habits.map((habit) => habit.toJson()).toList(),
    'doneCount': doneCount,
    'totalCount': totalCount,
    'bestStreak': bestStreak,
    'hasHabits': hasHabits,
    'hasScheduledHabits': hasScheduledHabits,
    'heatmapColors': heatmapColors,
  };

  static HomeWidgetSnapshot fromHabitState(HabitLoaded state, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final activeHabits = state.habits.entries
        .where((entry) => entry.value.isActive)
        .toList();
    final todayHabits = <HomeWidgetHabit>[];
    for (final entry in activeHabits) {
      final habit = entry.value;
      if (!habit.isScheduledOn(today)) {
        continue;
      }
      final candidateLog = state.todayLogs[entry.key];
      final log =
          candidateLog != null &&
              _day(candidateLog.date).isAtSameMomentAs(today)
          ? candidateLog
          : null;
      final target = log?.target ?? habit.completionTarget;
      final count = (log?.count ?? 0).clamp(0, target).toInt();
      todayHabits.add(
        HomeWidgetHabit(
          id: habit.habitId,
          name: entry.key,
          count: count,
          target: target,
          streak: habit.currentStreak,
        ),
      );
    }

    final byDate = <DateTime, int>{
      for (final entry in state.heatmapEntries) _day(entry.date): entry.count,
    };
    final maximum = byDate.values.fold<int>(
      0,
      (value, count) => count > value ? count : value,
    );
    final start = today.subtract(
      Duration(days: today.weekday - DateTime.monday + 84),
    );
    final heatmapColors = <int>[];
    for (var week = 0; week < 13; week++) {
      for (var weekday = 0; weekday < 7; weekday++) {
        final date = start.add(Duration(days: week * 7 + weekday));
        heatmapColors.add(
          heatmapColorForValue(
            byDate[date] ?? 0,
            maximumValue: maximum,
          ).toARGB32(),
        );
      }
    }

    return HomeWidgetSnapshot(
      date: today,
      habits: todayHabits,
      doneCount: todayHabits.where((habit) => habit.isComplete).length,
      bestStreak: todayHabits.fold<int>(
        0,
        (value, habit) => habit.streak > value ? habit.streak : value,
      ),
      hasHabits: activeHabits.isNotEmpty,
      hasScheduledHabits: todayHabits.isNotEmpty,
      heatmapColors: heatmapColors,
    );
  }
}

class HomeWidgetHabit {
  const HomeWidgetHabit({
    required this.id,
    required this.name,
    required this.count,
    required this.target,
    required this.streak,
  });

  final String id;
  final String name;
  final int count;
  final int target;
  final int streak;

  bool get isComplete => count >= target;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'count': count,
    'target': target,
    'streak': streak,
  };
}

Future<void> syncHomeWidgets(
  HabitLoaded state, {
  bool renderHeatmap = true,
}) async {
  if (!Platform.isAndroid) {
    return;
  }
  final snapshot = HomeWidgetSnapshot.fromHabitState(state);
  await HomeWidget.saveWidgetData<String>(
    'flux_snapshot',
    jsonEncode(snapshot.toJson()),
  );
  if (renderHeatmap) {
    await HomeWidget.saveWidgetData<String>('flux_heatmap_rendered_date', '');
    try {
      await HomeWidget.renderFlutterWidget(
        HomeWidgetHeatmap(colors: snapshot.heatmapColors),
        key: 'flux_heatmap',
        logicalSize: const Size(205, 90),
        pixelRatio: 2,
      );
      await HomeWidget.saveWidgetData<String>(
        'flux_heatmap_rendered_date',
        _dateKey(snapshot.date),
      );
    } catch (error, stackTrace) {
      debugPrint(
        'Could not render the widget heatmap; using native colors: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }
  await Future.wait([
    HomeWidget.updateWidget(
      qualifiedAndroidName: 'com.example.track.FluxProgressWidgetProvider',
    ),
    HomeWidget.updateWidget(
      qualifiedAndroidName: 'com.example.track.FluxListWidgetProvider',
    ),
    HomeWidget.updateWidget(
      qualifiedAndroidName: 'com.example.track.FluxHeatmapWidgetProvider',
    ),
  ]);
}

class HomeWidgetHeatmap extends StatelessWidget {
  const HomeWidgetHeatmap({super.key, required this.colors});

  final List<int> colors;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(205, 90),
    painter: _HomeWidgetHeatmapPainter(colors),
  );
}

class _HomeWidgetHeatmapPainter extends CustomPainter {
  const _HomeWidgetHeatmapPainter(this.colors);

  final List<int> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 10.0;
    const gap = 3.0;
    final paint = Paint();
    for (var index = 0; index < 91; index++) {
      final column = index ~/ 7;
      final row = index % 7;
      paint.color = Color(colors[index]);
      final left = column * (cell + gap);
      final top = row * (cell + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, cell, cell),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HomeWidgetHeatmapPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
