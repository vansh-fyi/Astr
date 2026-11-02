import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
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
class ConditionsCard extends ConsumerWidget {
  const ConditionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<NightFacts> facts = ref.watch(nightFactsStateProvider);
    final CurrentInput<DayEvents> events = ref.watch(dayEventsStateProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;

    final String title = observer == null || observer.isCurrentTime
        ? 'Tonight'
        : 'Selected night';

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime? instant) {
      if (instant == null || observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    final DayEvents? times = events.value;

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
      timesState: events.isLoading
          ? AstrDataState.loading
          : times == null
              ? AstrDataState.unavailable
              : AstrDataState.data,
      sunrise: local(times?.sunrise),
      sunset: local(times?.sunset),
      moonrise: local(times?.moonrise),
      moonset: local(times?.moonset),
      onExplore: () => showAstrSheet<void>(
          context: context, builder: (_) => const AtmosphericsSheet()),
    );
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
