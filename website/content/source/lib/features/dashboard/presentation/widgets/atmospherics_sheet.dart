import 'dart:async';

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
import '../../../astronomy/domain/entities/observing_night.dart';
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
class AtmosphericsSheet extends ConsumerWidget {
  const AtmosphericsSheet({super.key});
  // graphs.mdx: the darkness bar maps 17 to 22 mag/arcsec².
  static const double _darkMin = 17;
  static const double _darkMax = 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObservingNight> night = ref.watch(observingNightStateProvider);
    final CurrentInput<NightMoon> moon = ref.watch(nightMoonStateProvider);
    final CurrentInput<PrimeViewWindow> prime = ref.watch(primeViewStateProvider);
    final CurrentInput<DayEvents> events = ref.watch(dayEventsStateProvider);
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<List<HourlyForecast>> hours = ref.watch(weatherHoursStateProvider);
    final CurrentInput<DarknessState> darkness = ref.watch(darknessStateProvider);
    void refresh() => unawaited(ref.read(weatherProvider.notifier).refresh());

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime? instant) {
      if (instant == null || observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    final AstrDataState timesState = events.isLoading
        ? AstrDataState.loading
        : events.hasValue
            ? AstrDataState.data
            : AstrDataState.unavailable;
    AstrTimeCell time(String label, DateTime? Function(DayEvents) pick) => AstrTimeCell(
        label: label, state: timesState, time: events.value == null ? null : local(pick(events.value!)));

    Widget graphStatus(AstrStatusKind kind, String title) =>
        SizedBox(height: AstrGraph.height, child: AstrStatus(kind: kind, title: title));
    final ObservingNight? nightValue = night.value;
    final Widget graph = night.isLoading
        ? graphStatus(AstrStatusKind.loading, 'Reading the night')
        : nightValue == null
            ? graphStatus(AstrStatusKind.error, 'Night unavailable')
            : nightValue is NightInterval
                ? AstrGraphFrame(
                    child: ConditionsGraph(
                        location: observer?.location,
                        startTime: nightValue.start,
                        endTime: nightValue.end,
                        moonRiseTime: moon.value?.rise,
                        moonCurve: moon.value?.curve,
                        cloudCoverData: hours.value,
                        primeViewWindow: prime.value))
                : graphStatus(AstrStatusKind.empty, const NoObservingNight().toString());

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
        ]),
        Row(spacing: AstrSpace.f8, children: <Widget>[
          Expanded(child: time('SUNRISE', (DayEvents e) => e.sunrise)),
          Expanded(child: time('SUNSET', (DayEvents e) => e.sunset)),
          Expanded(child: time('MOONRISE', (DayEvents e) => e.moonrise)),
          Expanded(child: time('MOONSET', (DayEvents e) => e.moonset)),
        ]),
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
              night: nightValue is NightInterval ? nightValue : null)
        else
          const AstrStatus(kind: AstrStatusKind.unavailable, title: 'Hourly forecast unavailable'),
      ],
    );
  }
}
