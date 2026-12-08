import 'package:flutter/material.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../core/design/astr_calendar.dart';
import '../../core/design/astr_feedback.dart';
import '../../features/context/domain/entities/observing_night_date.dart';

/// Picks the civil date of an observing night and emits its evening instant.
class NightPickerSheet extends StatelessWidget {
  const NightPickerSheet({
    super.key,
    required this.selected,
    required this.first,
    required this.last,
    required this.today,
    required this.onSelect,
    required this.closeIcon,
  });

  final DateTime selected;
  final DateTime first;
  final DateTime last;
  final DateTime today;
  final ValueChanged<DateTime> onSelect;
  final IconData closeIcon;

  @override
  Widget build(BuildContext context) => AstrSheet(
        title: 'Choose a night',
        subtitle: '10 days either side of today',
        expand: false,
        bodySidePadding: 0,
        onClose: () => Navigator.pop(context),
        closeIcon: closeIcon,
        children: <Widget>[
          AstrCalendar(
            selected: selected,
            today: today,
            first: first,
            last: last,
            previousIcon: TablerIcons.chevronLeft,
            nextIcon: TablerIcons.chevronRight,
            onSelect: (DateTime day) => onSelect(observingNightInstant(day)),
          ),
        ],
      );
}
