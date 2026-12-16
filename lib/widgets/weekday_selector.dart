import 'package:flutter/material.dart';
import 'package:track/theme/colors.dart';

class WeekdaySelector extends StatelessWidget {
  const WeekdaySelector({
    super.key,
    required this.selectedDays,
    required this.onChanged,
    this.label = 'Repeat on',
  });

  final Set<int> selectedDays;
  final ValueChanged<Set<int>> onChanged;
  final String label;

  static const List<String> _labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  void _toggle(int weekday) {
    final next = Set<int>.from(selectedDays);
    if (next.contains(weekday)) {
      if (next.length == 1) {
        return;
      }
      next.remove(weekday);
    } else {
      next.add(weekday);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.greylight : AppColors.greydark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'schibstedGrotesk',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var weekday = 1; weekday <= 7; weekday++)
              Expanded(
                child: Center(
                  child: _WeekdayButton(
                    label: _labels[weekday - 1],
                    selected: selectedDays.contains(weekday),
                    textColor: textColor,
                    onTap: () => _toggle(weekday),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _WeekdayButton extends StatelessWidget {
  const _WeekdayButton({
    required this.label,
    required this.selected,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: 36,
      child: Material(
        color: selected ? AppColors.greenprimary : Colors.transparent,
        shape: CircleBorder(
          side: BorderSide(
            color: selected
                ? AppColors.greenprimary
                : textColor.withValues(alpha: 0.25),
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'schibstedGrotesk',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.white : textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
