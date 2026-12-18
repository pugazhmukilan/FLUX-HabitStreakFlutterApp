import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/newhabitbutton.dart';
import 'package:track/widgets/habit_celebration.dart';
import 'package:track/widgets/habit_completion_button.dart';
import 'package:track/widgets/reminder_picker.dart';
import 'package:track/widgets/streakWidget.dart';
import 'package:track/widgets/weekday_selector.dart';
import 'package:track/screens/habit_detail.dart';
import 'package:track/screens/settings.dart';
import 'package:track/widgets/adaptive_contribution_heatmap.dart';
import 'package:track/widgets/app_notification.dart';
import 'package:track/widgets/notification_permission_dialog.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  HabitLoaded? _lastLoaded;
  bool _compactView = false;

  @override
  void initState() {
    super.initState();
    // Fetch the initial data when the widget is first created
    context.read<HabitBloc>().add(GetHabit());
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<HabitBloc, HabitState>(
      listener: (context, state) {
        if (state is ArchivedHabitConflict) {
          _resolveArchivedHabitConflict(context, state);
          return;
        }
        if (state is HabitNotice) {
          AppNotification.show(
            context,
            state.message,
            type: AppNotification.typeForMessage(state.message),
          );
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: 40,
          leading: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Image.asset("assets/fluxlogo.png", height: 28),
          ),
          title: Text(
            "FLUX",
            style: TextStyle(
              fontFamily: "schibstedGrotesk",
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).brightness == Brightness.light
                  ? AppColors.greydark
                  : AppColors.greylight,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              color: Theme.of(context).brightness == Brightness.light
                  ? AppColors.greydark
                  : AppColors.greylight,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsPage()),
                );
              },
            ),
          ],
        ),
        // Use one BlocBuilder to control the entire body
        body: BlocBuilder<HabitBloc, HabitState>(
          builder: (context, state) {
            if (state is HabitLoaded) {
              _lastLoaded = state;
            }
            final data = state is HabitLoaded ? state : _lastLoaded;
            if (data == null) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.greenprimary),
              );
            }
            final habits = data.habits;
            final heatmapEntries = data.heatmapEntries;
            final habitEntries = habits.entries
                .where((entry) => entry.value.isActive)
                .toList();
            return Column(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // --- 1. HEATMAP ---
                SingleChildScrollView(
                  reverse: true,
                  scrollDirection: Axis.horizontal,
                  child: AdaptiveContributionHeatmap(
                    minDate: DateTime(
                      DateTime.now().year - 1,
                      DateTime.now().month,
                      DateTime.now().day,
                    ),
                    maxDate: DateTime.now(),
                    entries: heatmapEntries,
                    monthTextStyle: TextStyle(
                      fontFamily: "schibstedGrotesk",
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.greylight
                          : AppColors.greydark,
                    ),
                    onCellTap: (date, value) {},
                  ),
                ),
                SizedBox(height: 16),

                // --- 2. HABITS HEADER ---
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Your Habits 🔥",
                        style: TextStyle(
                          fontFamily: "schibstedGrotesk",
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _compactView
                                ? 'Show full habit details'
                                : 'Compact view',
                            icon: Icon(
                              _compactView
                                  ? Icons.expand_rounded
                                  : Icons.compress_rounded,
                              size: 18,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).brightness ==
                                      Brightness.light
                                  ? AppColors.green3
                                  : AppColors.greydark,
                              foregroundColor:
                                  Theme.of(context).brightness ==
                                      Brightness.light
                                  ? AppColors.greydark
                                  : AppColors.greylight,
                              minimumSize: const Size(40, 40),
                              maximumSize: const Size(40, 40),
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              setState(() => _compactView = !_compactView);
                            },
                          ),
                          const SizedBox(width: 8),
                          NewHabitButton(
                            context: context,
                            onTap: () {
                              showtextbox(
                                context: context,
                                onAdd:
                                    (
                                      newHabit,
                                      scheduledDays,
                                      reminderMinutes,
                                    ) async {
                                      if (reminderMinutes != null) {
                                        if (!await requestReminderNotificationPermission(
                                          context,
                                        )) {
                                          return;
                                        }
                                      }
                                      if (!context.mounted) return;
                                      context.read<HabitBloc>().add(
                                        AddHabit(
                                          newHabit,
                                          scheduledDays: scheduledDays,
                                          reminderMinutes: reminderMinutes,
                                        ),
                                      );
                                    },
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 8),

                // --- 3. HABITS LIST ---
                Expanded(
                  child: habitEntries.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.checklist_rounded,
                                  size: 40,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No habits added yet',
                                  style: TextStyle(
                                    fontFamily: 'schibstedGrotesk',
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Add a habit to start tracking your progress.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'schibstedGrotesk',
                                    fontSize: 13,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: habitEntries.length,
                          separatorBuilder: (context, index) {
                            final theme = Theme.of(context);
                            final isDark = theme.brightness == Brightness.dark;
                            return Divider(
                              height: _compactView ? 4 : 12,
                              thickness: 0.7,
                              indent: 16,
                              endIndent: 16,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: isDark ? 0.2 : 0.12,
                              ),
                            );
                          },
                          itemBuilder: (context, index) {
                            final habitEntry = habitEntries[index];
                            final habitName = habitEntry.key;
                            final habitData = habitEntry.value;
                            final todayLog =
                                data.todayLogs[habitName] ??
                                HabitDayLog(
                                  date: DateTime.now(),
                                  count: 0,
                                  target: habitData.completionTarget,
                                );
                            final isDone = todayLog.isComplete;
                            final currentStreak = habitData.currentStreak;
                            final highestStreak = habitData.highestStreak;
                            final isScheduledToday = habitData.isScheduledOn(
                              DateTime.now(),
                            );

                            return ListTile(
                              isThreeLine: !_compactView,
                              visualDensity: _compactView
                                  ? const VisualDensity(vertical: -2)
                                  : VisualDensity.standard,
                              minVerticalPadding: _compactView ? 0 : 4,
                              title: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    habitName,
                                    style: TextStyle(
                                      fontFamily: "schibstedGrotesk",
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      decoration: isDone
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                      color: isDone ? Colors.grey : null,
                                    ),
                                  ),
                                  if (!_compactView)
                                    Row(
                                      children: [
                                        Text(
                                          habitData.scheduleLabel,
                                          style: TextStyle(
                                            fontFamily: "schibstedGrotesk",
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        if (habitData.hasReminder) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.notifications_active_outlined,
                                            size: 12,
                                            color: Colors.grey,
                                          ),
                                        ],
                                      ],
                                    ),
                                ],
                              ),
                              subtitle: _compactView
                                  ? null
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.start,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        streakwidget(
                                          text: "Highest",
                                          isDone: isDone,
                                          streakcount: highestStreak,
                                          emogipath: "assets/fireorange.png",
                                        ),
                                        SizedBox(width: 16),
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
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (todayLog.target > 1)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Text(
                                        '${todayLog.count}/${todayLog.target}',
                                        style: const TextStyle(
                                          fontFamily: 'schibstedGrotesk',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  HabitCompletionButton(
                                    key: ValueKey(habitName),
                                    isDone: isDone,
                                    isScheduledToday: isScheduledToday,
                                    onPressed:
                                        isScheduledToday &&
                                            todayLog.count < todayLog.target
                                        ? () {
                                            if (todayLog.count + 1 ==
                                                todayLog.target) {
                                              HabitCelebration.show(context);
                                            }
                                            context.read<HabitBloc>().add(
                                              ToggleHabit(habitName),
                                            );
                                          }
                                        : null,
                                    onLongPress:
                                        isScheduledToday &&
                                            todayLog.target > 1 &&
                                            todayLog.count < todayLog.target
                                        ? () {
                                            HabitCelebration.show(context);
                                            context.read<HabitBloc>().add(
                                              CompleteHabitToTarget(habitName),
                                            );
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                              onTap: () async {
                                final habitBloc = context.read<HabitBloc>();
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        HabitDetailPage(habitName: habitName),
                                  ),
                                );
                                habitBloc.add(GetHabit());
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<void> _resolveArchivedHabitConflict(
  BuildContext context,
  ArchivedHabitConflict conflict,
) async {
  final resolution = await showDialog<ArchivedHabitResolution>(
    context: context,
    builder: (dialogContext) {
      final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
      final headerColor = isDark ? AppColors.blackdark : AppColors.green3;
      final headerTextColor = isDark ? AppColors.greylight : AppColors.greydark;
      final restoreColor = Theme.of(dialogContext).colorScheme.primary;
      return AlertDialog(
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          decoration: BoxDecoration(
            color: headerColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: Row(
            children: [
              Icon(Icons.archive_outlined, color: headerTextColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Habit already archived',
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
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '"${conflict.habitName}" is in your archive. Restore it to keep '
              'its tracking history, or start fresh to permanently remove the '
              'old habit and its history.',
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(
                      dialogContext,
                      ArchivedHabitResolution.restore,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: restoreColor,
                      side: BorderSide(color: restoreColor),
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Restore', maxLines: 1, softWrap: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => Navigator.pop(
                dialogContext,
                ArchivedHabitResolution.startFresh,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D4F14),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Start fresh'),
            ),
          ],
        ),
      );
    },
  );
  if (!context.mounted || resolution == null) {
    return;
  }
  context.read<HabitBloc>().add(
    AddHabit(
      conflict.habitName,
      scheduledDays: conflict.scheduledDays,
      reminderMinutes: conflict.reminderMinutes,
      archivedHabitResolution: resolution,
    ),
  );
}

void showtextbox({
  required BuildContext context,
  required Future<void> Function(String, List<int>, int?) onAdd,
}) {
  final TextEditingController controller = TextEditingController();
  Set<int> selectedDays = Habit.everyDay.toSet();
  int? reminderMinutes;

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (BuildContext context) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 16,
              right: 16,
              top: 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add New Habit',
                  style: TextStyle(
                    fontFamily: "schibstedGrotesk",
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  cursorColor: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.greylight
                      : AppColors.greydark,
                  controller: controller,
                  autofocus: true,
                  decoration: InputDecoration(
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppColors.greenprimary,
                        width: 2.0,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.greylight
                            : AppColors.greydark,
                      ),
                    ),
                    hintStyle: TextStyle(
                      fontFamily: "schibstedGrotesk",
                      fontSize: 14,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.greylight.withValues(alpha: 0.5)
                          : AppColors.greydark.withValues(alpha: 0.5),
                    ),
                    hintText: 'e.g., Read for 15 minutes',
                  ),
                ),
                const SizedBox(height: 20),
                WeekdaySelector(
                  selectedDays: selectedDays,
                  onChanged: (days) {
                    setModalState(() {
                      selectedDays = days;
                    });
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_none_rounded),
                  title: const Text(
                    'Reminder',
                    style: TextStyle(
                      fontFamily: "schibstedGrotesk",
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    reminderMinutes == null
                        ? 'No reminder'
                        : formatReminderTime(context, reminderMinutes),
                    style: const TextStyle(
                      fontFamily: "schibstedGrotesk",
                      fontSize: 12,
                      color: Colors.grey,
                    ),
                  ),
                  trailing: reminderMinutes == null
                      ? null
                      : IconButton(
                          tooltip: 'Clear reminder',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            setModalState(() {
                              reminderMinutes = null;
                            });
                          },
                        ),
                  onTap: () async {
                    final picked = await pickReminderTime(
                      context,
                      initialMinutes: reminderMinutes,
                    );
                    if (picked != null) {
                      setModalState(() {
                        reminderMinutes = picked;
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? AppColors.greylight
                              : AppColors.greydark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        final name = controller.text.trim();
                        final days = selectedDays.toList()..sort();
                        final reminder = reminderMinutes;
                        Navigator.pop(context);
                        if (name.isNotEmpty) {
                          await onAdd(name, days, reminder);
                        }
                      },
                      child: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        },
      );
    },
  );
}
