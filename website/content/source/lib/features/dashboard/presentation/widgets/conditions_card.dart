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
import '../providers/home_facts_provider.dart';
import '../providers/weather_provider.dart';
import 'atmospherics_sheet.dart';

/// Home's conditions card: maps the night's facts, weather and rise/set times
/// to the documented [AstrConditionsCard]. The verdict itself is the hero's;
/// the card states the dark hours and moon time, or why they are missing.
///
/// Each region follows its own keyed input, so a new place or date replaces
/// only what depends on it, in the same frame: the facts and times are
/// astronomy and never wait for weather; the cloud cell is the hour's weather.
/// The times are the typed daily events (D-01 to D-03, D-10): each cell is a
/// certified time, a confirmed answer, or why that event is unavailable, and
/// a known time stays beside an absent, pending or unavailable sibling.
class ConditionsCard extends ConsumerWidget {
  const ConditionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<NightFacts> facts = ref.watch(nightFactsStateProvider);
    final CurrentInput<DayEventSlots> events = ref.watch(dayEventSlotsStateProvider);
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
    final bool today = observer != null && observerIsToday(observer, clock());
    final (AstrTimeValue, AstrTimeValue)? sun = slots == null ? null : eventCells(slots.sun, today: today, local: local);
    final (AstrTimeValue, AstrTimeValue)? moon =
        slots == null ? null : eventCells(slots.moon, today: today, local: local);
    final (String, AstrStatusKind)? status = events.isLoading
        ? null
        : slots == null
            ? ('Rise and set unavailable', AstrStatusKind.error)
            : timesStatus(slots);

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
      timesState: events.isLoading ? AstrDataState.loading : AstrDataState.data,
      sunrise: sun?.$1,
      sunset: sun?.$2,
      moonrise: moon?.$1,
      moonset: moon?.$2,
      timesStatus: status?.$1,
      timesStatusKind: status?.$2 ?? AstrStatusKind.unavailable,
      onExplore: () => showAstrSheet<void>(
          context: context, builder: (_) => const AtmosphericsSheet()),
    );
  }

  /// The rise and set cells for one body's typed day, in the Copywriting
  /// Contract's words. A certified crossing is its local time (two crossings
  /// of one kind are both listed). Confirmed absence names the date: today
  /// only when the place's own civil date is today. A confirmed whole civil
  /// day above or below the standard horizon fills both cells. An
  /// indeterminate slot is that event's Unavailable, never an absence. An
  /// unsupported date, a required height or a failure has no time at all.
  static (AstrTimeValue, AstrTimeValue) eventCells(AstronomyOutcome<DailyAstronomyEvents> outcome,
      {required bool today, required String? Function(DateTime) local}) {
    switch (outcome) {
      case AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value):
        final AstronomyHorizonState? whole = value.isComplete ? value.wholeDayState : null;
        if (whole != null) {
          final AstrTimeValue note = AstrTimeValue.note(
              whole == AstronomyHorizonState.alwaysAbove ? 'Stays above the horizon' : 'Stays below the horizon');
          return (note, note);
        }
        AstrTimeValue times(List<AstronomyCrossing> crossings) {
          final List<String?> text = <String?>[for (final AstronomyCrossing c in crossings) local(c.utc)];
          return text.isEmpty || text.contains(null)
              ? const AstrTimeValue.unavailable()
              : AstrTimeValue.time(text.join(', '));
        }
        AstrTimeValue slot(AstronomyEventSlot slot, String event) => switch (slot) {
              AstronomyEventCrossings(:final List<AstronomyCrossing> crossings) => times(crossings),
              AstronomyEventAbsent() => AstrTimeValue.note(today ? 'No $event today' : 'No $event on this date'),
              AstronomyEventIndeterminate() => const AstrTimeValue.unavailable(),
            };
        return (slot(value.rise, 'rise'), slot(value.set, 'set'));
      case AstronomyDateUnsupported<DailyAstronomyEvents>():
        const AstrTimeValue unsupported = AstrTimeValue.unavailable('Date not supported');
        return (unsupported, unsupported);
      case AstronomyVerifiedHeightRequired<DailyAstronomyEvents>():
        const AstrTimeValue height = AstrTimeValue.unavailable('Verified observer height required');
        return (height, height);
      case AstronomyFailure<DailyAstronomyEvents>():
        return (const AstrTimeValue.unavailable(), const AstrTimeValue.unavailable());
    }
  }

  /// One status for the whole times region when neither body has anything
  /// to show and both share the same cause; otherwise null, and each cell
  /// says its own outcome.
  static (String, AstrStatusKind)? timesStatus(DayEventSlots slots) {
    final List<AstronomyOutcome<DailyAstronomyEvents>> both = <AstronomyOutcome<DailyAstronomyEvents>>[
      slots.sun,
      slots.moon,
    ];
    if (both.every((AstronomyOutcome<DailyAstronomyEvents> o) => o is AstronomyFailure<DailyAstronomyEvents>)) {
      return ('Rise and set unavailable', AstrStatusKind.error);
    }
    if (both.every((AstronomyOutcome<DailyAstronomyEvents> o) => o is AstronomyDateUnsupported<DailyAstronomyEvents>)) {
      return ('Date not supported', AstrStatusKind.unavailable);
    }
    if (both.every(
        (AstronomyOutcome<DailyAstronomyEvents> o) => o is AstronomyVerifiedHeightRequired<DailyAstronomyEvents>)) {
      return ('Verified observer height required', AstrStatusKind.unavailable);
    }
    return null;
  }

  /// The weather limitation in the cloud cell's words, from the eligibility
  /// limit and the envelope reason it preserved. The Atmospherics sheet uses
  /// the same words beside its weather readouts.
  static String weatherProblem(CurrentInput<Weather> input) {
    final InputLimitation? limitation = input.limits.isEmpty ? null : input.limits.first.limitation;
    final Object? error = input.error;
    if (limitation == InputLimitation.unsupported) return 'Weather unavailable for this place/time';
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
