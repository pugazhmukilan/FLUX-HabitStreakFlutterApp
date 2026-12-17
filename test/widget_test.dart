import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/habit_completion_button.dart';
import 'package:track/widgets/reminder_picker.dart';
import 'package:track/widgets/weekday_selector.dart';

void main() {
  testWidgets('completion button shows a check only after completion', (
    tester,
  ) async {
    var isDone = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return HabitCompletionButton(
                isDone: isDone,
                isScheduledToday: true,
                onPressed: () => setState(() => isDone = true),
              );
            },
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
    expect(find.byTooltip('Mark complete'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark complete'));
    await tester.pump();

    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.check_circle)).color,
      AppColors.greenTick,
    );
    expect(find.byTooltip('Completed today'), findsOneWidget);
  });

  testWidgets('weekday selector can toggle days off and on', (tester) async {
    var selected = {1, 2, 3, 4, 5, 6, 7};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return WeekdaySelector(
                selectedDays: selected,
                onChanged: (days) => setState(() => selected = days),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('M'));
    await tester.pump();
    expect(selected.contains(1), isFalse);

    await tester.tap(find.text('M'));
    await tester.pump();
    expect(selected.contains(1), isTrue);
  });

  testWidgets('weekday selector keeps at least one day selected', (
    tester,
  ) async {
    var selected = {1};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return WeekdaySelector(
                selectedDays: selected,
                onChanged: (days) => setState(() => selected = days),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('M'));
    await tester.pump();
    expect(selected, equals({1}));
  });

  testWidgets('reminder picker accepts typed time in input mode', (
    tester,
  ) async {
    int? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  result = await pickReminderTime(
                    context,
                    initialMinutes: 9 * 60,
                  );
                },
                child: const Text('Open'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final dialogTheme = Theme.of(tester.element(find.text('OK')));
    expect(dialogTheme.colorScheme.primary, AppColors.greenprimary);
    expect(dialogTheme.colorScheme.onPrimary, AppColors.white);
    expect(
      dialogTheme.textButtonTheme.style?.foregroundColor?.resolve(
        const <WidgetState>{},
      ),
      AppColors.greenprimary,
    );

    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), '10');
    await tester.enterText(fields.at(1), '45');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(result, 10 * 60 + 45);
  });
}
