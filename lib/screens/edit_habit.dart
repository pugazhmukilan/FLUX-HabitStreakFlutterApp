import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/reminder_picker.dart';
import 'package:track/widgets/weekday_selector.dart';
import 'package:track/widgets/app_notification.dart';
import 'package:track/widgets/notification_permission_dialog.dart';

class EditHabitPage extends StatefulWidget {
  const EditHabitPage({
    super.key,
    required this.habitName,
    required this.habit,
  });

  final String habitName;
  final Habit habit;

  @override
  State<EditHabitPage> createState() => _EditHabitPageState();
}

class _EditHabitPageState extends State<EditHabitPage> {
  late final TextEditingController _nameController;
  late Set<int> _scheduledDays;
  late List<HabitReminder> _reminders;

  String get _scheduleLabel {
    if (_scheduledDays.length == Habit.everyDay.length) {
      return 'Every day';
    }
    return (_scheduledDays.toList()..sort())
        .map((weekday) => Habit.weekdayLabels[weekday - 1])
        .join(', ');
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.habitName);
    _scheduledDays = widget.habit.scheduledDays.toSet();
    _reminders = widget.habit.effectiveReminders
        .map(
          (reminder) => HabitReminder(
            timeMinutes: reminder.timeMinutes,
            notificationIdBase: reminder.notificationIdBase,
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _addReminder() async {
    final minutes = await pickReminderTime(context);
    if (!mounted || minutes == null) {
      return;
    }
    if (_reminders.any((reminder) => reminder.timeMinutes == minutes)) {
      _showDuplicateReminder();
      return;
    }
    setState(() {
      _reminders.add(HabitReminder(timeMinutes: minutes));
      _reminders.sort((a, b) => a.timeMinutes.compareTo(b.timeMinutes));
    });
  }

  Future<void> _editReminder(int index) async {
    final minutes = await pickReminderTime(
      context,
      initialMinutes: _reminders[index].timeMinutes,
    );
    if (!mounted || minutes == null) {
      return;
    }
    if (_reminders.asMap().entries.any(
      (entry) => entry.key != index && entry.value.timeMinutes == minutes,
    )) {
      _showDuplicateReminder();
      return;
    }
    setState(() {
      _reminders[index] = _reminders[index].copyWith(timeMinutes: minutes);
      _reminders.sort((a, b) => a.timeMinutes.compareTo(b.timeMinutes));
    });
  }

  void _showDuplicateReminder() {
    AppNotification.show(context, 'That reminder time is already added.');
  }

  Future<void> _save() async {
    if (_reminders.isNotEmpty &&
        !await requestReminderNotificationPermission(context)) {
      return;
    }
    if (!mounted) {
      return;
    }
    context.read<HabitBloc>().add(
      UpdateHabit(
        currentName: widget.habitName,
        name: _nameController.text,
        scheduledDays: _scheduledDays.toList()..sort(),
        reminders: _reminders,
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

    return BlocListener<HabitBloc, HabitState>(
      listener: (context, state) {
        if (state is! HabitNotice) {
          return;
        }
        if (state.message.startsWith('Habit updated.')) {
          Navigator.pop(context, _nameController.text.trim());
          return;
        }
        AppNotification.show(
          context,
          state.message,
          type: AppNotification.typeForMessage(state.message),
        );
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Edit habit',
            style: TextStyle(
              fontFamily: 'schibstedGrotesk',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Habit name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              WeekdaySelector(
                selectedDays: _scheduledDays,
                onChanged: (days) => setState(() => _scheduledDays = days),
                label: 'Habit days',
              ),
              const SizedBox(height: 8),
              Text(
                'Every reminder below follows these days.',
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 12,
                  color: mutedColor,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Reminders',
                style: TextStyle(
                  fontFamily: 'schibstedGrotesk',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _addReminder,
                  icon: const Icon(Icons.add_alarm_rounded),
                  label: const Text('Add reminder'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.greenprimary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (_reminders.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No reminders set.',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 13,
                      color: mutedColor,
                    ),
                  ),
                )
              else
                ..._reminders.asMap().entries.map((entry) {
                  final reminder = entry.value;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.greenprimary,
                    ),
                    title: Text(
                      formatReminderTime(context, reminder.timeMinutes),
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                    subtitle: Text(
                      _scheduleLabel,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: 'Edit reminder',
                          child: TextButton.icon(
                            onPressed: () => _editReminder(entry.key),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove reminder',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            setState(() => _reminders.removeAt(entry.key));
                          },
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border(
                top: BorderSide(color: mutedColor.withValues(alpha: 0.18)),
              ),
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.greenprimary,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text(
                  'Save changes',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
