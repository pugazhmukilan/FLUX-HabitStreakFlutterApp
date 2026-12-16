import 'package:flutter/material.dart';
import 'package:track/theme/colors.dart';

class HabitCompletionButton extends StatelessWidget {
  const HabitCompletionButton({
    required this.isDone,
    required this.isScheduledToday,
    required this.onPressed,
    super.key,
  });

  final bool isDone;
  final bool isScheduledToday;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tooltip = isDone
        ? 'Completed today'
        : isScheduledToday
        ? 'Mark complete'
        : 'Not scheduled today';

    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(
        isDone ? Icons.check_circle : Icons.check_rounded,
        color: isDone
            ? AppColors.greenTick
            : isScheduledToday
            ? null
            : Colors.grey,
      ),
    );
  }
}
