# Android Notifications Guide for Flutter Apps

A practical reference for implementing reliable local notifications and reminders in Flutter Android apps (usable both as a general checklist for new projects and as a reference for FLUX).

---

## 1. Core Architecture & Setup

### Dependencies
- `flutter_local_notifications` — scheduling, channels, actions, and permission APIs.
- `timezone` + `flutter_timezone` — accurate local timezone resolution for `zonedSchedule` (without this, `tz.local` defaults to UTC).

### Android Manifest (`android/app/src/main/AndroidManifest.xml`)
Declare the required permissions and receivers:

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
<uses-permission android:name="android.permission.VIBRATE"/>
```

Inside `<application>`:
- `ScheduledNotificationReceiver` (`exported="false"`)
- `ActionBroadcastReceiver` (`exported="false"`) — required if using notification action buttons
- `ScheduledNotificationBootReceiver` (`exported="false"`) with `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, and OEM quickboot intent filters

Inside `<queries>` (required on Android 11+ / API 30+ for opening system settings):
```xml
<queries>
    <intent>
        <action android:name="android.settings.APP_NOTIFICATION_SETTINGS"/>
    </intent>
    <intent>
        <action android:name="android.settings.APPLICATION_DETAILS_SETTINGS"/>
        <data android:scheme="package"/>
    </intent>
    <intent>
        <action android:name="android.settings.SETTINGS"/>
    </intent>
</queries>
```

### Notification Icon & Resource Shrinking (`res/raw/keep.xml`)
- Android notification small icons must be **monochrome (white on transparent)** vector or PNG drawables in `android/app/src/main/res/drawable/` (e.g., `ic_stat_flux.xml`).
- **Critical for Release APKs/AABs:** Because `AndroidInitializationSettings('ic_stat_flux')` references the icon by string name in Dart, Android's release resource shrinker (`isShrinkResources`) cannot see the reference in XML/Kotlin and **deletes the icon from the release APK**.
- Always add `android/app/src/main/res/raw/keep.xml`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools"
    tools:keep="@drawable/ic_stat_flux" />
```

---

## 2. Initialization Checklist

1. **Initialize timezones first**: call `tz.initializeTimeZones()` and set `tz.setLocalLocation(...)` using `FlutterTimezone.getLocalTimezone()` (with a safe fallback if the platform call fails).
2. **Create the notification channel** explicitly on Android (`AndroidNotificationChannel` with `Importance.high`) before scheduling.
3. **Never swallow initialization errors silently**:
   - If `initialize()` fails in `main()`, store the error (`_initializationError`) so `ensurePermissions()` or scheduling surfaces a real error to the user instead of pretending permissions were denied.
4. **Background action callbacks**:
   - Any function passed to `onDidReceiveBackgroundNotificationResponse` **must** be top-level or static and annotated with `@pragma('vm:entry-point')` so AOT release builds do not tree-shake it.
   - Never open or write to the main app's local database (e.g. Hive) directly from the background notification isolate if the main isolate may also have it open; instead, queue an idempotent pending action to app-private storage and drain it on the main isolate.

---

## 3. Permissions Across Android Versions

| Android Version | Behavior | What to Do |
| --- | --- | --- |
| **Android 13+ (API 33+)** | Runtime `POST_NOTIFICATIONS` permission required. | Check `areNotificationsEnabled()`; if `false`, call `requestNotificationsPermission()`, then re-check. |
| **Android 8–12 (API 26–32)** | Notifications allowed by default, but users/OEMs can disable them in Settings. | `areNotificationsEnabled()` still returns `false` if disabled; prompt the user to open Settings. |
| **Android 12+ (API 31+)** | Exact alarms require `SCHEDULE_EXACT_ALARM` / user approval. | Request exact alarm permission if desired, and **always fall back** to `AndroidScheduleMode.inexactAllowWhileIdle` if denied. |
| **Lower Android (< API 26)** | Uses legacy `android.settings.APP_NOTIFICATION_SETTINGS` extras (`app_package`, `app_uid`). | Handle both API 26+ and pre-26 intent extras when opening Settings. |

---

## 4. Opening Notification Settings Reliably

Do not rely solely on `flutter_local_notifications`'s `openAppNotificationSettings()` returning `true` silently:
1. Check the `bool` return value—`openAppNotificationSettings()` returns `false` (rather than throwing) when `resolveActivity()` returns `null` on Android 11+ or OEM ROMs (MIUI/ColorOS/etc.).
2. Add `<queries>` entries in `AndroidManifest.xml` (see Section 1).
3. Add a native `MethodChannel` fallback in `MainActivity.kt` that tries `startActivity` in order, catching exceptions:
   - `Settings.ACTION_APP_NOTIFICATION_SETTINGS` (or legacy pre-Oreo action)
   - `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` (App Info page — works on virtually all OEMs)
   - `Settings.ACTION_SETTINGS`
4. Always show a clear user-facing error if even the fallback returns `false`.

---

## 5. Common Issues & How to Resolve Them

| Symptom | Root Cause | Resolution |
| --- | --- | --- |
| **Works in `flutter run` (debug), fails in `flutter build apk --release`** | Release resource shrinker removed `ic_stat_flux`, causing `PlatformException(invalid_icon, ...)` during `initialize()`. | Add `tools:keep="@drawable/ic_stat_flux"` in `android/app/src/main/res/raw/keep.xml`. |
| **Clicking "Open settings" does nothing** | `openAppNotificationSettings()` returned `false` (missing `<queries>` or OEM blocked intent) and the caller ignored the `bool` result. | Add `<queries>` in `AndroidManifest.xml`, add a native `MainActivity` fallback, and check/display errors when `false`. |
| **"Notifications are turned off" dialog appears even when enabled** | `initialize()` failed silently on startup (`_initialized == false`), so `ensurePermissions()` returned `false`. | Record `_initializationError` and throw/surface it in `ensurePermissions()` so the real cause is visible. |
| **Scheduled notifications fire late or never on Xiaomi/MIUI, Oppo, Vivo** | Aggressive OEM battery optimization or disabled **Autostart**. | Fall back to inexact alarms gracefully and advise users to enable **Autostart** and set **Battery saver** to **No restrictions**. |
| **Notifications stop after phone reboot or timezone change** | Missing boot receiver or stale `tz.local` schedule. | Declare `ScheduledNotificationBootReceiver` in `AndroidManifest.xml` and resync schedules on app startup. |
| **Background "Mark as done" works in debug, fails in release** | Callback stripped by AOT tree-shaking. | Add `@pragma('vm:entry-point')` on the top-level background callback and register `DartPluginRegistrant.ensureInitialized()`. |

---

## 6. Testing Checklist Before Releasing

1. **Test on a release APK (`flutter build apk --release`)**, not just debug mode—resource shrinking and AOT tree-shaking only run in release builds.
2. **Verify with `adb logcat -s flutter:V`** while launching the release APK on a connected device to catch any `PlatformException` or initialization errors.
3. **Test all permission states**:
   - Fresh install → grant permission
   - Deny permission → tap **Open settings** → verify Settings opens → enable → return to app
   - Verify error banner appears if an operation fails
4. **Test on at least one OEM-heavy device** (e.g., Xiaomi/MIUI or Samsung) in addition to stock Android.
