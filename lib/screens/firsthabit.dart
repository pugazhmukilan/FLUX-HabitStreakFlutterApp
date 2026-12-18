import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:track/bloc/habit_bloc.dart';
import 'package:track/screens/home.dart';
import 'package:track/Models/habithive.dart';
import 'package:track/services/notification_service.dart';
import 'package:track/theme/colors.dart';
import 'package:track/widgets/app_notification.dart';
import 'package:track/widgets/nextbutton.dart';
import 'package:track/widgets/reminder_picker.dart';
import 'package:track/widgets/weekday_selector.dart';

class FirstHabit extends StatefulWidget {
  const FirstHabit({super.key});

  @override
  State<FirstHabit> createState() => _FirstHabitState();
}

class _FirstHabitState extends State<FirstHabit> {
  TextEditingController firsthabit = TextEditingController();
  bool showError = false;
  Set<int> selectedDays = Habit.everyDay.toSet();
  int? reminderMinutes;

  void validateField() {
    setState(() {
      showError = firsthabit.text.trim().isEmpty; // 👈 show error when empty
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(8.0),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 16,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      SizedBox(height: 50),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        textBaseline: TextBaseline.ideographic,
                        children: [
                          Text(
                            "Add your  ",
                            style: TextStyle(
                              fontFamily: "schibstedGrotesk",
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Image(
                            image: AssetImage("assets/first.png"),
                            height: 40,
                          ),
                          Text(
                            "   First Habit",
                            style: TextStyle(
                              fontFamily: "schibstedGrotesk",
                              fontSize: 24,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        "What is the first habit you want to track?",
                        style: TextStyle(
                          fontFamily: "schibstedGrotesk",
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                      SizedBox(height: 30),
                      TextField(
                        cursorColor: AppColors.greenprimary,
                        controller: firsthabit,

                        decoration: InputDecoration(
                          fillColor: AppColors.green1.withValues(alpha: 0.5),

                          focusColor: AppColors.green2.withValues(alpha: 0.5),
                          hintText: "Eg: Drink Water",
                          hintStyle: TextStyle(
                            fontFamily: "schibstedGrotesk",
                            fontSize: 14,
                            color: Colors.grey.withValues(alpha: 0.5),
                          ),
                          contentPadding: EdgeInsets.symmetric(
                            vertical: 20,
                            horizontal: 20,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide(color: Colors.grey),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide(
                              color: AppColors.green2.withValues(alpha: 0.5),
                            ),
                          ),

                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide(color: Colors.red),
                          ),

                          errorText: showError
                              ? "Please enter a habit"
                              : null, // 👈 show error text
                        ),
                      ),
                      SizedBox(height: 24),
                      WeekdaySelector(
                        selectedDays: selectedDays,
                        onChanged: (days) {
                          setState(() {
                            selectedDays = days;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.notifications_none_rounded),
                        title: const Text(
                          'Reminder',
                          style: TextStyle(
                            fontFamily: "schibstedGrotesk",
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          reminderMinutes == null
                              ? 'No reminder'
                              : formatReminderTime(context, reminderMinutes),
                          style: const TextStyle(
                            fontFamily: "schibstedGrotesk",
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        trailing: reminderMinutes == null
                            ? null
                            : IconButton(
                                tooltip: 'Clear reminder',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  setState(() {
                                    reminderMinutes = null;
                                  });
                                },
                              ),
                        onTap: () async {
                          final picked = await pickReminderTime(
                            context,
                            initialMinutes: reminderMinutes,
                          );
                          if (picked != null) {
                            setState(() {
                              reminderMinutes = picked;
                            });
                          }
                        },
                      ),
                      Spacer(),
                      Center(
                        child: NextButton(
                          pressed: () async {
                            validateField();
                            if (showError) {
                              return;
                            }
                            final scheduledDays = selectedDays.toList()
                              ..sort();
                            final reminder = reminderMinutes;
                            if (reminder != null) {
                              try {
                                await NotificationService.instance
                                    .ensurePermissions();
                              } catch (error) {
                                if (context.mounted) {
                                  AppNotification.show(
                                    context,
                                    'Could not check notification permission: $error',
                                    type: AppNotificationType.error,
                                  );
                                }
                              }
                            }
                            if (!context.mounted) {
                              return;
                            }
                            context.read<HabitBloc>().add(
                              AddHabit(
                                firsthabit.text.trim(),
                                scheduledDays: scheduledDays,
                                reminderMinutes: reminder,
                              ),
                            );
                            // Proceed to next step
                            Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(builder: (context) => Home()),
                              (route) => false,
                            );
                          },
                        ),
                      ),
                      SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
