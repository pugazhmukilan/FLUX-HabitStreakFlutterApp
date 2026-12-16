# Copilot Instructions - FLUX Habit Tracker

## Project Overview

FLUX is a minimalist habit-tracking Flutter app (package name: track). It helps users build
and maintain positive habits using daily habit tracking, streaks, and a GitHub-style
contribution heatmap.

## Tech Stack

- Flutter + Dart, bloc / flutter_bloc, hive / hive_flutter, shared_preferences,
  contribution_heatmap, flutter_lints.

## Commands

- flutter pub get
- dart run build_runner build --delete-conflicting-outputs
- flutter run
- flutter analyze
- flutter test

## Architecture

- lib/main.dart bootstraps Hive and providers.
- lib/bloc contains ThemeBloc and HabitBloc.
- lib/screens contains WelcomePage, FirstHabit, Home.
- lib/widgets contains NewHabitButton, NextButton, streakWidget.
- lib/Models contains Habit and generated adapter.
- lib/local_storage_repository.dart wraps SharedPreferences.

## Data

- SharedPreferences keys: newuser, isDark.
- Hive boxes: habits, heatmap, settings.
- Habit fields: isDone, lastUpdated, currentStreak, highestStreak, lastStreakUpdate.
- Heatmap key: yyyy-MM-dd, value: int.

## References

- AGENTS.md
- docs/instructions.md
- docs/coding_rules.md
- docs/current_state.md
- docs/how_to_use_agent_docs.md