import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/weather.dart';
import '../providers/air_quality_provider.dart';
import '../providers/home_facts_provider.dart';
import '../providers/weather_provider.dart';
import 'air_quality_words.dart';
import 'atmospherics_sheet.dart';

/// Home's conditions card: maps the night's facts, weather and rise/set times
/// to the documented [AstrConditionsCard]. The verdict itself is the hero's;
/// the card states the dark hours and moon time, or why they are missing.
///
/// The cloud bar's foot is the hour's air quality (AIR-04, D-02, D-03): its
/// own keyed input, independent of the cloud, with the AQI in a badge, a
/// note when it is stale or missing, and a local Retry only when it can help.
///
/// Each region follows its own keyed input, so a new place or date replaces
/// only what depends on it, in the same frame: the facts and times are
/// astronomy and never wait for weather; the cloud cell is the hour's weather.
/// The times are the typed daily events (D-01 to D-03, D-10): each cell is a
/// certified time or `--:--`, and a known time stays beside an absent,
/// pending or unavailable sibling. The four cells are always there. Why a
/// cell has no time, a confirmed answer included, is one plain line under the
/// cells, never inside them. A recoverable failure offers one local Retry
/// beside that line: it runs the same key's day again, busy and disabled until
/// the reply, and the times replace the line quietly. An unsupported date, a
/// verified-height requirement, an indeterminate slot and a calculation that
/// would fail again offer none.
class ConditionsCard extends ConsumerWidget {
  const ConditionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<NightFacts> facts = ref.watch(nightFactsStateProvider);
    final CurrentInput<DayEventSlots> events = ref.watch(dayEventSlotsStateProvider);
    final CurrentInput<AirQualityReading> airQuality = ref.watch(airQualityInputStateProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final DateTime Function() clock = ref.watch(observerClockProvider);

    final String title = observer == null || observer.isCurrentTime
        ? 'Tonight'
        : 'Selected night';

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime instant) {
      if (observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    final DayEventSlots? slots = events.value;
    // A same-key Retry keeps the settled day and its note; the reload is the
    // busy state, so the Retry stays in place, disabled, until the reply.
    final bool retryable = timesRetryable(slots);
    final bool retrying = retryable && ref.watch(dayEventSlotsResultProvider).isLoading;
    final bool today = observer != null && observerIsToday(observer, clock());
    // With no typed day and nothing loading the times failed as a whole: four
    // `--:--` cells and the note, never a status in place of the cells.
    const BodyEvents failed = BodyEvents(EventCell.missing(EventGap.unavailable), EventCell.missing(EventGap.unavailable));
    // The AQI foot is its own input (D-05): it never follows the cloud, and a running
    // Retry draws exactly the loading foot until the new reading settles.
    final bool airQualityRetrying =
        ref.watch(airQualityRetryingProvider) || ref.watch(airQualityInputResultProvider).isLoading;
    final AstrCloudAqi aqi = observer == null
        ? const AstrCloudAqi(state: AstrDataState.loading)
        : AirQualityWords.foot(
            airQuality,
            location: observer.location,
            now: clock(),
            // The foot offers it only for a failure a new attempt can fix (never for an
            // unsupported date), as the weather Retry does.
            onRetry: () => unawaited(retryAirQuality(ref)),
            retryBusy: airQualityRetrying,
          );
    final BodyEvents? sun = slots == null
        ? (events.isLoading ? null : failed)
        : eventCells(slots.sun, body: 'Sun', today: today, local: local);
    final BodyEvents? moon = slots == null
        ? (events.isLoading ? null : failed)
        : eventCells(slots.moon, body: 'Moon', today: today, local: local);

    return AstrConditionsCard(
      title: title,
      subtitle: facts.isLoading ? 'Reading the sky' : _facts(facts.value),
      cloud: weather.value?.cloudCover,
      cloudState: weather.hasValue
          ? AstrCloudBarState.data
          : weather.hasError
              ? AstrCloudBarState.error
              : AstrCloudBarState.loading,
      cloudMessage: weather.hasError ? weatherProblem(weather) : null,
      // Unsupported coverage is not a transient outage: no futile Retry.
      onCloudRetry: weather.hasError && weather.retryable
          ? () => unawaited(ref.read(weatherProvider.notifier).refresh())
          : null,
      aqi: aqi,
      timesState: events.isLoading ? AstrDataState.loading : AstrDataState.data,
      sunrise: sun?.rise.value,
      sunset: sun?.set.value,
      moonrise: moon?.rise.value,
      moonset: moon?.set.value,
      timesNote: sun == null || moon == null ? null : timesNote(sun: sun, moon: moon, today: today),
      onTimesRetry: retryable ? () => retryTimes(ref) : null,
      timesRetryBusy: retrying,
      onExplore: () => showAstrSheet<void>(
          context: context, builder: (_) => const AtmosphericsSheet()),
    );
  }

  /// Whether the day's times can be retried: a body's calculation failed in a
  /// way that a new attempt can fix, such as a kernel that could not be read
  /// (T-11-09). Deterministic outcomes (an unsupported date, a height
  /// requirement, an indeterminate slot, a calculation that fails the same way
  /// again) and an exception that escaped the boundary are never retried.
  static bool timesRetryable(DayEventSlots? slots) {
    bool recoverable(AstronomyOutcome<DailyAstronomyEvents> o) =>
        o is AstronomyFailure<DailyAstronomyEvents> && o.recoverable;
    return slots != null && (recoverable(slots.sun) || recoverable(slots.moon));
  }

  /// One local Retry: the same key's typed day runs again, and only it. The
  /// qualified boundary drops a failed kernel attempt, so the new run reads the
  /// kernel again; the place, date and every other region stay as they are. A
  /// press while the day reloads does nothing.
  static void retryTimes(WidgetRef ref) {
    if (ref.read(dayEventSlotsResultProvider).isLoading) return;
    ref.invalidate(dayEventSlotsResultProvider);
  }

  /// The rise and set cells for one [body]'s typed day ("Sun" or "Moon") and
  /// its confirmed answer in words. A certified crossing is its local time
  /// (two crossings of one kind are both listed). Every other cell is `--:--`.
  /// A confirmed answer keeps its words for a screen reader ("No set today")
  /// and states them in the note as a [BodyEvents.fact]: "The Moon doesn't set
  /// today", with today only when the place's own civil date is today and on
  /// this date otherwise. A confirmed whole civil day above or below the
  /// standard horizon is "The Sun stays up all day" or "The Sun stays below
  /// the horizon all day". Anything else keeps its [EventGap] for the note. An
  /// indeterminate slot is never an absence. [subject] names the body in the
  /// facts when "The [body]" does not fit, such as an object's own name
  /// ("Sirius stays up all day").
  static BodyEvents eventCells(AstronomyOutcome<DailyAstronomyEvents> outcome,
      {required String body, String? subject, required bool today, required String? Function(DateTime) local}) {
    final String when = today ? 'today' : 'on this date';
    final String who = subject ?? 'The $body';
    switch (outcome) {
      case AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value):
        final AstronomyHorizonState? whole = value.isComplete ? value.wholeDayState : null;
        if (whole != null) {
          final bool above = whole == AstronomyHorizonState.alwaysAbove;
          final EventCell cell =
              EventCell(AstrTimeValue.none(above ? 'Stays above the horizon' : 'Stays below the horizon'));
          final String day = today ? 'all day' : 'all day on this date';
          return BodyEvents(cell, cell, above ? '$who stays up $day' : '$who stays below the horizon $day');
        }
        EventCell times(List<AstronomyCrossing> crossings) {
          final List<String?> text = <String?>[for (final AstronomyCrossing c in crossings) local(c.utc)];
          return text.isEmpty || text.contains(null)
              ? const EventCell.missing(EventGap.unavailable)
              : EventCell(AstrTimeValue.time(text.join(', ')));
        }
        EventCell slot(AstronomyEventSlot slot, String event) => switch (slot) {
              AstronomyEventCrossings(:final List<AstronomyCrossing> crossings) => times(crossings),
              AstronomyEventAbsent() => EventCell(AstrTimeValue.none('No $event $when')),
              AstronomyEventIndeterminate() => const EventCell.missing(EventGap.unavailable),
            };
        final bool noRise = value.rise is AstronomyEventAbsent;
        final bool noSet = value.set is AstronomyEventAbsent;
        final String? fact = noRise && noSet
            ? "$who doesn't rise or set $when"
            : noRise
                ? "$who doesn't rise $when"
                : noSet
                    ? "$who doesn't set $when"
                    : null;
        return BodyEvents(slot(value.rise, 'rise'), slot(value.set, 'set'), fact);
      case AstronomyDateUnsupported<DailyAstronomyEvents>():
        return const BodyEvents(EventCell.missing(EventGap.dateUnsupported), EventCell.missing(EventGap.dateUnsupported));
      case AstronomyVerifiedHeightRequired<DailyAstronomyEvents>():
        return const BodyEvents(EventCell.missing(EventGap.heightRequired), EventCell.missing(EventGap.heightRequired));
      case AstronomyFailure<DailyAstronomyEvents>():
        return const BodyEvents(EventCell.missing(EventGap.unavailable), EventCell.missing(EventGap.unavailable));
    }
  }

