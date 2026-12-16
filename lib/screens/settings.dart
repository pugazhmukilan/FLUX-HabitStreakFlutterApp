import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/bloc/theme_bloc.dart';
import 'package:track/theme/colors.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  HabitLoaded? _lastLoaded;

  @override
  void initState() {
    super.initState();
    context.read<HabitBloc>().add(GetHabit());
  }

  Future<void> _confirmRestore(String habitName) async {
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.greylight : AppColors.greydark;
    final mutedColor = isDark
        ? AppColors.greylight.withValues(alpha: 0.6)
        : AppColors.greydark.withValues(alpha: 0.55);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Settings',
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
      body: BlocBuilder<HabitBloc, HabitState>(
        builder: (context, state) {
          if (state is HabitLoaded) {
            _lastLoaded = state;
          }
          final data = state is HabitLoaded ? state : _lastLoaded;
          final List<MapEntry<String, Habit>> archived = data == null
              ? <MapEntry<String, Habit>>[]
              : (data.habits.entries
                    .where((entry) => entry.value.archived)
                    .toList()
                  ..sort((a, b) => a.key.compareTo(b.key)));

          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Appearance',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              BlocBuilder<ThemeBloc, ThemeState>(
                builder: (context, themeState) {
                  return SwitchListTile(
                    title: Text(
                      'Dark mode',
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 16,
                        color: textColor,
                      ),
                    ),
                    subtitle: Text(
                      'Use the dark theme across the app.',
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    value: themeState is ThemeDark,
                    activeThumbColor: AppColors.greenprimary,
                    onChanged: (_) {
                      context.read<ThemeBloc>().add(ToggleTheme());
                    },
                  );
                },
              ),
              const Divider(height: 28),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'Archived habits',
                  style: TextStyle(
                    fontFamily: 'schibstedGrotesk',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              if (archived.isEmpty)
                ListTile(
                  title: Text(
                    'No archived habits',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 15,
                      color: textColor,
                    ),
                  ),
                  subtitle: Text(
                    'Archived habits are hidden from Home and Analytics, '
                    'but their history is kept.',
                    style: TextStyle(
                      fontFamily: 'schibstedGrotesk',
                      fontSize: 12,
                      color: mutedColor,
                    ),
                  ),
                )
              else
                for (final entry in archived)
                  ListTile(
                    title: Text(
                      entry.key,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                    subtitle: Text(
                      entry.value.scheduleLabel,
                      style: TextStyle(
                        fontFamily: 'schibstedGrotesk',
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Restore',
                      icon: Icon(
                        Icons.unarchive_outlined,
                        color: AppColors.greenprimary,
                      ),
                      onPressed: () {
                        _confirmRestore(entry.key);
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
