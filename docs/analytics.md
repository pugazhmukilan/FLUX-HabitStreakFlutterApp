# Analytics

The Analytics page (`lib/screens/analytics.dart`) is opened from the insights
icon in the Home AppBar. It reads the `habits` box and the per-habit
`habitLogs` box through `HabitBloc.computeAnalytics` and renders derived
statistics with `buildHabitAnalytics` (`lib/Models/habit_analytics.dart`).
Nothing in analytics is stored; every value is recalculated from local data.
Archived habits are excluded from the habit list and every aggregate on this page.

## Controls

- Range: 30D, 90D, 6M, 1Y, or All. The range sets the start date used for
  every calculation.
- Habit filter: `All habits` or any combination of individual habits. Habit
  chips toggle independently, so long lists do not require scrolling to find
  one habit.
- Info button: opens the in-app explanation of the methodology below.

## Definitions

Let `today` be the current local date (midnight). Logs are keyed by
`habitName|yyyy-MM-dd` with a boolean value. Every habit stores a
`scheduledDays` list of ISO weekdays (Monday = 1 ... Sunday = 7).

- First tracked day: the earliest log date for the habit.
- Range start: the later of the selected range start and the first tracked day.
- Scheduled days: only dates whose weekday is in the habit's `scheduledDays`
  are calculated. All other days are rest days and are ignored entirely.
- Tracked days: number of scheduled days from the range start through today.
  Days before a habit existed are never counted.
- Completed days: tracked scheduled days whose daily log count meets its saved
  target (`count >= target`). Partial recurring days are not completed analytics
  days.
- Missed days: `tracked days - completed days`.
- Completion rate: `completed days / tracked days`.
- Consistency score: the completion rate as a whole percentage.

## Streaks

- Current streak: read from the `Habit` record. It is recalculated from the
  logs over scheduled weekdays only, so a rest day neither breaks nor extends
  the streak. A day contributes only when its count reaches its saved target.
- Best in range: the longest run of consecutive completed scheduled days inside
  the selected range.
- Highest streak: the all-time value stored on the `Habit` record.

## Windows and buckets

- Last 7 days: the seven most recent dates, oldest to newest. A hollow circle
  means the habit did not exist or was not scheduled on that date. The
  `completed/scheduled` metric uses the number of scheduled days in that window.
- Last 30 / previous 30 days: used for the trend insight. Only scheduled days
  that existed are counted.
- Weekday rates: completed days divided by tracked days for each scheduled
  weekday, using only days inside the range. Unscheduled weekday bars are hidden.
- Monthly rates: the same ratio grouped by calendar month, counting only
  scheduled days. The UI shows the six most recent months in the range.

## Insights

Insights are generated from the consistency score, the active streak, the
strongest and weakest weekday (when each has at least two tracked days), the
change between the last 30 and previous 30 days, and the last completion date.
