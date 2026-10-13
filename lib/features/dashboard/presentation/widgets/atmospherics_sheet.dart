import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../catalog/presentation/providers/visibility_graph_notifier.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../providers/darkness_provider.dart';
import '../providers/night_window_provider.dart';
import '../providers/prime_view_provider.dart';
import '../providers/weather_provider.dart';
import 'conditions_graph.dart';
import 'hourly_forecast_list.dart';

class AtmosphericsSheet extends ConsumerWidget {
  const AtmosphericsSheet({super.key});
  // graphs.mdx: the darkness bar maps 17 to 22 mag/arcsec².
  static const double _darkMin = 17;
  static const double _darkMax = 22;
  static const int _seeingMax = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Weather> weather = ref.watch(weatherProvider);
    final AsyncValue<DarknessState> darkness = ref.watch(darknessProvider);
    final AsyncValue<List<HourlyForecast>> hourly =
        ref.watch(hourlyForecastProvider);
    Map<String, DateTime?>? times(String id) {
      final CelestialObject? object =
          ref.watch(objectDetailNotifierProvider(id)).object;
      return object == null
          ? null
          : ref.watch(riseSetProvider(object)).valueOrNull;
    }

    final Map<String, DateTime?>? sun = times('sun');
    final Map<String, DateTime?>? moon = times('moon');
    String? local(DateTime? t) => t == null ? null : DateFormat.Hm().format(t);
    Widget graphStatus(AstrStatusKind kind, String title) => SizedBox(
        height: AstrGraph.height, child: AstrStatus(kind: kind, title: title));
    return AstrSheet(
      title: 'Atmospherics',
      subtitle: 'Current viewing conditions',
      onClose: () => Navigator.pop(context),
      closeIcon: Ionicons.close,
      trailing: <Widget>[
        AstrHitTarget(
            onPressed: () => ref.read(weatherProvider.notifier).refresh(),
            child: AstrGlassTile(
                icon: Ionicons.refresh,
                label: 'Refresh',
                size: AstrTileSize.sm,
                onPressed: () => ref.read(weatherProvider.notifier).refresh()))
      ],
      children: <Widget>[
        Column(spacing: AstrSpace.f13, children: <Widget>[
          const AstrLegend(items: <AstrLegendItem>[
            AstrLegendItem(label: 'CLOUD COVER', kind: AstrLegendKind.cloud),
            AstrLegendItem(label: 'MOON', kind: AstrLegendKind.moon),
            AstrLegendItem(label: 'PRIME VIEW', kind: AstrLegendKind.prime),
            AstrLegendItem(label: 'NOW', kind: AstrLegendKind.now)
          ]),
          ref.watch(nightWindowProvider).when(
              data: (ObservingNight night) => night is NightInterval
                  ? AstrGraphFrame(
                      child: ConditionsGraph(
                          startTime: night.start,
                          endTime: night.end,
                          moonRiseTime: moon?['rise'],
                          moonCurve: ref
                              .watch(visibilityGraphProvider('moon'))
                              .graphData
                              ?.objectCurve,
                          cloudCoverData: hourly.valueOrNull,
                          primeViewWindow:
                              ref.watch(primeViewProvider).valueOrNull))
                  : graphStatus(AstrStatusKind.empty,
                      const NoObservingNight().toString()),
              loading: () =>
                  graphStatus(AstrStatusKind.loading, 'Reading the night'),
              error: (_, __) =>
                  graphStatus(AstrStatusKind.error, 'Night unavailable')),
        ]),
        Column(spacing: AstrSpace.f8, children: <Widget>[
          const AstrSectionHeader('RISE AND SET'),
          Row(spacing: AstrSpace.f8, children: <Widget>[
            Expanded(
                child:
                    AstrTimeCell(label: 'SUNRISE', time: local(sun?['rise']))),
            Expanded(
                child: AstrTimeCell(label: 'SUNSET', time: local(sun?['set']))),
            Expanded(
                child: AstrTimeCell(
                    label: 'MOONRISE', time: local(moon?['rise']))),
            Expanded(
                child:
                    AstrTimeCell(label: 'MOONSET', time: local(moon?['set']))),
          ]),
        ]),
        weather.when(
            data: (Weather w) => AstrReadoutGrid(children: <Widget>[
                  AstrReadout(
                      label: 'SEEING',
                      value: w.seeingScore?.toString(),
                      detail: w.seeingLabel,
                      icon: Ionicons.eye_outline,
                      state: w.seeingScore == null
                          ? AstrDataState.unavailable
                          : AstrDataState.data,
                      meter: w.seeingScore == null
                          ? null
                          : (w.seeingScore! / _seeingMax).clamp(0, 1)),
                  darkness.when(
                      data: (DarknessState d) => AstrReadout(
                          label: 'DARKNESS',
                          value: d.mpsas.toStringAsFixed(1),
                          detail: d.label,
                          icon: Ionicons.moon_outline,
                          meter: ((d.mpsas - _darkMin) / (_darkMax - _darkMin))
                              .clamp(0, 1)),
                      loading: () => const AstrReadout(
                          label: 'DARKNESS', state: AstrDataState.loading),
                      error: (_, __) => const AstrReadout(
                          label: 'DARKNESS',
                          state: AstrDataState.unavailable,
                          detail: 'Zone unavailable')),
                  AstrReadout(
                      label: 'HUMIDITY',
                      value:
                          w.humidity == null ? null : '${w.humidity!.round()}%',
                      icon: Ionicons.water_outline,
                      state: w.humidity == null
                          ? AstrDataState.unavailable
                          : AstrDataState.data),
                  AstrReadout(
                      label: 'TEMP',
                      value: w.temperatureC == null
                          ? null
                          : '${w.temperatureC!.round()}°C',
                      icon: Ionicons.thermometer_outline,
                      state: w.temperatureC == null
                          ? AstrDataState.unavailable
                          : AstrDataState.data),
                ]),
            loading: () => const AstrReadoutGrid(children: <Widget>[
                  AstrReadout(label: 'SEEING', state: AstrDataState.loading),
                  AstrReadout(label: 'DARKNESS', state: AstrDataState.loading),
                  AstrReadout(label: 'HUMIDITY', state: AstrDataState.loading),
                  AstrReadout(label: 'TEMP', state: AstrDataState.loading)
                ]),
            error: (_, __) => const AstrStatus(
                kind: AstrStatusKind.error, title: 'Weather unavailable')),
        hourly.when(
            data: (List<HourlyForecast> data) =>
                HourlyForecastList(forecasts: data),
            loading: () => const AstrStatus(
                kind: AstrStatusKind.loading, title: 'Reading hourly forecast'),
            error: (_, __) => const AstrStatus(
                kind: AstrStatusKind.unavailable,
                title: 'Hourly forecast unavailable')),
      ],
    );
  }
}
