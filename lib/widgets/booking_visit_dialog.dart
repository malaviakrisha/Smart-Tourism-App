import 'package:flutter/material.dart';

import '../models/booking_model.dart';

class BookingVisitDialog extends StatefulWidget {
  const BookingVisitDialog({super.key, required this.shopName, this.today});

  final String shopName;
  final DateTime? today;

  @override
  State<BookingVisitDialog> createState() => _BookingVisitDialogState();
}

class _BookingVisitDialogState extends State<BookingVisitDialog> {
  DateTime? _date;
  BookingSlot? _slot;

  DateTime get _today => DateUtils.dateOnly(widget.today ?? DateTime.now());

  Future<void> _pickDate() async {
    final today = _today;
    final selected = _date;
    final date = await showDatePicker(
      context: context,
      currentDate: today,
      firstDate: today,
      initialDate: selected != null && !selected.isBefore(today)
          ? selected
          : today,
      lastDate: DateTime(9999, 12, 31),
      helpText: 'Choose a visit date',
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  void _finish(DateTime date, BookingSlot slot) {
    final visit = BookingVisit(date: date, slot: slot);
    if (visit.isBefore(_today)) {
      setState(() => _date = null);
      return;
    }
    Navigator.pop(context, visit);
  }

  @override
  Widget build(BuildContext context) {
    final date = _date;
    final slot = _slot;
    final styles = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Request a visit'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.shopName, style: styles.titleMedium),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              date == null
                  ? 'Choose date'
                  : MaterialLocalizations.of(context).formatFullDate(date),
            ),
          ),
          const SizedBox(height: 12),
          Text('Time slot', style: styles.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in BookingSlot.values)
                ChoiceChip(
                  label: Text(option.label),
                  selected: slot == option,
                  onSelected: (selected) =>
                      setState(() => _slot = selected ? option : null),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: date == null || slot == null
              ? null
              : () => _finish(date, slot),
          child: const Text('Send request'),
        ),
      ],
    );
  }
}

/// Formatting does not convert the calendar date to the viewer's time zone.
String bookingVisitLabel(BuildContext context, BookingVisit visit) =>
    '${MaterialLocalizations.of(context).formatFullDate(visit.date)} · ${visit.slot.label}';