  /// The one plain line under the cells, or null when every cell has a time.
  /// First the cells with no time, named in order in one phrase: "Moonset
  /// unavailable today", "Sunset and moonset unavailable on this date",
  /// "Moonrise and moonset not supported for this date". When all four share
  /// one cause they are the rise and set times: "Rise and set times
  /// unavailable today", "Rise and set times not supported for this date",
  /// "Rise and set times need a verified observer height". Then each body's
  /// confirmed answer. The parts share one pill, joined with a middle dot:
  /// "Sunset unavailable today · The Moon doesn't set today".
  static String? timesNote({required BodyEvents sun, required BodyEvents moon, required bool today}) =>
      eventsNote(<String, EventCell>{
        'Sunrise': sun.rise,
        'Sunset': sun.set,
        'Moonrise': moon.rise,
        'Moonset': moon.set,
      }, facts: <String?>[sun.fact, moon.fact], today: today);

  /// [timesNote] for any row of event [cells], named in order (an object's
  /// "Rise" and "Set"), then each confirmed [facts] answer, in one pill. When
  /// every cell shares one cause they are named together as [all].
  static String? eventsNote(Map<String, EventCell> cells,
      {List<String?> facts = const <String?>[], required bool today, String all = 'Rise and set times'}) {
    final List<String> names = <String>[
      for (final MapEntry<String, EventCell> c in cells.entries)
        if (c.value.gap != null) c.key,
    ];
    final Set<EventGap> gaps = <EventGap>{
      for (final EventCell c in cells.values)
        if (c.gap != null) c.gap!,
    };
    String? missing() {
      if (names.isEmpty) return null;
      final EventGap gap = gaps.length == 1 ? gaps.single : EventGap.unavailable;
      final bool every = names.length == cells.length;
      final List<String> words = <String>[names.first, for (final String n in names.skip(1)) n.toLowerCase()];
      final String events = every
          ? all
          : words.length == 1
              ? words.single
              : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
      return switch (gap) {
        EventGap.dateUnsupported => '$events not supported for this date',
        EventGap.heightRequired => '$events ${names.length == 1 ? 'needs' : 'need'} a verified observer height',
        EventGap.unavailable => '$events unavailable ${today ? 'today' : 'on this date'}',
      };
    }

    final List<String> parts = <String>[
      if (missing() case final String m) m,
      for (final String? f in facts)
        if (f != null) f,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The weather limitation in the cloud cell's words, from the eligibility
  /// limit and the envelope reason it preserved. The Atmospherics sheet uses
  /// the same words beside its weather readouts.
  static String weatherProblem(CurrentInput<Weather> input) {
    final InputLimitation? limitation = input.limits.isEmpty ? null : input.limits.first.limitation;
    final Object? error = input.error;
    if (limitation == InputLimitation.unsupported) return 'Weather unavailable';
    if (error is TimeoutFailure || input.reason == FailureReason.timeout) return 'Weather request timed out';
    if (limitation == InputLimitation.retrievalFailed || error is ServerFailure) return 'Weather service unavailable';
    if (limitation != null || error is CacheFailure) return 'Weather unavailable for this time';
    return 'Weather unavailable';
  }

  /// Dark hours and moon time over them (docs/astr_sky_synthesis.md, Moon time).
  static String _facts(NightFacts? v) {
    if (v == null) return 'Sky data is missing';
    if (!v.hasAstronomicalNight) return 'No astronomical night';
    final String hours =
        v.darkHours == 1 ? '1 dark hour' : '${v.darkHours} dark hours';
    return v.moonUpHours == 0
        ? '$hours, moon down'
        : '$hours, moon up for ${v.moonUpHours}';
  }
}

/// Why a rise or set cell has no time. The note under the cells words it.
enum EventGap {
  /// Indeterminate, failed, or a time the place's zone cannot give.
  unavailable,

  /// The date is outside the supported astronomy range (D-03).
  dateUnsupported,

  /// The result needs a verified observer height (D-10).
  heightRequired,
}

/// One rise or set cell's value and, when it has no time and no confirmed
/// answer, why.
class EventCell {
  const EventCell(this.value) : gap = null;

  /// A cell with no time: `--:--`, explained by the note under the cells.
  const EventCell.missing(EventGap this.gap) : value = const AstrTimeValue.none();

  final AstrTimeValue value;
  final EventGap? gap;
}

/// One body's rise and set cells and its confirmed answer in words.
class BodyEvents {
  const BodyEvents(this.rise, this.set, [this.fact]);

  final EventCell rise;
  final EventCell set;

  /// The confirmed answer that has no time, for the note under the cells:
  /// "The Moon doesn't set today", "The Sun stays up all day"; null for none.
  final String? fact;
}
