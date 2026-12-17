import 'package:flutter/material.dart';
import 'package:track/theme/colors.dart';

class HabitCompletionButton extends StatelessWidget {
  const HabitCompletionButton({
    required this.isDone,
    required this.isScheduledToday,
    required this.onPressed,
    this.onLongPress,
    super.key,
  });

  final bool isDone;
  final bool isScheduledToday;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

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
      onLongPress: onLongPress,
      icon: Icon(
        isDone ? Icons.check_circle : Icons.circle_outlined,
        color: isDone
            ? AppColors.greenTick
            : isScheduledToday
            ? null
            : Colors.grey,
      ),
    );
  }
}
