# Current State - FLUX Habit Tracker

## Implemented

- Onboarding flow: Welcome to FirstHabit to Home.
- Habit add, delete/archive, restore, and toggle. The Habit Detail Delete action
  archives the habit, preserving its history; Settings lists archived habits
  for restore. When adding an archived name, Home asks whether to restore its
  history or start fresh. Start fresh removes the archived record, its logs,
  and its heatmap contributions only after notification cancellation and
  capacity checks succeed. Re-adding an active name keeps the existing habit
  and applies a newly chosen reminder when provided. The archived-name dialog
  uses the theme-aware green/black header, places Cancel and outlined Restore
  side by side, and has a full-width dark-green Start fresh button below.
- Per-habit weekday schedule: when creating a habit (onboarding or Home bottom
  sheet) the user picks M T W T F S S. The Habit Detail AppBar menu opens an
  editor for the name, schedule, and reminders. Selecting no days is prevented;
  the default is every day.
- Non-scheduled days are treated as rest days: the mark-complete action is
  disabled on Home and Habit Detail, and the bloc ignores completion toggles.
- Streak tracking with current and highest streaks. Streaks are recalculated
  from logs over scheduled weekdays only, so rest days neither break nor extend
  a streak.
- Habits with multiple reminders are recurring daily habits: their target is the
  reminder count, and each scheduled day stores one `{date, count, target}` log.
  Home shows progress in both tile modes; taps add one, long press completes the
  target, and only full days count toward streaks. Today's partial progress does
  not break an existing streak, while a past partial scheduled day does.
- Completing a habit from Home or Habit Detail plays the Lottie confetti
  animation from `assets/animation/habit_complete.json`.
- GitHub-style contribution heatmap.
- Home and Habit Detail heatmap date labels select light or dark text per cell
  based on the green cell's luminance, keeping dates legible at every intensity.
- Light and dark theme persistence.
- Local persistence via Hive and SharedPreferences.
- Settings supports encrypted `.fluxbackup` export to a user-selected location
  and authenticated import with a passphrase. Import validates the complete
  payload, clearly confirms full replacement, replaces habits/logs/heatmap/
  settings/theme, then resyncs reminders; failure restores the previous data.
  Export filenames include a local date/time suffix, and import/export dialogs
  use the theme-aware header, keyboard-safe scrolling, and passphrase
  visibility controls. Incorrect passphrases have specific error feedback.
- App notifications use a theme-aware, dismissible floating card for five
  seconds: green for success, red for errors, and a neutral surface otherwise.
- The Home habit row has no actions menu; its three-dot menu is on the Habit
  Detail AppBar. Delete hides the habit from Home and Analytics while retaining
  the record as archived, preserving history, and cancelling notifications.
  Settings lists deleted/archived habits for restore. When no active habits
  remain, Home shows an empty-state prompt instead of a blank list.
- Past-day editing/backfill: tapping an eligible heatmap cell on Habit Detail
  opens a count picker from zero through that date's saved target. Edits update
  the per-habit log, global heatmap count, and current/highest streaks; future
  days, dates older than the one-year heatmap window, rest days, and archived
  habits are read-only.
- Per-habit reminders: users can set multiple times per habit from the Habit
  Detail editor. Every time follows the habit's weekday schedule; individual
  reminders do not have separate weekday settings. Notifications repeat weekly
  through `flutter_local_notifications` plus `timezone`/`flutter_timezone`, and
  continue while the app is closed. Each notification includes a "Mark as done"
  action that increments that date's progress without opening the app. A
  background isolate writes an idempotent pending action to app-private storage;
  the main isolate applies it through the same BLoC count/heatmap/streak path as
  Home, without opening Hive in the background. Actions use a persisted habit ID
  and reminder/date occurrence key, so duplicate deliveries do not increment
  twice and actions tapped after midnight credit the reminder's scheduled day.
  The Habit Detail page shows the scheduled times. Reminder edits replace the
  habit's prior notifications; archiving
  cancels them and restoring reschedules them. iOS's 64-pending-notification
  limit is checked before reminder changes and reported to the user. Renaming
  migrates per-habit log keys without changing global heatmap counts. The
  reminder time picker (`lib/widgets/reminder_picker.dart`) keeps time entry
  legible in both themes.
- Settings page (`lib/screens/settings.dart`, opened from the Home AppBar settings icon) hosts the app's only dark-mode switch and the archived-habits list.
- Habit detail page uses the Home theme: AppBar with back arrow, the habit name
  as title, a three-dot menu for edit/delete (or restore when archived), and a
  small Undo icon shown only when completed today. It shows the one-year
  heatmap, schedule and reminder times, Highest/Current streaks, completion
  action, and Recent Activity. Undo has no elevation or blue overlay in the
  light theme. The editor supports habit renaming, schedule
  changes, and multiple reminder times. Its Save changes button stays pinned
  at the bottom while the editor content scrolls. Archived habits cannot be edited.
- Home habit tiles retain their mark-complete button (ToggleHabit) and open
  Habit Detail when tapped; archive/edit controls are not shown on the tiles.
  The completion control shows an empty circle before completion and a filled
  green circle with a check afterward. The Home header provides a compact-view
  toggle: compact tiles show only the habit name and completion control; full
  view shows schedule/reminder details and streaks. Recurring habits show
  `count/target` in both views; tap increments by one and long press completes
  the target. Heatmap contribution is added on the first completion that day,
  not per repetition.
