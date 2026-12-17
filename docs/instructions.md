# FLUX - Developer and Agent Instructions

## 1. What the App Is / Purpose

FLUX is a minimalist habit-tracking application built with Flutter. Its purpose is to help
users build and maintain positive habits by letting them add, complete, and archive habits,
tracking current and highest streaks, visualizing consistency with a GitHub-style
contribution heatmap, and persisting data locally with light and dark theme support.

## 2. User Workflow / Pages

### WelcomePage (lib/screens/welcome.dart)
- Shown when the newuser preference is unset or false.
- Shows themed welcome artwork and a Next button.
- Next sets newuser to false in SharedPreferences and navigates to FirstHabit.

### FirstHabit (lib/screens/firsthabit.dart)
- Prompt: What is the first habit you want to track?
- Shows a weekday selector (M T W T F S S) for the habit schedule.
- Validates that the trimmed input is not empty.
- Offers an optional reminder time. If set, notification permission is requested
  before dispatching AddHabit with the selected weekdays and reminder.
- Navigates to Home after adding.

### Home (lib/screens/home.dart)
- Shows the ContributionHeatmap and the non-archived habits list.
- Tapping a habit navigates to HabitDetailPage.
- The New habit button opens a bottom-sheet textbox, weekday selector, and
  optional reminder row, then dispatches AddHabit.
- Each habit tile shows its schedule and a bell when a reminder exists. The
  mark-complete button is disabled on days the habit is not scheduled for.
  Habits with multiple reminders show their daily `count/target` in both
  compact and expanded views; tapping adds one and long pressing fills the
  target. The completion check and name strike-through appear only at target.
- A compact-view toggle hides schedule, reminder, and streak details, leaving
  only each habit name and its completion control.
- Habit tiles do not have a three-dot menu. The Habit Detail AppBar menu provides
  edit and Delete actions. Delete archives the habit and keeps its history.
- The settings icon opens SettingsPage. AnalyticsPage remains in the codebase but
  is currently not linked from the app UI.

### SettingsPage (lib/screens/settings.dart)
- Opened from the Home AppBar.
- Hosts the dark-mode switch (dispatches ToggleTheme).
- Export backup creates an encrypted `.fluxbackup` file in a user-selected
  save location with a date/time filename. The user must confirm a passphrase
  and keep it for import; the passphrase dialogs explain its purpose briefly
  and let users reveal or hide their entry.
- Import accepts only `.fluxbackup` files, validates the authenticated payload
  before asking confirmation, then replaces all local habits, logs, heatmap,
  archived state, settings, and theme. The confirmation warns that replacement
  is complete and cannot be undone. Failed validation or storage/scheduler
  failures must preserve the previous local data.
- Passphrase dialogs scroll safely when the keyboard is open, explain the
  passphrase briefly, and allow it to be shown or hidden. Notifications use
  dismissible, theme-aware floating cards with success/error/neutral colors.
- Lists deleted/archived habits with Restore (UnarchiveHabit).
- Restore actions ask for confirmation before reactivating the habit.

### HabitDetailPage (lib/screens/habit_detail.dart)
- Opened when a habit on Home is tapped, or from a reminder notification.
- Shows the per-habit ContributionHeatmap and the activity log below it.
- Provides a Mark Complete action that dispatches ToggleHabit. Recurring habits
  can be incremented repeatedly; an Undo action decrements today's count, and
  after a Home long press it restores the count from before that long press.
- Shows the habit schedule and all configured reminder times.
- The AppBar three-dot menu opens the editor (name, schedule, and multiple
  reminder times) or offers Delete for the active habit. Delete archives it;
  history remains available to restore from Settings. Every reminder follows the
  habit's selected weekdays.
- Delete and restore confirmations use theme-aware dialog colors and clearly
  differentiated actions in light and dark modes.
- Tapping a heatmap cell opens a day sheet. Active, scheduled, non-future dates
  can dispatch SetHabitCompletion to mark the day complete or missed. Rest days,
  future dates, out-of-window dates, and archived habits are read-only.
- Archived habits show a read-only banner and an AppBar restore action.

## 3. How the App Works

- ThemeBloc handles light and dark state and persists it.
- HabitBloc handles events GetHabit, AddHabit, ToggleHabit, UnmarkHabit,
  SetHabitCompletion, ArchiveHabit, UnarchiveHabit, SetHabitReminder,
  GetHabitLog, and GetAnalytics. It emits states such as HabitLoaded,
  HabitLogLoaded, and AnalyticsLoaded.
  `HabitLogLoaded` extends `HabitLoaded`, so it also carries the latest habits map
  and global heatmap entries; consumers can render a complete snapshot from any
  habit-data state without relying on having seen the preceding `HabitLoaded`.
