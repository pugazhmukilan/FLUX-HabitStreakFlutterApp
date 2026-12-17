# AGENTS.md - FLUX Habit Tracker

> This file is the codified memory for AI coding agents working in this repository.

## Project Snapshot

- App name: FLUX - a minimalist habit-tracking application.
- Package name: track (Flutter/Dart).
- Purpose: Help users build and maintain positive habits by tracking daily habit completions,
  visualizing consistency with a GitHub-style contribution heatmap, and monitoring
  current/highest streaks.

## Tech Stack

- Flutter + Dart (Material 3)
- State management: bloc / flutter_bloc
- Local database: hive / hive_flutter
- Key-value preferences: shared_preferences
- Backup export/import: file_picker with passphrase-derived AES-GCM encryption
  and authenticated integrity validation
- Heatmap visualization: contribution_heatmap
- Local notifications: flutter_local_notifications + timezone + flutter_timezone
- Linting: flutter_lints

## Commands

- flutter pub get - install dependencies
- dart run build_runner build --delete-conflicting-outputs - regenerate Hive TypeAdapter
- flutter run - run the app
- flutter analyze - static analysis
- flutter test - run tests

## Architecture Map

- Entry: lib/main.dart
- State: lib/bloc/ (ThemeBloc, HabitBloc)
- Models: lib/Models/ (Habit + generated Hive adapter, habit_analytics analytics models/builders)
- Screens: lib/screens/ (WelcomePage, FirstHabit, Home, HabitDetailPage,
  EditHabitPage, AnalyticsPage, SettingsPage)
- Widgets: lib/widgets/ (NewHabitButton, NextButton, streakWidget,
  weekday_selector, reminder_picker)
- Services: lib/services/ (HabitReminderScheduler interface, NotificationService)
- Storage: lib/local_storage_repository.dart (SharedPreferences) + Hive boxes
- Backups: lib/services/local_backup_service.dart encodes/validates portable
  backup files; HabitBloc coordinates replacement and reminder resync.

## Key Data Facts

- SharedPreferences keys: newuser, isDark.
- FLUX backups use `.fluxbackup` and a user-held passphrase. AES-256-GCM with
  PBKDF2-HMAC-SHA256 authenticates/encrypts habits, logs, heatmap, settings,
  and theme preference. Import validates before replacing local data.
- Hive box habits: key = habit name, value = Habit (typeId 0: isDone, lastUpdated,
  currentStreak, highestStreak, lastStreakUpdate, scheduledDays [ISO weekdays,
  Monday = 1 ... Sunday = 7; missing field defaults to every day], archived
  [default false], archivedAt, reminderMinutes [minutes after midnight],
  reminderIdBase [legacy notification ID base], reminders [list of typeId 1
  HabitReminder records with timeMinutes and notificationIdBase]). Legacy
  reminder fields 8-9 remain readable. Each reminder follows the habit's
  scheduled weekdays and uses its own seven notification ID slots. Habit names,
  schedules, and reminder times are edited from the Habit Detail AppBar menu.
- lib/Models/habithive.g.dart is hand-patched to keep defaults for fields 0-5.
  build_runner regenerates it without those defaults; restore them afterward.
- Hive box heatmap: key = yyyy-MM-dd, value = int (daily completion count).
- Hive box habitLogs: key = habitName|yyyy-MM-dd, value = a map containing
  `date`, `count`, and `target`. Legacy boolean values migrate idempotently to
  count 1/0 with target 1. Multiple reminders make a habit recurring with target
  equal to reminder count; streaks require count >= target, while heatmap
  contribution requires only count >= 1.
- Hive box settings: generic box, currently reserved.

## Habit Detail Page

- Tapping a habit on Home or a reminder notification navigates to HabitDetailPage.
- HabitDetailPage shows per-habit ContributionHeatmap and activity log.
- GetHabitLog event loads per-habit entries from the habitLogs box.
- The page dispatches GetHabit and GetHabitLog on init and caches the last
  habit/log snapshots so shared-bloc state changes do not blank the UI.
- `HabitLogLoaded` extends `HabitLoaded` and includes the latest habits map and
  global heatmap entries, so Home and Habit Detail render fresh data even when
  Flutter coalesces the HabitLoaded/HabitLogLoaded emissions into one rebuild.
- Mark complete dispatches ToggleHabit. Only while the habit is completed today,
  a small AppBar Undo icon (dispatches UnmarkHabit) clears today's log/heatmap
  count and recalculates streaks. Undo is not offered on Home tiles.
