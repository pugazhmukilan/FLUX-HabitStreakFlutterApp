import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:track/Models/habit_analytics.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/theme/colors.dart';

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key});

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  AnalyticsRange _range = AnalyticsRange.last30Days;
  List<HabitAnalytics> _habits = const [];
  final Set<String> _selectedHabits = <String>{};

  @override
  void initState() {
    super.initState();
    _habits = context.read<HabitBloc>().computeAnalytics(_range);
  }

  void _selectRange(AnalyticsRange range) {
    if (range == _range) {
      return;
    }
    setState(() {
      _range = range;
      _habits = context.read<HabitBloc>().computeAnalytics(range);
      _selectedHabits.retainWhere(
        (name) => _habits.any((habit) => habit.habitName == name),
      );
    });
  }

  void _toggleHabit(String habitName) {
    setState(() {
      if (!_selectedHabits.remove(habitName)) {
        _selectedHabits.add(habitName);
      }
      if (_selectedHabits.length == _habits.length) {
        _selectedHabits.clear();
      }
    });
  }

  void _selectAllHabits() {
    if (_selectedHabits.isEmpty) {
      return;
    }
    setState(() {
      _selectedHabits.clear();
    });
  }

  List<HabitAnalytics> get _visibleHabits {
    if (_selectedHabits.isEmpty) {
      return _habits;
    }
    return _habits
        .where((habit) => _selectedHabits.contains(habit.habitName))
        .toList();
  }

  Color _dividerColor(bool isDark) {
    return isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.06);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.greylight : AppColors.greydark;
    final mutedColor = isDark
        ? AppColors.greylight.withValues(alpha: 0.6)
        : AppColors.greydark.withValues(alpha: 0.55);
    final visibleHabits = _visibleHabits;

    return Scaffold(
      appBar: AppBar(
        leadingWidth: 40,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            iconSize: 24,
            icon: Icon(Icons.arrow_back, color: textColor),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        title: Text(
          'Analytics',
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'How analytics are calculated',
            icon: const Icon(Icons.info_outline_rounded),
            color: textColor,
            onPressed: () =>
                _showMethodology(context, textColor, mutedColor, isDark),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _buildRangeSelector(textColor),
          const SizedBox(height: 12),
          if (_habits.isNotEmpty) ...[
            _buildHabitFilter(textColor),
            const SizedBox(height: 16),
          ],
          if (_habits.isEmpty)
            _buildEmptyState(textColor, mutedColor)
          else if (visibleHabits.isEmpty)
            _buildEmptyState(textColor, mutedColor)
          else ...[
            _buildSummary(visibleHabits, textColor, mutedColor),
            const SizedBox(height: 20),
            Divider(height: 1, thickness: 1, color: _dividerColor(isDark)),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Habits',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                Text(
                  '${visibleHabits.length} of ${_habits.length}',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 12,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < visibleHabits.length; i++) ...[
              if (i > 0)
                Divider(height: 1, thickness: 1, color: _dividerColor(isDark)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: _buildHabitCard(
                  visibleHabits[i],
                  textColor,
                  mutedColor,
                  isDark,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRangeSelector(Color textColor) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final range in AnalyticsRange.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(range.label),
                selected: _range == range,
                showCheckmark: false,
                onSelected: (_) => _selectRange(range),
                selectedColor: AppColors.greenprimary,
                backgroundColor: Colors.transparent,
                labelStyle: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _range == range ? AppColors.white : textColor,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: _range == range
                        ? AppColors.greenprimary
                        : textColor.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHabitFilter(Color textColor) {
    final habitNames = _habits.map((habit) => habit.habitName).toList()..sort();
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildHabitChip('All habits', null, textColor),
          for (final habitName in habitNames)
            _buildHabitChip(habitName, habitName, textColor),
        ],
      ),
    );
  }

  Widget _buildHabitChip(String label, String? habitName, Color textColor) {
    final isAll = habitName == null;
    final selected = isAll
        ? _selectedHabits.isEmpty
        : _selectedHabits.contains(habitName);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) {
          if (habitName == null) {
            _selectAllHabits();
          } else {
            _toggleHabit(habitName);
          }
        },
        selectedColor: AppColors.greenprimary.withValues(alpha: 0.15),
        backgroundColor: Colors.transparent,
        labelStyle: TextStyle(
          fontFamily: 'schibstedGrotesk',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.greenprimary : textColor,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected
                ? AppColors.greenprimary
                : textColor.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }

  void _showMethodology(
    BuildContext context,
    Color textColor,
    Color mutedColor,
    bool isDark,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.greydark : AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.82,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: mutedColor.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Icon(
                        Icons.insights_rounded,
                        color: AppColors.greenprimary,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'How analytics work',
                        style: TextStyle(
                          fontFamily: 'schibstedGrotesk',
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Every number below is derived from your daily habit logs '
                    'inside the selected range.',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 12,
                      height: 1.4,
                      color: mutedColor,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildMethodItem(
                    'Tracked days',
                    'Only the weekdays scheduled for a habit are counted. Days '
                        'counted run from the start of the selected range (or '
                        'your first log, whichever is later) up to today. Days '
                        'before a habit existed and days it is not scheduled '
                        'for are excluded.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Completed and missed',
                    'A day counts as completed when its habit log is true. '
                        'Missed days are tracked days minus completed days.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Completion rate and score',
                    'Completion rate = completed days ÷ tracked days. The '
                        'consistency score is that rate shown as a whole '
                        'percentage.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Streaks',
                    'Current streak comes from the habit record and updates '
                        'when you complete a day. Best in range is the longest '
                        'run of consecutive completed days inside the selected '
                        'range.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Last 7 days',
                    'The seven most recent days, oldest to newest. A hollow '
                        'circle means the habit did not exist or was not '
                        'scheduled on that date.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Weekday and monthly rates',
                    'The same completed ÷ tracked calculation grouped by '
                        'weekday or calendar month. Only scheduled days inside '
                        'the selected range are included.',
                    mutedColor,
                  ),
                  _buildMethodItem(
                    'Insights',
                    'Short observations generated from your score, streak, '
                        'strongest and weakest weekday, 30-day trend, and last '
                        'completion date.',
                    mutedColor,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMethodItem(String title, String body, Color mutedColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.greenprimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 12.5,
              height: 1.4,
              color: mutedColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(Color textColor, Color mutedColor) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: mutedColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.insights_rounded, color: mutedColor, size: 30),
            ),
            const SizedBox(height: 16),
            Text(
              'No habits to analyse',
              style: TextStyle(
                fontFamily: 'schibstedGrotesk',
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Add a habit and complete it to unlock insights.',
              style: TextStyle(
                fontFamily: 'schibstedGrotesk',
                fontSize: 13,
                color: mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(
    List<HabitAnalytics> habits,
    Color textColor,
    Color mutedColor,
  ) {
    final average = habits.isEmpty
        ? 0.0
        : habits.map((h) => h.consistencyScore).reduce((a, b) => a + b) /
              habits.length;
    final completed = habits.fold<int>(0, (sum, h) => sum + h.completedDays);
    final tracked = habits.fold<int>(0, (sum, h) => sum + h.trackedDays);
    final missed = habits.fold<int>(0, (sum, h) => sum + h.missedDays);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Overall consistency',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: mutedColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${average.round()}%',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: AppColors.greenprimary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '${habits.length} ${habits.length == 1 ? 'habit' : 'habits'}',
              style: TextStyle(
                fontFamily: 'schibstedGrotesk',
                fontSize: 12,
                color: mutedColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: average / 100,
            minHeight: 6,
            backgroundColor: AppColors.greenprimary.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppColors.greenprimary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _buildMetric('Completed', '$completed', textColor, mutedColor),
            _buildMetric('Tracked', '$tracked', textColor, mutedColor),
            _buildMetric('Missed', '$missed', textColor, mutedColor),
          ],
        ),
      ],
    );
  }

  Widget _buildMetric(
    String label,
    String value,
    Color textColor,
    Color mutedColor,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 11,
              color: mutedColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHabitCard(
    HabitAnalytics habit,
    Color textColor,
    Color mutedColor,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                habit.habitName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.greenprimary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${habit.consistencyScore}%',
                style: const TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.greenprimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${habit.completedDays} of ${habit.trackedDays} tracked days completed',
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 12,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Scheduled: ${habit.scheduleLabel}',
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 11,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: habit.completionRate,
            minHeight: 6,
            backgroundColor: AppColors.greenprimary.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppColors.greenprimary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _buildMetric(
              'Current streak',
              '${habit.currentStreak}',
              textColor,
              mutedColor,
            ),
            _buildMetric(
              'Best in range',
              '${habit.bestStreak}',
              textColor,
              mutedColor,
            ),
            _buildMetric(
              'Last 7 days',
              habit.scheduledLast7 == 0
                  ? '—'
                  : '${habit.completedLast7}/${habit.scheduledLast7}',
              textColor,
              mutedColor,
            ),
            _buildMetric(
              'Missed',
              '${habit.missedDays}',
              textColor,
              mutedColor,
            ),
          ],
        ),
        const SizedBox(height: 18),
        _buildSectionLabel('Last 7 days', textColor),
        const SizedBox(height: 8),
        _buildLast7Strip(habit, textColor, mutedColor),
        const SizedBox(height: 18),
        _buildSectionLabel('By weekday', textColor),
        const SizedBox(height: 8),
        _buildWeekdayBars(habit, mutedColor),
        const SizedBox(height: 18),
        _buildSectionLabel('Monthly progress', textColor),
        const SizedBox(height: 8),
        _buildMonthlyRows(habit, textColor, mutedColor),
        if (habit.insights.isNotEmpty) ...[
          const SizedBox(height: 18),
          _buildInsights(habit, textColor, mutedColor, isDark),
        ],
      ],
    );
  }

  Widget _buildSectionLabel(String label, Color textColor) {
    return Text(
      label,
      style: TextStyle(
        fontFamily: 'schibstedGrotesk',
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
    );
  }

  Widget _buildLast7Strip(
    HabitAnalytics habit,
    Color textColor,
    Color mutedColor,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < habit.last7Days.length; i++)
          Column(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: habit.last7Days[i] == null
                      ? Colors.transparent
                      : habit.last7Days[i]!
                      ? AppColors.greenprimary
                      : mutedColor.withValues(alpha: 0.15),
                  border: habit.last7Days[i] == null
                      ? Border.all(color: mutedColor.withValues(alpha: 0.3))
                      : null,
                ),
                child: habit.last7Days[i] == true
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: AppColors.white,
                      )
                    : null,
              ),
              const SizedBox(height: 4),
              Text(
                weekdayNames[habit.last7Dates[i].weekday - 1].substring(0, 1),
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 10,
                  color: mutedColor,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildWeekdayBars(HabitAnalytics habit, Color mutedColor) {
    final stats = habit.weekdays
        .where((stat) => habit.scheduledDays.contains(stat.weekday))
        .toList();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final stat in stats)
          Column(
            children: [
              SizedBox(
                height: 40,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 16,
                    height: 4 + stat.rate * 36,
                    decoration: BoxDecoration(
                      color: stat.rate > 0
                          ? AppColors.greenprimary
                          : mutedColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                weekdayNames[stat.weekday - 1].substring(0, 1),
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 10,
                  color: mutedColor,
                ),
              ),
              Text(
                '${(stat.rate * 100).round()}%',
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 9,
                  color: mutedColor,
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildMonthlyRows(
    HabitAnalytics habit,
    Color textColor,
    Color mutedColor,
  ) {
    final months = habit.months.length > 6
        ? habit.months.sublist(habit.months.length - 6)
        : habit.months;

    return Column(
      children: [
        for (final month in months)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 54,
                  child: Text(
                    '${monthShortNames[month.month.month - 1]} '
                    '${(month.month.year % 100).toString().padLeft(2, '0')}',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 11,
                      color: mutedColor,
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: month.rate,
                      minHeight: 6,
                      backgroundColor: AppColors.greenprimary.withValues(
                        alpha: 0.12,
                      ),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.greenprimary,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(
                    '${month.completed}/${month.tracked}',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 11,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInsights(
    HabitAnalytics habit,
    Color textColor,
    Color mutedColor,
    bool isDark,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.greenprimary.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 16,
                color: AppColors.greenprimary,
              ),
              const SizedBox(width: 6),
              Text(
                'Insights',
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final insight in habit.insights)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: AppColors.greenprimary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      insight,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        height: 1.35,
                        color: mutedColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