- Light-mode AppBars use the shared light-green `AppColors.green3` background;
  `green3` matches the heatmap's lightest green (`#E8F5E8`), and dark-mode
  AppBars use the existing black background. Dialogs use theme-aware surfaces
  and text, subtle green accents, and visible primary, cancel, and destructive
  actions in both modes. The Delete confirmation header uses light green in
  light mode and black in dark mode.
- Habit Detail reminder summary shows only a bell and "No reminders set" when
  empty; when configured, it shows the bell, "Reminders", and each reminder time.
- Resilient shared-bloc UI: `HabitLogLoaded` extends `HabitLoaded` and carries the latest habits map and global heatmap entries, so every habit-data state is self-contained. Home and Habit Detail can render the current snapshot even when Flutter coalesces the back-to-back `HabitLoaded`/`HabitLogLoaded` emissions into one rebuild; this keeps the Home heatmap in sync immediately after marking a habit complete. Home still caches the last habit snapshot for non-habit states such as `AnalyticsLoaded`.
- Analytics page (`lib/screens/analytics.dart`) remains in the codebase but is currently not linked from the app UI. It has a range selector (30D/90D/6M/1Y/All), a multi-select habit filter, an AppBar info sheet explaining calculations, an overall-consistency summary, and per-habit metrics/insights. It computes data through `HabitBloc.computeAnalytics` (also exposed as the `GetAnalytics`/`AnalyticsLoaded` event/state), backed by `lib/Models/habit_analytics.dart`. Analytics count only scheduled weekdays as tracked days and exclude archived habits. Methodology is documented in `docs/analytics.md`.
- Detail page dispatches `GetHabit` on init so it renders correctly when the shared bloc state is `AnalyticsLoaded`.
- Reminder scheduling is isolated behind `HabitReminderScheduler`
  (`lib/services/habit_reminder_scheduler.dart`) with a real `NotificationService`
  and a no-op implementation. `HabitBloc` accepts an optional scheduler for tests
  and resyncs reminders on startup. Each reminder has a unique ID base; each
  scheduled weekday uses `notificationIdBase + weekday - 1`. Notifications use
  channel `habit_reminders`, carry the stable habit ID and reminder details in
  their payload, and repeat via `DateTimeComponents.dayOfWeekAndTime`. Each
  reminder has a "Mark as done" notification action. The background callback
  persists an action journal outside Hive; the main isolate drains it through
  `HabitBloc`, with the action occurrence ID stored alongside that day's log for
  crash-safe deduplication. Android prefers exact alarms when permitted and
  falls back to inexact alarms; the manifest declares notification, boot,
  exact-alarm, scheduled-notification, and action receivers. iOS registers the
  matching notification category. Notification body taps open `HabitDetailPage`
  by habit ID through a global navigator key.
- Android home-screen widgets include one resizable Today list provider showing
  all today's scheduled active habits in a scrolling list, with a sample-data
  picker preview. A single BLoC-state listener builds its
  snapshot in Home insertion order, including only today's scheduled active
  habits. Native XML/RemoteViews layouts follow the app's light/dark theme
  (synced via `isDark` in the snapshot), with recurring progress and
  background checkbox actions. Widget
  actions route to the live app isolate when available, otherwise initialize
  the same HabitBloc completion path in the background; per-tap IDs make
  duplicate delivery idempotent. Date/time/timezone/reboot broadcasts and a
  30-minute provider refresh prevent yesterday's snapshot from being presented
  as today's.
  Device setup and battery-saver caveats are documented in
  `docs/home_widgets.md`.
- Tests: `test/habit_recurring_test.dart` verifies recurring counts, streaks,
  target changes, undo, and idempotent legacy-log migration;
  `test/local_backup_service_test.dart` verifies recurring and legacy backup
  compatibility. `test/habit_schedule_analytics_test.dart` verifies schedule-filtered
  analytics; `test/widget_test.dart` covers weekday selection and the reminder
  picker; `test/habit_archive_history_test.dart` verifies archived history;
  `test/home_habit_actions_test.dart` verifies that actions are in Habit Detail,
  not Home tiles; `test/habit_undo_test.dart` covers undo;
  `test/habit_state_flow_test.dart` verifies current snapshots;
  `test/habit_backfill_test.dart` covers past-day edits; and
  `test/habit_reminder_test.dart` covers multi-time reminders, schedule changes,
  capacity rejection, rename/log migration, archive/restore, and scheduler errors.
  `test/habit_notification_action_test.dart` verifies recurring/normal action
  progress, idempotency, archive/missing-habit handling, midnight attribution,
  and durable pending-action storage.

## In Progress / Pending

- Hamburger menu (currently commented out).
- Settings box usage (the `settings` Hive box is still reserved; theme uses SharedPreferences).
- Broader screen-level widget tests.

## Known Issues

- Debug prints in ThemeBloc.
- Default pubspec description.
- Android may defer inexact reminders under battery optimization. iOS allows at
  most 64 pending notifications; changes that would exceed the limit are rejected
  with a user-facing explanation. Weekly reminders are not suppressed when the
  habit was already completed that day. Android can suppress all reminders when
  app notifications are disabled in system settings; adding/editing reminders
  now checks permission, blocks a silent save, and offers a direct settings link.
- `lib/Models/habithive.g.dart` is hand-patched to keep backward-compatible defaults for fields 0-5. Re-running `build_runner` regenerates it without those defaults; restore them afterward or migrate old records.

## Android Build Configuration

- Android Gradle Plugin 8.11.1 is paired with Gradle 8.14 in the wrapper. Gradle 9.6+ is incompatible with this AGP version's internal Gradle API usage.

## How to Update

When features change, update this file so other agents can easily work on the application.