- Tapping a heatmap cell opens the day sheet: scheduled, non-future, in-window
  days dispatch SetHabitCompletion to mark complete/missed; rest days, future
  days, out-of-window days, and archived habits are read-only.
- Habit Detail shows all reminder times. Its three-dot AppBar menu opens the
  editor or offers Delete for active habits; archived habits offer restore.

## Archive and Reminders

- Home habit tiles have no actions menu. The Habit Detail AppBar offers Delete;
  confirming hides the habit from Home and Analytics while retaining it and its
  history as an archived habit in Settings, where it can be restored. Adding a
  habit with an archived name asks whether to restore the prior history or start
  fresh; starting fresh explicitly removes the archived habit, its logs, and its
  contribution counts before creating a new record.
- AddHabit never creates a duplicate name. If the matching habit is archived,
  it emits an `ArchivedHabitConflict` so Home can offer Restore or Start fresh.
  Restore keeps history, recalculates streaks, applies the reminder chosen in
  the add sheet, and resyncs notifications. Start fresh deletes that archived
  record and its historical log contributions before adding a new habit. An
  active duplicate keeps the existing habit, applies the new reminder when
  provided, and emits a `HabitNotice`. Home shows notices as bottom SnackBars.
  Reminder scheduler errors are reported in `HabitNotice`; reminder persistence
  remains in place when notification scheduling fails after a valid update.
- Home supports a compact tile view that shows only habit names and completion
  controls; the default view retains schedule, reminder indicator, and streaks.
- Light-mode AppBars use the existing light green (`AppColors.green3`);
  this matches the heatmap's lightest green (`#E8F5E8`). Dark-mode AppBars
  retain their existing theme. Dialog colors and actions must remain legible in
  both themes.
- Reminder scheduling is isolated behind HabitReminderScheduler; HabitBloc accepts
  an optional scheduler (tests use fakes/no-op) and resyncs on startup. Multiple
  reminder times are supported per habit, and each follows the habit's weekday
  schedule. iOS notification capacity is checked before reminder changes.
- Habits have a stable `habitId` (Hive field 11), migrated for old local records
  and included in backups. Notification payloads identify habits by this ID, not
  by name.
- Recurring habits store one daily count/target log, not per-tap events. Home taps
  increment the count and long press fills the target; Undo restores the previous
  count after long press or decrements by one otherwise. Backup import accepts
  legacy boolean logs and exports the new count/target records.
- NotificationService schedules one weekly notification per reminder per
  scheduled weekday with ID notificationIdBase + weekday - 1, a stable-ID
  payload, channel habit_reminders, and
  DateTimeComponents.dayOfWeekAndTime. Android exact alarms fall back to inexact;
  notification body taps open HabitDetailPage via a global navigator key. A
  "Mark as done" action queues an idempotent pending record outside Hive; the
  main isolate applies it through the shared HabitBloc completion path. Never
  open or write Hive from the notification background isolate. Action occurrence
  IDs are persisted with that day's log to prevent duplicate increments.
- Reminders may still fire on a day the habit was already completed (accepted).

## Analytics Page

- Opened from the Home AppBar insights icon (lib/screens/analytics.dart).
- Range selector: 30D / 90D / 6M / 1Y / All; the page recomputes locally via
  HabitBloc.computeAnalytics (no global state mutation required).
- Habit filter chips (All habits or any combination of habits) limit the
  rendered sections.
- The AppBar info button opens a bottom sheet explaining the methodology
  (mirrored in docs/analytics.md).
- The GetAnalytics event is also available and emits AnalyticsLoaded carrying
  List<HabitAnalytics> sorted by consistency score.
- buildHabitAnalytics (lib/Models/habit_analytics.dart) computes streaks,
  completion/consistency rates, last-7-day window, weekday and monthly buckets,
  and generated insight strings from the per-habit habitLogs entries. Only
  scheduled weekdays count as tracked days; rest days are excluded from every
  derived metric. Archived habits are excluded entirely.

## Agent Responsibilities

1. Follow docs/coding_rules.md for all implementation work.
2. Follow docs/instructions.md for architecture, data flow, schema, and task instructions.
3. Treat docs/current_state.md as the source of truth for what is implemented today.
4. After completing a task, update docs/current_state.md and keep this file accurate.

## Known Issues

- Debug prints in ThemeBloc.
- Android battery optimization may defer inexact reminders; iOS has a 64-pending
  notification cap, and changes exceeding it are rejected with a notice.
- Regenerating the Hive adapter drops backward-compatible defaults; patch them back.