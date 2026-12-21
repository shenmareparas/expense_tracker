import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/date_formatter.dart';
import '../utils/haptics.dart';

/// Shared quick date & time selector (`Today`, `Yesterday`, custom date, time).
class QuickDateTimeRow extends StatelessWidget {
  final DateTime selectedDate;
  final TimeOfDay selectedTime;
  final ValueChanged<DateTime> onDateChanged;
  final ValueChanged<TimeOfDay> onTimeChanged;

  const QuickDateTimeRow({
    super.key,
    required this.selectedDate,
    required this.selectedTime,
    required this.onDateChanged,
    required this.onTimeChanged,
  });

  Future<void> _pickCustomDate(BuildContext context) async {
    AppHaptics.selectionClick(context);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate.isAfter(now) ? now : selectedDate,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (picked != null) {
      onDateChanged(picked);
    }
  }

  Future<void> _pickTime(BuildContext context) async {
    AppHaptics.selectionClick(context);
    final picked = await showTimePicker(
      context: context,
      initialTime: selectedTime,
    );
    if (picked == null) return;

    final now = DateTime.now();
    final chosenDateTime = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      picked.hour,
      picked.minute,
    );
    if (chosenDateTime.isAfter(now)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot select a future time.')),
        );
      }
      return;
    }
    onTimeChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final current = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );

    final isToday = current == today;
    final isYesterday = current == yesterday;
    final isCustom = !isToday && !isYesterday;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _DatePill(
            label: 'Today',
            isSelected: isToday,
            onTap: () {
              AppHaptics.selectionClick(context);
              onDateChanged(today);
            },
          ),
          const SizedBox(width: 8),
          _DatePill(
            label: 'Yesterday',
            isSelected: isYesterday,
            onTap: () {
              AppHaptics.selectionClick(context);
              onDateChanged(yesterday);
            },
          ),
          const SizedBox(width: 8),
          _DatePill(
            label: isCustom ? DateFormatter.formatDate(selectedDate) : 'Pick',
            icon: Icons.calendar_today_rounded,
            isSelected: isCustom,
            onTap: () => _pickCustomDate(context),
          ),
          const SizedBox(width: 8),
          _DatePill(
            label: selectedTime.format(context),
            icon: Icons.access_time_rounded,
            isSelected: false,
            isAccent: true,
            onTap: () => _pickTime(context),
          ),
        ],
      ),
    );
  }
}

class _DatePill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool isSelected;
  final bool isAccent;
  final VoidCallback onTap;

  const _DatePill({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.isAccent = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final bgColor = isSelected
        ? primary.withValues(alpha: isDark ? 0.24 : 0.14)
        : (isDark
              ? Colors.white.withValues(alpha: 0.05)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ));
    final fgColor = (isSelected || isAccent)
        ? primary
        : theme.colorScheme.onSurface;

    return Material(
      color: bgColor,
      borderRadius: AppRadii.pillBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.pillBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: AppRadii.pillBorder,
            border: Border.all(
              color: isSelected
                  ? primary.withValues(alpha: 0.55)
                  : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fgColor),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
