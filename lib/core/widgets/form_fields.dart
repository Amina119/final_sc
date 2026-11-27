import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/formatters.dart';

/// Read-only field that opens a date picker and shows `DD/MM/YYYY`.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.required = false,
    this.clearable = false,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final bool required;
  final bool clearable;

  @override
  Widget build(BuildContext context) => FormField<DateTime>(
        initialValue: value,
        validator: (_) =>
            required && value == null ? context.tr('field_required') : null,
        builder: (state) => InkWell(
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? now,
              firstDate: firstDate ?? DateTime(now.year - 5),
              lastDate: lastDate ?? DateTime(now.year + 5),
            );
            if (picked != null) {
              state.didChange(picked);
              onChanged(picked);
            }
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              errorText: state.errorText,
              suffixIcon: clearable && value != null
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        state.didChange(null);
                        onChanged(null);
                      },
                    )
                  : const Icon(Icons.calendar_today),
            ),
            child: Text(value == null ? '' : formatDate(value)),
          ),
        ),
      );
}

/// Dropdown over a list of items with an optional "All" entry (null).
class SelectField<T> extends StatelessWidget {
  const SelectField({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.itemLabel,
    required this.onChanged,
    this.allowAll = false,
    this.required = false,
    this.itemValue,
    this.nullLabel,
  });

  final String label;
  final List<T> items;
  final Object? value;
  final String Function(T item) itemLabel;
  final ValueChanged<T?> onChanged;
  final bool allowAll;
  final bool required;

  /// Label of the null entry (defaults to "All").
  final String? nullLabel;

  /// Value used for equality (e.g. the id); defaults to the item itself.
  final Object? Function(T item)? itemValue;

  @override
  Widget build(BuildContext context) {
    Object? keyOf(T item) => itemValue == null ? item : itemValue!(item);
    final selected = items.where((i) => keyOf(i) == value).firstOrNull;
    return DropdownButtonFormField<T?>(
      key: ValueKey('$label-${value ?? 'none'}-${items.length}'),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
          required && v == null ? context.tr('field_required') : null,
      items: [
        if (allowAll)
          DropdownMenuItem<T?>(
              value: null, child: Text(nullLabel ?? context.tr('all'))),
        for (final item in items)
          DropdownMenuItem<T?>(
            value: item,
            child: Text(itemLabel(item), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// Button that picks a date range and shows it as `DD/MM/YYYY – DD/MM/YYYY`.
class DateRangeButton extends StatelessWidget {
  const DateRangeButton({super.key, required this.value, required this.onChanged});
  final DateTimeRange? value;
  final ValueChanged<DateTimeRange?> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = value == null
        ? context.tr('any_date')
        : '${formatDate(value!.start)} – ${formatDate(value!.end)}';
    return InputChip(
      avatar: const Icon(Icons.date_range, size: 18),
      label: Text(label),
      onPressed: () async {
        final now = DateTime.now();
        final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(now.year - 3),
          lastDate: DateTime(now.year + 2),
          initialDateRange: value,
        );
        if (picked != null) onChanged(picked);
      },
      onDeleted: value == null ? null : () => onChanged(null),
    );
  }
}
