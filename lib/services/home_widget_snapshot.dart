import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';
import 'package:track/bloc/habit_bloc.dart';

class HomeWidgetSnapshot {
  HomeWidgetSnapshot({
    required this.date,
    required this.habits,
    required this.doneCount,
    required this.hasHabits,
    required this.hasScheduledHabits,
    required this.isDark,
  }) : totalCount = habits.length;

  final DateTime date;
  final List<HomeWidgetHabit> habits;
  final int doneCount;
  final int totalCount;
  final bool hasHabits;
  final bool hasScheduledHabits;
  final bool isDark;

  Map<String, Object> toJson() => {
    'date': _dateKey(date),
    'habits': habits.map((habit) => habit.toJson()).toList(),
    'doneCount': doneCount,
    'totalCount': totalCount,
    'hasHabits': hasHabits,
    'hasScheduledHabits': hasScheduledHabits,
    'isDark': isDark,
  };

  static HomeWidgetSnapshot fromHabitState(
    HabitLoaded state, {
    DateTime? now,
    bool isDark = true,
  }) {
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

    return HomeWidgetSnapshot(
      date: today,
      habits: todayHabits,
      doneCount: todayHabits.where((habit) => habit.isComplete).length,
      hasHabits: activeHabits.isNotEmpty,
      hasScheduledHabits: todayHabits.isNotEmpty,
      isDark: isDark,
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

Future<void> syncHomeWidgets(HabitLoaded state, {bool? isDark}) async {
  if (!Platform.isAndroid) {
    return;
  }
  final storedIsDark = await HomeWidget.getWidgetData<bool>('flux_is_dark');
  final snapshot = HomeWidgetSnapshot.fromHabitState(
    state,
    isDark: isDark ?? storedIsDark ?? true,
  );
  await HomeWidget.saveWidgetData<bool>('flux_is_dark', snapshot.isDark);
  await HomeWidget.saveWidgetData<String>(
    'flux_snapshot',
    jsonEncode(snapshot.toJson()),
  );
  await HomeWidget.updateWidget(
    qualifiedAndroidName: 'com.example.track.FluxListWidgetProvider',
  );
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