- HabitBloc runs a daily refresh routine that resets done flags and recalculates
  schedule-aware streaks when the day changes (archived habits are skipped).
- A habit with more than one reminder has a target equal to the reminder count;
  all other habits have target one. Each habit/date has one log record containing
  its date, count, and target. New scheduled days start at zero; a reminder
  change updates today's target and clamps today's count without changing past
  targets.
- Toggle logic only accepts completions on scheduled weekdays and increments
  today's count up to its target. The heatmap count changes only when that
  habit's daily count crosses between zero and nonzero. A day counts toward a
  streak only when count reaches target; today's partial count does not break
  an existing streak, but a past partial scheduled day does.
- Unmark decrements today's count (or restores the pre-long-press count), updates
  today's completion state and heatmap contribution, recalculates streaks, and
  reloads habit and log state.
- `SetHabitCompletion` is the shared backfill path. It normalizes the date, rejects
  future dates, dates older than one year, rest days, and archived habits, then saves
  a count from zero to that date's target, adjusts the global heatmap count,
  recalculates current/highest streaks, and updates `isDone` only for today.
- Delete sets `archived`/`archivedAt`, leaves history untouched, and cancels
  reminders. Unarchive clears the archive flags, resets a stale `isDone`,
  recalculates the streak, and reschedules reminders. `computeAnalytics` skips
  archived habits.
- Adding a name that already exists in the archive prompts the user to restore
  that habit and history or start fresh. Start fresh removes the archived habit,
  its per-habit logs, and its contribution counts before creating a new record;
  failures to cancel notifications or validate capacity leave archived history
  intact.
- Reminder scheduling lives behind `HabitReminderScheduler`; `NotificationService`
  implements it with `flutter_local_notifications`, `timezone`, and `flutter_timezone`.
  HabitBloc accepts an optional scheduler for tests (defaults to the singleton) and
  resyncs reminders on startup. One weekly notification is scheduled per reminder
  and scheduled weekday with ID `notificationIdBase + weekday - 1`, payload = habit
  name, and `DateTimeComponents.dayOfWeekAndTime`. iOS reminder changes are checked
  against the 64-notification limit. Android uses exact alarms when allowed and
  falls back to inexact; notification taps open HabitDetailPage via a global navigator key.
- The habit log is read from the habitLogs box using the habitName|yyyy-MM-dd key
  format. New values are `{date, count, target}` maps; legacy booleans migrate
  idempotently to count 1 or 0 with target 1.
- Analytics (`HabitBloc.computeAnalytics`) counts only scheduled weekdays as tracked
  days; unscheduled days are excluded from every derived metric.

## 4. Database and Schema

- Hive boxes: habits, heatmap, habitLogs, settings.
- habits box: key is the habit name, value is the Habit object.
- Habit fields: isDone, lastUpdated, currentStreak, highestStreak, lastStreakUpdate,
  scheduledDays (list of ISO weekdays, Monday = 1 ... Sunday = 7; defaults to all days
  for records created before scheduling existed), archived (bool, default false),
  archivedAt (DateTime?), legacy reminderMinutes/reminderIdBase fields, and
  reminders (a list of timeMinutes/notificationIdBase records). Each reminder uses
  the habit's scheduled weekdays and its own seven notification ID slots.
- heatmap box: key is yyyy-MM-dd, value is the daily completion count.
- habitLogs box: key is habitName|yyyy-MM-dd, value is a `{date, count, target}`
  record. Old boolean values migrate to count 1 or 0 with target 1.
- settings box: generic box, currently reserved.
- SharedPreferences keys: newuser, isDark.
- `lib/Models/habithive.g.dart` is hand-maintained for backward-compatible defaults on
  fields 0-5. `build_runner` now parses the codebase, but regenerating the adapter drops
  those defaults; restore them after regeneration.

## 5. Getting Started

- flutter pub get
- dart run build_runner build --delete-conflicting-outputs
- flutter run

## 6. Task Instructions

- Keep business logic inside BLoCs; widgets dispatch events only. Notification
  permission prompts and time pickers are UI concerns; scheduling belongs behind
  `HabitReminderScheduler`.
- Follow docs/coding_rules.md.
- Update docs/current_state.md after implementation changes.
- Notification platform setup: Android manifest declares POST_NOTIFICATIONS,
  RECEIVE_BOOT_COMPLETED, SCHEDULE_EXACT_ALARM, and VIBRATE, plus the plugin
  scheduled/boot receivers; app Gradle enables core-library desugaring. iOS AppDelegate
  sets the notification-center delegate and plugin registrant callback. The Android
  notification icon is `android/app/src/main/res/drawable/ic_stat_flux.xml`.