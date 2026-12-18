<p align="center">
  <img src="assets/fluxlogo.png" alt="FLUX Logo" width="150"/>
</p>

<h1 align="center">FLUX - Habit Tracker</h1>

<p align="center">
  <img src="assets/poster.png" alt="FLUX App Poster"/>
</p>

<p align="center">
  A minimalist and beautiful habit tracking application built with Flutter to help you build and maintain positive habits.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-flutter-blue.svg" alt="Platform">
  <img src="https://img.shields.io/badge/license-MIT-green.svg" alt="License">
  <img src="https://img.shields.io/badge/state%20management-bloc-purple.svg" alt="State Management">
  <img src="https://img.shields.io/badge/database-hive-yellow.svg" alt="Database">
</p>

---

## 🌟 About The Project

FLUX is a personal habit tracker that helps you turn small, repeatable actions into lasting routines. Add the habits you want to build, choose the days you plan to do them, and track your progress with streaks and a GitHub-style heatmap. Your habit data is stored locally on your device, and encrypted backups let you carry it to another device.

FLUX is designed for people who want a simple way to stay consistent without a complicated planning system. A quick daily check-in shows what is scheduled, what is complete, and how your effort adds up over time.

## ✨ Features

- **Flexible habit schedules**: Choose the weekdays for each habit, so routines fit your real schedule. Rest days are not treated as missed days.
- **Quick daily tracking**: Mark a habit complete from Home with one tap. The habit detail page also lets you undo today's completion.
- **Streaks**: See your current and highest streaks, calculated using the days you scheduled.
- **Progress heatmaps**: View your activity over time in a GitHub-style heatmap. Open a habit's detail page for its own history and recent activity.
- **Correct past entries**: In habit details, update eligible past scheduled days if you need to record or correct a completion. Future, rest, and out-of-range days cannot be edited.
- **Local reminders and repeat goals**: Set multiple reminder times for a habit. With two or more reminders, each scheduled day has a matching completion target, so you can track routines such as three short practice sessions. A tap adds one, and a long press completes the target. Reminder notifications also include a **Mark as done** action so you can record progress without opening FLUX.
- **Daily progress and streaks**: Recurring habits show progress such as `2/3`. The heatmap marks a day after the first completion, while streaks grow only when you reach that day's full target. Partial progress today does not break an existing streak; a past scheduled day left partial does.
- **Archive and restore**: Archive habits you no longer track without losing their history. Restore them later, or start fresh if you add an archived habit again.
- **Compact Home view**: Hide schedule, reminder, and streak details when you want to see more habits at once.
- **Android home-screen widgets**: Add a 2×2 progress widget, a 4×2 daily habit checklist, or a 4×4 heatmap with a checklist. Check-ins use the same completion rules as the app, including recurring `count/target` progress. See [Android home-screen widgets](docs/home_widgets.md) for setup and device limitations.
- **Light and dark themes**: Choose the appearance that is comfortable for you; your theme preference is saved.
- **Encrypted backup and restore**: Export your data to a `.fluxbackup` file protected by a passphrase, then import it on another device. Import replaces the app's current data after a clear confirmation, so export a backup first if you want to keep the current data.
- **On-device storage**: Habits and progress are saved locally, so you can use FLUX without creating an account or relying on cloud sync.

## 📸 Screenshots

<table align="center">
  <tr>
    <td align="center"><strong>Welcome Page (Light)</strong></td>
    <td align="center"><strong>Welcome Page (Dark)</strong></td>
  </tr>
  <tr>
    <td><img src="assets/mockimages/light welcome page.png" alt="Light Welcome" width="250"/></td>
    <td><img src="assets/mockimages/darkwelcome.png" alt="Dark Welcome" width="250"/></td>
  </tr>
  <tr>
    <td align="center"><strong>Home Page (Light)</strong></td>
    <td align="center"><strong>Home Page (Dark)</strong></td>
  </tr>
  <tr>
    <td><img src="assets/mockimages/ligh homepage.png" alt="Light Home" width="250"/></td>
    <td><img src="assets/mockimages/dark home page.png" alt="Dark Home" width="250"/></td>
  </tr>
  <tr>
    <td align="center"><strong>First Habit (Light)</strong></td>
    <td align="center"><strong>First Habit (Dark)</strong></td>
  </tr>
  <tr>
    <td><img src="assets/mockimages/light first habit.png" alt="Light First Habit" width="250"/></td>
    <td><img src="assets/mockimages/dark first habit page.png" alt="Dark First Habit" width="250"/></td>
  </tr>
</table>

## 🛠️ Built With

- **[Flutter](https://flutter.dev/)** - The UI toolkit for building beautiful, natively compiled applications for mobile, web, and desktop from a single codebase.
- **[Dart](https://dart.dev/)** - The programming language used by Flutter.
- **[BLoC](https://bloclibrary.dev/)** - A predictable state management library for Dart that helps implement the BLoC design pattern.
- **[Hive](https://pub.dev/packages/hive)** - A lightweight and blazing fast key-value database written in pure Dart.

## 🏗️ Project Structure

- **`lib/screens/`**: App screens, including onboarding, Home, Settings, and habit details.
- **`lib/widgets/`**: Reusable interface components such as habit controls, weekday selection, and reminder pickers.
- **`lib/bloc/`**: Habit and theme state management and application logic.
- **`lib/Models/`**: Habit data models and analytics calculations.
- **`lib/services/`**: Local backup, notification scheduling, and Android home-widget services.
- **Local persistence**: Hive stores habits, completion logs, and heatmap data; SharedPreferences stores simple preferences such as the theme.

## 🚀 Getting Started

To get a local copy up and running, follow these simple steps.

### Prerequisites

- You must have the Flutter SDK installed on your machine. For instructions, see the [official Flutter documentation](https://flutter.dev/docs/get-started/install).

### Installation

1.  **Clone the repository:**
    ```sh
    git clone https://github.com/pugazhmukilan/FLUX-HabitStreakFlutterApp.git
    ```
2.  **Navigate to the project directory:**
    ```sh
    cd FLUX-HabitStreakFlutterApp
    ```
3.  **Install dependencies:**
    ```sh
    flutter pub get
    ```
4.  **Run the Hive code generator:**
    This step is necessary to generate the adapter for your `Habit` model.
    ```sh
    dart run build_runner build --delete-conflicting-outputs
    ```
5.  **Run the app:**
    ```sh
    flutter run
    ```

## 📦 Google Play Store release

Release builds must use a private upload keystore. Never commit the keystore or
`android/key.properties`; both are ignored by Git.

1. Generate an upload keystore from PowerShell:

   ```powershell
   keytool -genkeypair -v `
     -keystore android\upload-keystore.jks `
     -alias upload `
     -keyalg RSA `
     -keysize 2048 `
     -validity 10000
   ```

2. Copy `android\key.properties.example` to `android\key.properties` and replace
   the placeholder values. Keep `storeFile=upload-keystore.jks` when the
   keystore is inside the `android` directory.

3. Build the Play Store bundle:

   ```powershell
   flutter clean
   flutter pub get
   flutter build appbundle --release
   ```

   The signed bundle is created at
   `build\app\outputs\bundle\release\app-release.aab`.

Back up the keystore and both passwords securely. Losing the upload keystore
can prevent future updates unless Play App Signing supports an upload-key reset.

## 📄 License

Distributed under the MIT License. See `LICENSE` for more information.

---

<p align="center">
  Made with ❤️ by pugazhmukilan
</p>
