import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/prime_view_calculator.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../providers/darkness_provider.dart';
import '../providers/home_facts_provider.dart';
import '../providers/prime_view_provider.dart';
import '../providers/visibility_provider.dart';
import '../providers/weather_provider.dart';
import 'conditions_card.dart';
import 'conditions_graph.dart';
import 'hourly_forecast_list.dart';

/// The Atmospherics sheet: the night graph, the day's rise and set times, the
/// hour's readouts and the weather hours, on the shared sheet chrome.
///
/// Each region follows its own keyed input, the same ones Home's cards read
/// (docs/runtime-contracts.md, "Current input"), so while the sheet is open a
/// new place or date replaces only what depends on it, in the same frame, and
/// a late reply for the previous selection is never shown. The astronomy
/// never waits for weather: a weather outage keeps the events, the night's
/// Moon curve and the darkness, and explains itself beside the readouts with
/// Retry when Retry can help.
///
/// The graph's required plot is the typed observing night: while it loads,
/// when there is no night (polar day), for a date outside the supported range,
/// for a verified-height requirement and for a failure, its frame holds one
/// local status, with Retry only for a recoverable failure. On a night, the
/// Moon's geometric curve and its certified rises are separate layers: a
/// pending, unsupported or indeterminate rise is left out and the curve, the
/// axes, the cloud and the times stay (D-04, D-07). A missing curve is named
/// in one pill under the graph. The four rise and set cells are the typed day
/// in the shared [AstrEventTimes], with Home's conditions card's words.
class AtmosphericsSheet extends ConsumerWidget {
  const AtmosphericsSheet({super.key});
  // graphs.mdx: the darkness bar maps 17 to 22 mag/arcsec².
  static const double _darkMin = 17;
  static const double _darkMax = 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<AstronomyOutcome<ObservingNight>> night = ref.watch(nightPlotStateProvider);
    final CurrentInput<AstronomyOutcome<AstronomyTrajectory>> moon = ref.watch(nightPlotMoonStateProvider);
    final CurrentInput<List<DateTime>> rises = ref.watch(nightPlotMoonRisesStateProvider);
    final CurrentInput<PrimeViewWindow> prime = ref.watch(primeViewStateProvider);
    final CurrentInput<DayEventSlots> events = ref.watch(dayEventSlotsStateProvider);
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<List<HourlyForecast>> hours = ref.watch(weatherHoursStateProvider);
    final CurrentInput<DarknessState> darkness = ref.watch(darknessStateProvider);
    void refresh() => unawaited(ref.read(weatherProvider.notifier).refresh());

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime instant) {
      if (observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    // The typed day through the conditions card's helpers, so the sheet and
    // the card show the same cells and the same note for the same key.
    final DayEventSlots? slots = events.value;
    final bool today = observer != null && observerIsToday(observer, ref.watch(observerClockProvider)());
    final bool timesRetryable = ConditionsCard.timesRetryable(slots);
    const BodyEvents failedDay =
        BodyEvents(EventCell.missing(EventGap.unavailable), EventCell.missing(EventGap.unavailable));
    BodyEvents? body(AstronomyOutcome<DailyAstronomyEvents>? outcome, String name) => outcome == null
        ? (events.isLoading ? null : failedDay)
        : ConditionsCard.eventCells(outcome, body: name, today: today, local: local);
    final BodyEvents? sun = body(slots?.sun, 'Sun');
    final BodyEvents? moonDay = body(slots?.moon, 'Moon');

    // The graph's frame keeps the plot's height; a status in it grows with
    // the text scale so its words stay readable at 200%.
    final NightInterval? interval = nightPlotInterval(night);
    final AstrStatus? status = nightStatus(night,
        onRetry: () => retryNight(ref), retrying: ref.watch(nightPlotResultProvider).isLoading);
    final AstronomyOutcome<AstronomyTrajectory>? curve = moon.value;
    // A night without an interval always has a status.
    final Widget graph = interval == null
        ? AstrGraphFrame(
            height: math.max(AstrGraph.height, MediaQuery.textScalerOf(context).scale(AstrGraph.height)),
            child: status!)
        : AstrGraphFrame(
            child: ConditionsGraph(
                location: observer?.location,
                startTime: interval.start,
                endTime: interval.end,
                moonRises: rises.value ?? const <DateTime>[],
                moonCurve: switch (curve) {
                  AstronomyComputed<AstronomyTrajectory>(:final AstronomyTrajectory value) => <GraphPoint>[
                      for (final AstronomyAltitudeSample p in value.samples)
                        GraphPoint(time: p.utc, value: p.altitudeDegrees)
                    ],
                  _ => null,
                },
                cloudCoverData: hours.value,
                primeViewWindow: prime.value));
    final String? curveNote = interval == null ? null : moonCurveNote(moon);
    final bool curveRetryable = curve is AstronomyFailure<AstronomyTrajectory> && curve.recoverable;

    // The hour's weather readouts: loading for a new key, unavailable when
    // the weather cannot support the hour. Darkness is its own input.
    final AstrDataState weatherState = weather.isLoading
        ? AstrDataState.loading
        : weather.hasValue
            ? AstrDataState.data
            : AstrDataState.unavailable;
    final Weather? w = weather.value;
    AstrReadout weatherReadout(String label, String? value, IconData icon, {String? detail, double? meter}) =>
        AstrReadout(
            label: label,
            value: value,
            detail: detail,
            icon: icon,
            meter: meter,
            state: weatherState == AstrDataState.data && value == null ? AstrDataState.unavailable : weatherState);
    final DarknessState? dark = darkness.value;
    final AstrReadout darknessReadout = darkness.isLoading
        ? const AstrReadout(label: 'DARKNESS', state: AstrDataState.loading)
        : dark == null
            ? AstrReadout(
                label: 'DARKNESS',
                state: AstrDataState.unavailable,
                detail: darkness.limits.isNotEmpty ? 'Zone unavailable' : 'Moon position unavailable')
            : AstrReadout(
                label: 'DARKNESS',
                value: dark.mpsas.toStringAsFixed(1),
                detail: dark.label,
                icon: Ionicons.moon_outline,
                meter: ((dark.mpsas - _darkMin) / (_darkMax - _darkMin)).clamp(0, 1));

    // The zone of this place, as Home's visibility card words it: the Astr zone
    // in a badge, the sky label, the sky brightness and the rating bars.
    final VisibilityState zone = ref.watch(visibilityProvider);
    final GeoLocation? place = observer?.location;
    final ZoneGuidance? guidance = place == null ? null : zone.guidanceFor(place);
    final AstrReadout visibilityReadout = guidance == null || guidance.pending
        ? const AstrReadout(label: 'VISIBILITY', state: AstrDataState.loading)
        : guidance.usable
            ? AstrReadout(
                label: 'VISIBILITY',
                badge: 'Zone ${zone.lightPollution.visibilityIndex}',
                value: AstrVisibilityCard.skyLabel(zone.lightPollution.visibilityIndex),
                detail: '${zone.lightPollution.mpsas.toStringAsFixed(2)} MPSAS',
                bars: AstrVisibilityCard.activeBars(zone.lightPollution.visibilityIndex))
            : const AstrReadout(label: 'VISIBILITY', state: AstrDataState.unavailable, detail: 'No zone data');

    return AstrSheet(
      title: 'Atmospherics',
      subtitle: 'Current viewing conditions',
      onClose: () => Navigator.pop(context),
      closeIcon: Ionicons.close,
      trailing: <Widget>[
        AstrGlassTile(
            icon: Ionicons.refresh,
            label: 'Refresh',
            tone: AstrTone.spaceGrey,
            size: AstrTileSize.sm,
            onPressed: refresh)
      ],
      children: <Widget>[
        Column(spacing: AstrSpace.f13, children: <Widget>[
          const AstrLegend(items: <AstrLegendItem>[
            AstrLegendItem(label: 'CLOUD COVER', kind: AstrLegendKind.cloud),
            AstrLegendItem(label: 'MOON', kind: AstrLegendKind.moon),
            AstrLegendItem(label: 'PRIME VIEW', kind: AstrLegendKind.prime),
            AstrLegendItem(label: 'NOW', kind: AstrLegendKind.now)
          ]),
          graph,
          // A missing Moon curve on a valid night: one plain pill under the
          // graph, with Retry beside it only when a new attempt can help.
          if (curveNote != null)
            Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AstrSpace.f13,
                runSpacing: AstrSpace.f13,
                children: <Widget>[
                  AstrPill(curveNote, quiet: true, info: true),
                  if (curveRetryable)
                    AstrBusyAction(
                        label: 'Retry',
                        busy: ref.watch(nightPlotMoonResultProvider).isLoading,
                        onPressed: () => retryMoonCurve(ref)),
                ]),
        ]),
        AstrEventTimes(
          state: sun == null || moonDay == null ? AstrDataState.loading : AstrDataState.data,
          sunrise: sun?.rise.value,
          sunset: sun?.set.value,
          moonrise: moonDay?.rise.value,
          moonset: moonDay?.set.value,
          note: sun == null || moonDay == null ? null : ConditionsCard.timesNote(sun: sun, moon: moonDay, today: today),
          onRetry: timesRetryable ? () => ConditionsCard.retryTimes(ref) : null,
          retryBusy: timesRetryable && ref.watch(dayEventSlotsResultProvider).isLoading,
        ),
        AstrReadoutGrid(children: <Widget>[
          visibilityReadout,
          darknessReadout,
          weatherReadout('HUMIDITY', w?.humidity == null ? null : '${w!.humidity!.round()}%', Ionicons.water_outline),
          weatherReadout(
              'TEMP', w?.temperatureC == null ? null : '${w!.temperatureC!.round()}°C', Ionicons.thermometer_outline),
        ]),
        if (weather.hasError)
          AstrStatus(
              kind: AstrStatusKind.unavailable,
              title: ConditionsCard.weatherProblem(weather),
              // Unsupported coverage is not a transient outage: no futile Retry.
              actionLabel: weather.retryable ? 'Retry' : null,
              onAction: weather.retryable ? refresh : null),
        if (hours.isLoading)
          const AstrStatus(kind: AstrStatusKind.loading, title: 'Reading hourly forecast')
        else if (hours.value != null)
          HourlyForecastList(
              forecasts: hours.value!,
              location: observer?.location,
              from: observer?.selectedDate,
              night: interval)
        else
          const AstrStatus(kind: AstrStatusKind.unavailable, title: 'Hourly forecast unavailable'),
      ],
    );
  }

  /// The graph's local status for its required plot, or null when the night
  /// has an interval to plot. Loading while this key's night is calculated;
  /// no night (polar day) as an empty state with its reason; a date outside
  /// the supported range and a verified-height requirement as unavailable,
  /// with no Retry; a failure as an error, with Retry only when a new attempt
  /// can help (a kernel that could not be read). While a Retry runs the status
  /// and its words stay, and the action is disabled and in progress.
  static AstrStatus? nightStatus(CurrentInput<AstronomyOutcome<ObservingNight>> night,
      {VoidCallback? onRetry, bool retrying = false}) {
    if (night.isLoading) return const AstrStatus(kind: AstrStatusKind.loading, title: 'Reading the night');
    final AstronomyOutcome<ObservingNight>? outcome = night.value;
    return switch (outcome) {
      AstronomyComputed<ObservingNight>(value: NightInterval()) => null,
      AstronomyComputed<ObservingNight>() => const AstrStatus(
          kind: AstrStatusKind.empty,
          title: 'No night on this date',
          detail: 'The Sun does not set here on this date, so there is no night to plot.'),
      AstronomyDateUnsupported<ObservingNight>() =>
        const AstrStatus(kind: AstrStatusKind.unavailable, title: 'Date not supported'),
      AstronomyVerifiedHeightRequired<ObservingNight>() =>
        const AstrStatus(kind: AstrStatusKind.unavailable, title: 'Verified observer height required'),
      AstronomyFailure<ObservingNight>(:final bool recoverable) => AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Night unavailable',
          detail: 'The graph could not be calculated for this place and night.',
          actionLabel: recoverable && onRetry != null ? 'Retry' : null,
          onAction: recoverable ? onRetry : null,
          actionBusy: retrying),
      null => const AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Night unavailable',
          detail: 'The graph could not be calculated for this place and night.'),
    };
  }

  /// One local Retry for the night: the same key's night runs again, and the
  /// Moon's curve and rises with it. A press while it reloads does nothing.
  static void retryNight(WidgetRef ref) {
    if (ref.read(nightPlotResultProvider).isLoading) return;
    ref.invalidate(nightPlotResultProvider);
  }

  /// The words under the graph when the night has an interval but the Moon's
  /// curve is missing; null while it loads or when it is drawn.
  static String? moonCurveNote(CurrentInput<AstronomyOutcome<AstronomyTrajectory>> curve) =>
      curve.isLoading
          ? null
          : switch (curve.value) {
              AstronomyComputed<AstronomyTrajectory>() => null,
              AstronomyDateUnsupported<AstronomyTrajectory>() => 'Moon altitude not supported for this date',
              AstronomyVerifiedHeightRequired<AstronomyTrajectory>() => 'Moon altitude needs a verified observer height',
              _ => 'Moon altitude unavailable',
            };

  /// One local Retry for the Moon's curve alone, for a recoverable failure.
  static void retryMoonCurve(WidgetRef ref) {
    if (ref.read(nightPlotMoonResultProvider).isLoading) return;
    ref.invalidate(nightPlotMoonResultProvider);
  }
}
