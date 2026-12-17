import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:contribution_heatmap/contribution_heatmap.dart';

import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/screens/edit_habit.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/adaptive_contribution_heatmap.dart';
import 'package:track/widgets/habit_celebration.dart';
import 'package:track/widgets/app_notification.dart';
import 'package:track/widgets/reminder_picker.dart';
import 'package:track/widgets/streakWidget.dart';

class HabitDetailPage extends StatefulWidget {
  const HabitDetailPage({super.key, required this.habitName});

  final String habitName;

  @override
  State<HabitDetailPage> createState() => _HabitDetailPageState();
}

class _HabitDetailPageState extends State<HabitDetailPage> {
  late String _habitName;
  Habit? _lastHabit;
  List<ContributionEntry>? _lastEntries;
  List<HabitDayLog>? _lastDayLogs;

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _formatLong(DateTime date) {
    return '${_weekdays[date.weekday - 1]}, ${date.day} '
        '${_months[date.month - 1]} ${date.year}';
  }

  @override
  void initState() {
    super.initState();
    _habitName = widget.habitName;
    context.read<HabitBloc>().add(GetHabit());
    context.read<HabitBloc>().add(GetHabitLog(_habitName));
  }

  Future<void> _openEditor(Habit habit) async {
    final name = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => EditHabitPage(habitName: _habitName, habit: habit),
      ),
    );
    if (!mounted || name == null) {
      return;
    }
    setState(() {
      _habitName = name;
      _lastEntries = null;
      _lastDayLogs = null;
    });
    context.read<HabitBloc>()
      ..add(GetHabit())
      ..add(GetHabitLog(name));
  }

  Future<void> _openDayLogEditor(
    DateTime date,
    Habit? habit,
    List<HabitDayLog> dayLogs,
  ) async {
    if (habit == null) {
      return;
    }
    final day = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    HabitDayLog? existing;
    for (final log in dayLogs) {
      if (log.date == day) {
        existing = log;
        break;
      }
    }
    final target = existing?.target ?? habit.completionTarget;
    final currentCount = existing?.count ?? 0;
    final editable =
        !habit.archived &&
        !day.isAfter(today) &&
        !day.isBefore(today.subtract(const Duration(days: 365))) &&
        habit.isScheduledOn(day);

    final selectedCount = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Text(
                  _formatDate(day),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              if (!editable)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Text('This day is read-only.'),
                )
              else
                for (var count = 0; count <= target; count++)
                  ListTile(
                    leading: Icon(
                      count == currentCount
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: count == currentCount
                          ? AppColors.greenprimary
                          : null,
                    ),
                    title: Text(
                      target > 1
                          ? '$count/$target'
                          : count == 0
                          ? 'Missed'
                          : 'Completed',
                    ),
                    onTap: () => Navigator.pop(sheetContext, count),
                  ),
            ],
          ),
        ),
      ),
    );
    if (selectedCount == null || !mounted) {
      return;
    }
    context.read<HabitBloc>().add(
      SetHabitCompletion(
        _habitName,
        date: day,
        completed: selectedCount > 0,
        count: selectedCount,
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final habitName = _habitName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        final headerColor = isDark ? AppColors.blackdark : AppColors.green3;
        final headerTextColor = isDark
            ? AppColors.greylight
            : AppColors.greydark;
        return AlertDialog(
          titlePadding: EdgeInsets.zero,
          title: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            decoration: BoxDecoration(
              color: headerColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.delete_outline_rounded, color: headerTextColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Delete habit?',
                    style: TextStyle(
                      color: headerTextColor,
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          content: Text(
            '"$habitName" will be deleted from your active habits and moved to '
            'Archived in Settings. Its tracking history will be kept, and you '
            'can restore it later.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.primary,
                foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      context.read<HabitBloc>().add(ArchiveHabit(habitName));
    }
  }

  Future<void> _confirmRestore() async {
    final habitName = _habitName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore habit?'),
        content: Text(
          '"$habitName" and its saved tracking history will be restored to '
          'your active habits.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      context.read<HabitBloc>().add(UnarchiveHabit(habitName));
    }
  }

  Widget _emptyState(Color textColor, Color mutedColor) {
    return Center(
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
            child: Icon(Icons.history_rounded, color: mutedColor, size: 30),
          ),
          const SizedBox(height: 16),
          Text(
            'No activity yet',
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Complete this habit to start your log.',
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 13,
              color: mutedColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.greylight : AppColors.greydark;
    final mutedColor = isDark
        ? AppColors.greylight.withValues(alpha: 0.6)
        : AppColors.greydark.withValues(alpha: 0.55);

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
          _habitName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: "schibstedGrotesk",
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Habit options',
            onSelected: (action) {
              final habit = _lastHabit;
              if (habit == null) {
                return;
              }
              switch (action) {
                case 'edit':
                  _openEditor(habit);
                case 'archive':
                  _confirmDelete();
                case 'restore':
                  _confirmRestore();
              }
            },
            itemBuilder: (context) => _lastHabit?.archived == true
                ? const [
                    PopupMenuItem(
                      value: 'restore',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.unarchive_outlined),
                        title: Text('Restore'),
                      ),
                    ),
                  ]
                : const [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.archive_outlined),
                        title: Text('Delete'),
                      ),
                    ),
                  ],
          ),
        ],
      ),
      body: BlocConsumer<HabitBloc, HabitState>(
        listener: (context, state) {
          if (state is HabitNotice) {
            if (state.message.startsWith('"$_habitName" was deleted')) {
              Navigator.pop(context);
              return;
            }
            AppNotification.show(
              context,
              state.message,
              type: AppNotification.typeForMessage(state.message),
            );
          }
        },
        builder: (context, state) {
          if (state is HabitLoaded) {
            _lastHabit = state.habits[_habitName];
          }
          if (state is HabitLogLoaded) {
            _lastEntries = state.entries;
            _lastDayLogs = state.dayLogs;
          }

          final habit = state is HabitLoaded
              ? state.habits[_habitName]
              : _lastHabit;
          final isArchived = habit?.archived ?? false;
          final dayLogs = state is HabitLogLoaded
              ? state.dayLogs
              : _lastDayLogs ?? const <HabitDayLog>[];
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final todayLog = state is HabitLoaded
              ? state.todayLogs[_habitName] ??
                    HabitDayLog(
                      date: today,
                      count: 0,
                      target: habit?.completionTarget ?? 1,
                    )
              : HabitDayLog(
                  date: today,
                  count: 0,
                  target: habit?.completionTarget ?? 1,
                );
          final isDone = todayLog.isComplete;
          final todayCount = todayLog.count;
          final todayTarget = todayLog.target;
          final currentStreak = habit?.currentStreak ?? 0;
          final highestStreak = habit?.highestStreak ?? 0;
          final entries = state is HabitLogLoaded
              ? state.entries
              : _lastEntries ?? const <ContributionEntry>[];

          final isScheduledToday = habit?.isScheduledOn(today) ?? true;
          final scheduleLabel = habit?.scheduleLabel ?? 'Every day';
          final reminders =
              habit?.effectiveReminders ?? const <HabitReminder>[];
          final oneYearAgo = DateTime(now.year - 1, now.month, now.day);
          final logs = List<HabitDayLog>.from(dayLogs)
            ..sort((a, b) => b.date.compareTo(a.date));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isArchived)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Text(
                    'Archived - restore from the menu to resume reminders.',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 12,
                      color: mutedColor,
                    ),
                  ),
                ),
              // --- 1. HEATMAP (same as Home) ---
              SingleChildScrollView(
                reverse: true,
                scrollDirection: Axis.horizontal,
                child: AdaptiveContributionHeatmap(
                  minDate: oneYearAgo,
                  maxDate: today,
                  entries: entries,
                  monthTextStyle: TextStyle(
                    fontFamily: "schibstedGrotesk",
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                  onCellTap: (date, value) {
                    _openDayLogEditor(date, habit, dayLogs);
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Text(
                  'Scheduled: $scheduleLabel',
                  style: TextStyle(
                    fontFamily: "schibstedGrotesk",
                    fontSize: 12,
                    color: mutedColor,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 16,
                      color: mutedColor,
                    ),
                    const SizedBox(width: 8),
                    if (reminders.isEmpty)
                      Text(
                        'No reminders set',
                        style: TextStyle(
                          fontFamily: 'schibstedGrotesk',
                          fontSize: 12,
                          color: mutedColor,
                        ),
                      )
                    else ...[
                      Text(
                        'Reminders',
                        style: TextStyle(
                          fontFamily: 'schibstedGrotesk',
                          fontSize: 12,
                          color: mutedColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: reminders
                              .map(
                                (reminder) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.greenprimary.withValues(
                                      alpha: isDark ? 0.18 : 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    formatReminderTime(
                                      context,
                                      reminder.timeMinutes,
                                    ),
                                    style: TextStyle(
                                      fontFamily: 'schibstedGrotesk',
                                      fontSize: 12,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // --- 2. STREAKS (left) + MARK COMPLETE (right) ---
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            streakwidget(
                              text: "Highest",
                              isDone: isDone,
                              streakcount: highestStreak,
                              emogipath: "assets/fireorange.png",
                            ),
                            const SizedBox(width: 16),
                            streakwidget(
                              text: "Current",
                              isDone: isDone,
                              streakcount: currentStreak,
                              emogipath: isDone
                                  ? "assets/firegreen.png"
                                  : "assets/firegrey.png",
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (todayTarget > 1)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          '$todayCount/$todayTarget',
                          style: TextStyle(
                            fontFamily: 'schibstedGrotesk',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    if (todayCount > 0 && !isDone && todayTarget > 1)
                      IconButton(
                        tooltip: 'Undo one completion',
                        onPressed: isArchived
                            ? null
                            : () => context.read<HabitBloc>().add(
                                UnmarkHabit(_habitName),
                              ),
                        icon: const Icon(Icons.undo_rounded),
                        color: mutedColor,
                      ),
                    ElevatedButton(
                      onPressed: isArchived
                          ? null
                          : isDone
                          ? () {
                              context.read<HabitBloc>().add(
                                UnmarkHabit(_habitName),
                              );
                            }
                          : isScheduledToday
                          ? () {
                              HabitCelebration.show(context);
                              context.read<HabitBloc>().add(
                                ToggleHabit(_habitName),
                              );
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDone
                            ? mutedColor.withValues(alpha: 0.15)
                            : AppColors.greenprimary,
                        foregroundColor: isDone ? textColor : AppColors.white,
                        disabledBackgroundColor: mutedColor.withValues(
                          alpha: 0.15,
                        ),
                        disabledForegroundColor: mutedColor,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: isDone && !isDark ? 0 : null,
                        shadowColor: isDone && !isDark
                            ? Colors.transparent
                            : null,
                        surfaceTintColor: Colors.transparent,
                        overlayColor: isDone && !isDark
                            ? Colors.transparent
                            : null,
                      ),
                      child: Text(
                        isArchived
                            ? 'Archived'
                            : isDone
                            ? 'Undo'
                            : isScheduledToday
                            ? 'Mark complete'
                            : 'Rest day',
                        style: const TextStyle(
                          fontFamily: "schibstedGrotesk",
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // --- 3. ACTIVITY LOG ---
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Row(
                  children: [
                    Text(
                      "Recent activity",
                      style: TextStyle(
                        fontFamily: "schibstedGrotesk",
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    const Spacer(),
                    if (logs.isNotEmpty)
                      Text(
                        '${logs.length} ${logs.length == 1 ? 'entry' : 'entries'}',
                        style: TextStyle(
                          fontFamily: "schibstedGrotesk",
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: mutedColor,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: logs.isEmpty
                    ? _emptyState(textColor, mutedColor)
                    : ListView.separated(
                        itemCount: logs.length,
                        separatorBuilder: (context, index) => Divider(
                          height: 1,
                          thickness: 1,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.06),
                        ),
                        itemBuilder: (context, index) {
                          final entry = logs[index];
                          final completed = entry.count > 0;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                            ),
                            title: Text(
                              _formatLong(entry.date),
                              style: TextStyle(
                                fontFamily: "schibstedGrotesk",
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: textColor,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  completed
                                      ? Icons.check_circle
                                      : Icons.check_box_outline_blank,
                                  size: 20,
                                  color: completed
                                      ? AppColors.greenprimary
                                      : mutedColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  completed ? 'Completed' : 'Missed',
                                  style: TextStyle(
                                    fontFamily: "schibstedGrotesk",
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                    color: completed
                                        ? AppColors.greenprimary
                                        : mutedColor,
                                  ),
                                ),
                                if (entry.target > 1) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '${entry.count}/${entry.target}',
                                    style: TextStyle(
                                      fontFamily: 'schibstedGrotesk',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: completed
                                          ? AppColors.greenprimary
                                          : mutedColor,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
