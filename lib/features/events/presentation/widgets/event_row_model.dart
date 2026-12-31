// The content of one event row (Phase 19 plan 16; CONTEXT D-14, UI-SPEC section 1).
//
// This maps an [EvaluatedEvent] to what `AstrEventRow` draws: the type glyph, the name and exactly one line.
// An informational event gives its time in the observed place's zone and nothing else. A rateable event
// gives the Objects tag, window and note, read from `projectCatalogueVisibility` and toned by
// `CatalogueVisibilityTag.tone`, so no word, tone or threshold is written here.
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_event.dart' show AstrEventRow;
import '../../../../core/design/astr_list.dart' show AstrRowVisibility;
import '../../../../core/providers/observer_input_provider.dart' show CurrentInput;
import '../../../catalog/domain/services/catalogue_visibility.dart' show CatalogueVisibilityCause;
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/event_night.dart';
import '../../domain/entities/event_type.dart';
import '../../domain/entities/event_visibility.dart';
import 'event_map_target.dart';

/// What one event row shows. [time] is for an informational event only and [visibility] for a rateable one,
/// as `AstrEventRow` requires; both null is the name alone (no resolvable time, or no verdict to give).
/// [mapTarget] is the object the map control opens, or null for an event that has none (no control is drawn).
@immutable
final class EventRowContent {
  const EventRowContent({required this.name, required this.glyph, this.time, this.visibility, this.mapTarget});

  final String name;
  final IconData glyph;
  final String? time;
  final AstrRowVisibility? visibility;
  final EventMapTarget? mapTarget;
}

/// The row for [content]: the one place a screen turns row content into `AstrEventRow`, so Home and Forecast
/// draw the same row. The map control is passed only for an event with a target, and only where a screen
/// offers the [map]. Neither Home nor Forecast does: the tag takes the map button's place.
Widget eventRowWidget(BuildContext context, EventRowContent content, {bool map = false}) {
  final EventMapTarget? target = map ? content.mapTarget : null;
  return AstrEventRow(
    name: content.name,
    glyph: content.glyph,
    time: content.time,
    visibility: content.visibility,
    onShowOnMap: target == null ? null : () => openMapTarget(context, target),
  );
}

/// The glyph of an event type: the UI-SPEC section 1 candidates, which the owner chose as they stand
/// (OPEN-4, plan 19-18). Replaced by editing this one function.
IconData eventGlyph(EventType type) => switch (type) {
      EventType.moonPhase => TablerIcons.moon,
      EventType.conjunction => TablerIcons.circlesRelation,
      EventType.meteorShower => TablerIcons.meteor,
      EventType.solarEclipse => TablerIcons.sunMoon,
      EventType.lunarEclipse => TablerIcons.moon2,
      EventType.opposition => TablerIcons.planet,
      EventType.greatestElongation => TablerIcons.arrowsLeftRight,
      EventType.equinox || EventType.solstice => TablerIcons.calendarStar,
    };

/// [instant] as a 24-hour clock time in the observed place's zone (OPEN-5), or null when the zone cannot be
/// resolved: a device or UTC time is never shown as the place's.
String? eventTimeLine(DateTime instant, AstrContext observer) {
  try {
    final DateTime local = observerTime(observer.location, instant);
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  } on Exception {
    return null;
  }
}

/// The row's visibility slot from the Objects tag: its words, window, note and quiet flag, and its tone from
/// the one word-to-tone mapping.
AstrRowVisibility _slotOf(CatalogueVisibilityTag tag) => AstrRowVisibility(
      tag.label,
      window: tag.window,
      note: tag.note,
      quiet: tag.quiet,
      tone: tag.tone,
    );

/// The content of [row] for [observer] at [now].
///
/// A rateable event with no verdict (a frame with no night, or an evaluation the shared words give no tag
/// for) is its name alone: the row says nothing it cannot back. The map target is the event's own
/// ([eventMapTarget]), the same on Home and on Forecast.
EventRowContent eventRowContent(EvaluatedEvent row, AstrContext observer, DateTime now) {
  final EventRowContent content = _contentOf(row, observer, now);
  return EventRowContent(
      name: content.name,
      glyph: content.glyph,
      time: content.time,
      visibility: content.visibility,
      mapTarget: eventMapTarget(row.event));
}

EventRowContent _contentOf(EvaluatedEvent row, AstrContext observer, DateTime now) {
  final IconData glyph = eventGlyph(row.event.type);
  final String name = row.event.name;
  if (!row.event.isRateable) {
    return EventRowContent(
        name: name,
        glyph: glyph,
        time: eventTimeLine(row.event.occurrenceUtc, observer));
  }
  final CurrentInput<EventVisibility> evaluation = row.visibility;
  if (evaluation.isLoading) {
    return EventRowContent(
        name: name, glyph: glyph, visibility: _slotOf(const CatalogueVisibilityRead.pending().tag!));
  }
  final EventVisibility? value = evaluation.value;
  if (value == null) {
    // The evaluation itself could not be read: the Objects words for a calculation that failed.
    return EventRowContent(
        name: name,
        glyph: glyph,
        visibility: _slotOf(CatalogueVisibilityTag(
            catalogueUnavailableWords(CatalogueVisibilityCause.calculationFailed),
            quiet: true)));
  }
  if (value.status == EventVisibilityStatus.informational || value.status == EventVisibilityStatus.noNight) {
    return EventRowContent(name: name, glyph: glyph);
  }
  final CatalogueVisibilityScience? science = value.science;
  if (science == null) {
    // No opportunity at all: the allowed window never meets the night.
    return EventRowContent(name: name, glyph: glyph, visibility: _slotOf(kCatalogueNotVisibleTag));
  }
  final CatalogueVisibilityTag? tag;
  try {
    tag = projectCatalogueVisibility(science, observer, now: now).tag;
  } on Exception {
    return EventRowContent(name: name, glyph: glyph);
  }
  return EventRowContent(name: name, glyph: glyph, visibility: tag == null ? null : _slotOf(tag));
}
