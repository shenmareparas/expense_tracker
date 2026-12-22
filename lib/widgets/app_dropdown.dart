import 'package:material_ui/material_ui.dart';

class AppDropdownButton<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const AppDropdownButton({
    super.key,
    required this.value,
    required this.items,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderRadius = BorderRadius.circular(12);

    final hasValue = items.any((item) => item.value == value);
    final effectiveItems = items.map((item) {
      return DropdownMenuItem<T>(
        value: item.value,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          child: item.child,
        ),
      );
    }).toList();

    if (!hasValue) {
      effectiveItems.insert(
        0,
        DropdownMenuItem<T>(
          value: value,
          child: DefaultTextStyle.merge(
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            child: Text(value.toString()),
          ),
        ),
      );
    }

    return DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        items: effectiveItems,
        onChanged: onChanged,
        icon: Icon(
          Icons.keyboard_arrow_down_rounded,
          color: theme.colorScheme.onSurfaceVariant,
          size: 18,
        ),
        dropdownColor: theme.colorScheme.surface,
        borderRadius: borderRadius,
        elevation: 2,
        style: TextStyle(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
  }
}
