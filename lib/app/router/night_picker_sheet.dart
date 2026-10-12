import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_list.dart';

/// The bounded forecast-date chooser, composed from shared sheet and row chrome.
class NightPickerSheet extends StatelessWidget {
  const NightPickerSheet({super.key, required this.selected, required this.first, required this.last, required this.today, required this.onSelect, required this.closeIcon});
  final DateTime selected;
  final DateTime first;
  final DateTime last;
  final DateTime today;
  final ValueChanged<DateTime> onSelect;
  final IconData closeIcon;
  @override
  Widget build(BuildContext context) {
    String title(DateTime day) {
      if (DateUtils.isSameDay(day, today)) return 'Today';
      if (DateUtils.isSameDay(day, DateTime(today.year, today.month, today.day - 1))) return 'Yesterday';
      if (DateUtils.isSameDay(day, DateTime(today.year, today.month, today.day + 1))) return 'Tomorrow';
      return DateFormat('EEEE').format(day);
    }
    final List<Widget> rows = <Widget>[];
    final DateTime end = DateUtils.dateOnly(last);
    // Construct civil dates rather than adding 24 hours across a DST boundary.
    for (DateTime day = DateUtils.dateOnly(first); !day.isAfter(end); day = DateTime(day.year, day.month, day.day + 1)) {
      final DateTime night = day;
      rows.add(AstrListRow(title: title(night), subtitle: DateFormat('d MMM').format(night),
        selected: DateUtils.isSameDay(night, selected), onPressed: () => onSelect(night)));
    }
    return AstrSheet(title: 'Choose a night', subtitle: 'Cloud cover forecasts reach 10 days either side of today',
      onClose: () => Navigator.pop(context), closeIcon: closeIcon, children: rows);
  }
}
