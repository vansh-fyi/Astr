import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';

/// A month grid for choosing a civil date within inclusive bounds.
class AstrCalendar extends StatefulWidget {
  const AstrCalendar({
    super.key,
    required this.selected,
    required this.today,
    required this.first,
    required this.last,
    required this.previousIcon,
    required this.nextIcon,
    required this.onSelect,
  });

  final DateTime selected;
  final DateTime today;
  final DateTime first;
  final DateTime last;
  final IconData previousIcon;
  final IconData nextIcon;
  final ValueChanged<DateTime> onSelect;

  @override
  State<AstrCalendar> createState() => _AstrCalendarState();
}

class _AstrCalendarState extends State<AstrCalendar> {
  final ScrollController _daysController = ScrollController();
  late DateTime _month = _initialMonth();

  @override
  void dispose() {
    _daysController.dispose();
    super.dispose();
  }

  DateTime _initialMonth() {
    final DateTime selected = DateUtils.dateOnly(widget.selected);
    final DateTime first = DateUtils.dateOnly(widget.first);
    final DateTime last = DateUtils.dateOnly(widget.last);
    final DateTime initial = selected.isBefore(first)
        ? first
        : selected.isAfter(last)
            ? last
            : selected;
    return DateTime(initial.year, initial.month);
  }

  @override
  void didUpdateWidget(AstrCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(widget.selected, oldWidget.selected) ||
        !DateUtils.isSameDay(widget.first, oldWidget.first) ||
        !DateUtils.isSameDay(widget.last, oldWidget.last)) {
      _month = _initialMonth();
    }
  }

  @override
  Widget build(BuildContext context) {
    final MaterialLocalizations labels = MaterialLocalizations.of(context);
    final DateFormat weekday =
        DateFormat.E(Localizations.localeOf(context).toString());
    final DateTime first = DateUtils.dateOnly(widget.first);
    final DateTime last = DateUtils.dateOnly(widget.last);
    final DateTime previous = DateTime(_month.year, _month.month - 1);
    final DateTime next = DateTime(_month.year, _month.month + 1);
    final int offset =
        (_month.weekday % DateTime.daysPerWeek - labels.firstDayOfWeekIndex) %
            DateTime.daysPerWeek;
    final int days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final int weeks =
        (offset + days + DateTime.daysPerWeek - 1) ~/ DateTime.daysPerWeek;

    Widget arrow(IconData icon, String label, DateTime? target) {
      final VoidCallback? go =
          target == null ? null : () => setState(() => _month = target);
      return AstrHitTarget(
        onPressed: go,
        child: AstrGlassTile(
          icon: icon,
          label: label,
          tone: AstrTone.spaceGrey,
          size: AstrTileSize.sm,
          onPressed: go,
        ),
      );
    }

    return Column(
      spacing: AstrSpace.f8,
      children: <Widget>[
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f13),
            child: Row(
              children: <Widget>[
                arrow(widget.previousIcon, labels.previousMonthTooltip,
                    _month.isAfter(first) ? previous : null),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(labels.formatMonthYear(_month),
                        textAlign: TextAlign.center, style: AstrText.labelMd),
                  ),
                ),
                arrow(widget.nextIcon, labels.nextMonthTooltip,
                    next.isAfter(last) ? null : next),
              ],
            )),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = math.max(
              constraints.maxWidth,
              AstrSize.touchTarget * DateTime.daysPerWeek,
            );
            return Scrollbar(
              controller: _daysController,
              thumbVisibility: width > constraints.maxWidth,
              child: SingleChildScrollView(
                  controller: _daysController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AstrSpace.f3),
                          child: ExcludeSemantics(
                            child: _week((int column) => Text(
                                  weekday.format(DateTime.utc(2026, 1,
                                      4 + labels.firstDayOfWeekIndex + column)),
                                  style: AstrText.labelSm,
                                  textAlign: TextAlign.center,
                                )),
                          ),
                        ),
                        for (int week = 0; week < weeks; week++)
                          _week((int column) {
                            final int day = week * DateTime.daysPerWeek +
                                column -
                                offset +
                                1;
                            if (day < 1 || day > days) {
                              return const SizedBox.shrink();
                            }
                            final DateTime date =
                                DateTime(_month.year, _month.month, day);
                            return _day(labels, date,
                                !date.isBefore(first) && !date.isAfter(last));
                          }),
                      ],
                    ),
                  )),
            );
          },
        ),
      ],
    );
  }

  Widget _week(Widget Function(int) cell) => Row(
        children: <Widget>[
          for (int column = 0; column < DateTime.daysPerWeek; column++)
            Expanded(child: cell(column)),
        ],
      );

  Widget _day(MaterialLocalizations labels, DateTime date, bool enabled) {
    final bool isToday = DateUtils.isSameDay(date, widget.today);
    final bool selected = DateUtils.isSameDay(date, widget.selected);
    final String number = labels.formatDecimal(date.day);
    final String label = isToday
        ? '${labels.currentDateLabel}, ${labels.formatFullDate(date)}'
        : labels.formatFullDate(date);
    void select() => widget.onSelect(date);

    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        if (enabled)
          AstrHitTarget(
            onPressed: select,
            child: ConstrainedBox(
                constraints:
                    const BoxConstraints(minWidth: AstrSize.controlCompact),
                child: AstrGlassButton(
                  label: number,
                  semanticLabel: label,
                  variant: AstrButtonVariant.glass,
                  tone: selected ? AstrTone.deepSpace : AstrTone.spaceGrey,
                  compact: true,
                  selected: selected,
                  rounded: true,
                  snug: true,
                  onPressed: select,
                )),
          )
        else
          SizedBox(
            height: AstrSize.touchTarget,
            child: Center(
              child: Semantics(
                enabled: false,
                child: Text(number,
                    semanticsLabel: label,
                    style: AstrText.labelMd.copyWith(color: AstrRoles.muted)),
              ),
            ),
          ),
        if (isToday)
          Positioned(
            bottom: AstrSpace.f5,
            child: DecoratedBox(
              decoration:
                  BoxDecoration(shape: BoxShape.circle, color: AstrRoles.text),
              child: const SizedBox.square(dimension: AstrSpace.f3),
            ),
          ),
      ],
    );
  }
}
