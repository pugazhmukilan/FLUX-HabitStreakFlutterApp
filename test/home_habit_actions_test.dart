import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/screens/home.dart';
import 'package:track/services/habit_reminder_scheduler.dart';

void main() {
  late Directory tempDir;
  late Box<Habit> habitBox;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('flux_home_actions');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(HabitReminderAdapter());
    }
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(HabitAdapter());
    }
    habitBox = await Hive.openBox<Habit>('habits');
    await Hive.openBox<int>('heatmap');
    await Hive.openBox('settings');
    await Hive.openBox('habitLogs');
  });

  setUp(() async {
    await habitBox.clear();
    await Hive.box<int>('heatmap').clear();
    await Hive.box('habitLogs').clear();
    final today = DateTime.now();
    await habitBox.put(
      'Read',
      Habit(
        isDone: false,
        lastUpdated: today,
        lastStreakUpdate: today,
        reminderMinutes: 8 * 60,
        reminderIdBase: 80,
        reminders: [HabitReminder(timeMinutes: 8 * 60, notificationIdBase: 80)],
      ),
    );
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('habit actions are in the detail AppBar, not Home tiles', (
    tester,
  ) async {
    final bloc = HabitBloc(scheduler: const NoopReminderScheduler());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      BlocProvider.value(
        value: bloc,
        child: const MaterialApp(home: Home()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byTooltip('Analytics'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.byTooltip('Habit options'), findsNothing);

    await tester.tap(find.byTooltip('Compact view'));
    await tester.pumpAndSettle();
    expect(find.text('Every day'), findsNothing);
    expect(find.textContaining('Highest'), findsNothing);
    expect(find.byTooltip('Mark complete'), findsOneWidget);
    await tester.tap(find.byTooltip('Show full habit details'));
    await tester.pumpAndSettle();
    expect(find.text('Every day'), findsOneWidget);
    expect(find.textContaining('Highest'), findsOneWidget);

    await tester.tap(find.text('Read').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Habit options'), findsOneWidget);
    await tester.tap(find.byTooltip('Habit options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Archive'), findsNothing);

    await tester.tap(find.text('Edit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Edit habit'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.ensureVisible(find.text('Add reminder'));
    await tester.pumpAndSettle();
    expect(find.text('Add reminder'), findsOneWidget);
    expect(find.byTooltip('Edit reminder'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit reminder'));
    await tester.pumpAndSettle();
    expect(find.text('Reminder time'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add reminder'));
    await tester.pumpAndSettle();
    expect(find.text('Reminder time'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.widgetWithText(FilledButton, 'Save changes')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit habit'), findsNothing);
    expect(habitBox.get('Read')!.reminders, hasLength(1));

    await tester.tap(find.byTooltip('Habit options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Delete habit?'), findsOneWidget);
    expect(find.textContaining('tracking history'), findsOneWidget);
    expect(habitBox.containsKey('Read'), isTrue);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(habitBox.containsKey('Read'), isTrue);
    expect(habitBox.get('Read')!.archived, isFalse);

    await tester.tap(find.byTooltip('Habit options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(habitBox.get('Read')!.archived, isTrue);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.byTooltip('Habit options'), findsNothing);
    expect(find.textContaining('was deleted'), findsOneWidget);
  });
}
