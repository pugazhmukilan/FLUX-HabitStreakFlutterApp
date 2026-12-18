# Android home-screen widgets

FLUX provides three fixed-size Android widgets:

- **Progress (2×2):** today's completed/total count and the best streak among
  today's scheduled habits.
- **Today (4×2):** up to three habit rows with completion controls.
- **Heatmap (4×4):** the last 13 weeks of contribution colors and up to four
  habit rows.

Add a widget by long-pressing the Android launcher, opening its widget picker,
and choosing FLUX. The list widgets follow Home's habit order, omit archived
habits and rest-day habits, and show recurring progress as `count/target`.
Tapping a checkbox adds one completion; tapping a habit name or the widget
header opens FLUX. Habit creation and editing remain in the app.

The widget snapshot is written from the app's single habit-state listener.
Background checkbox actions use the same serialized BLoC completion path as
Home and notification actions. If the main app isolate is alive, an action is
forwarded to it; otherwise the widget background engine opens the local Hive
boxes and applies the completion itself. Snapshot dates are checked before
display, and date/time/timezone/reboot broadcasts trigger a refresh. The
heatmap uses the Home heatmap intensity scale. A Flutter-rendered image is used
when available; native bitmap rendering is the fallback during background
refreshes, where Flutter widget capture is unavailable.

Widget refreshes are subject to Android launcher and power-management policy.
On some devices, especially with aggressive OEM battery management, enable FLUX
background activity or exempt it from battery optimization if updates or taps
are delayed. The launcher can also defer its periodic refresh while the device
is idle; the OS date/time broadcasts and the next app sync refresh the data.
