import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/time_range.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../../domain/services/i_visibility_service.dart';
import '../../data/services/satellite_observing.dart';
import 'catalogue_recents_provider.dart';
import 'object_detail_notifier.dart';
import 'rise_set_provider.dart';
import 'satellite_detail_position_provider.dart';
import 'visibility_service_provider.dart';

final ProviderFamily<ObserverInputKey?, String>
    visibilityGraphInputKeyProvider =
    Provider.family<ObserverInputKey?, String>((Ref ref, String objectId) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  return ObserverInputKey.fromAstronomySite(
    site,
    model: 'object-visibility-v2',
    effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
    instant: observingFrameDate(observer),
    identity: '${site.timeZoneId}|$objectId',
  );
});

/// The qualified night and object curve are the only required graph inputs.
final FutureProviderFamily<CurrentInput<VisibilityGraphData>, String>
    visibilityGraphResultProvider =
    FutureProvider.family<CurrentInput<VisibilityGraphData>, String>(
        (Ref ref, String objectId) async {
  final ObserverInputKey? key =
      ref.watch(visibilityGraphInputKeyProvider(objectId));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || site == null) {
    return const CurrentInput<VisibilityGraphData>.pending(null);
  }
  // A plot kept in memory for a past screen belongs to the object's Recents
  // slot: evicting the object drops it, and a plot that finishes after the
  // eviction or a reopen under a new token is never kept.
  invalidateWhenEvicted(ref, objectId);
  final OwnershipGuard ownership = captureOwnership(ref, objectId);

  final (CelestialObject? object, bool loading) = ref.watch(
    objectDetailNotifierProvider(objectId)
        .select((ObjectDetailState state) => (state.object, state.isLoading)),
  );
  if (object == null) {
    return loading
        ? CurrentInput<VisibilityGraphData>.pending(key)
        : CurrentInput<VisibilityGraphData>.failed(
            key, const ObjectInputMissing(),
            availability: Availability.unavailable);
  }
  if (object.ephemerisId == null && (object.ra == null || object.dec == null)) {
    return CurrentInput<VisibilityGraphData>.failed(
        key, ObjectInputUnsupported(object.name),
        availability: Availability.missingCoverage);
  }

  final IQualifiedObservingEphemeris ephemeris =
      ref.watch(qualifiedObservingEphemerisProvider);
  final IVisibilityService visibility = ref.watch(visibilityServiceProvider);
  final DateTime frameDate = key.instant!;
  try {
    final AstronomyOutcome<ObservingNight> outcome =
        await ephemeris.observingNightForSite(civilDate: frameDate, site: site);
    if (outcome is! AstronomyComputed<ObservingNight>) {
      return _plotFailure(key, outcome);
    }
    final ObservingNight night = outcome.value;
    final (DateTime start, DateTime end) =
        ObservingNight.frame(tz.getLocation(site.timeZoneId), frameDate);
    if (outcome.provenance.site != site ||
        !night.frameStart.isAtSameMomentAs(start) ||
        !night.frameEnd.isAtSameMomentAs(end)) {
      throw StateError(
          'Observing night does not match the selected site and frame.');
    }
    if (night is! NightInterval) {
      return CurrentInput<VisibilityGraphData>.failed(
          key, const NoObservingNight(),
          availability: Availability.confirmedAbsence);
    }
    if (night.start.isBefore(start) ||
        night.end.isAfter(end) ||
        !night.start.isBefore(night.end)) {
      throw StateError('Observing night has invalid endpoints.');
    }
    final AstronomyOutcome<List<GraphPoint>> curve = await visibility
        .calculateVisibility(object: object, site: site, night: night);
    if (curve is! AstronomyComputed<List<GraphPoint>>) {
      return _plotFailure(key, curve);
    }
    if (!ownership.stillCurrent) {
      return CurrentInput<VisibilityGraphData>.pending(key);
    }
    return CurrentInput<VisibilityGraphData>.ready(
        key,
        VisibilityGraphData(
          night: night,
          objectCurve: curve.value,
          moonCurve: const <GraphPoint>[],
          optimalWindows: const <TimeRange>[],
        ),
        availability: Availability.available);
  } on Object catch (error) {
    return _plotFailure(
        key,
        AstronomyFailure<VisibilityGraphData>(AstronomyFailureKind.calculation,
            recoverable: false, cause: error));
  }
});

CurrentInput<VisibilityGraphData> _plotFailure<T>(
        ObserverInputKey key, AstronomyOutcome<T> outcome) =>
    CurrentInput<VisibilityGraphData>.failed(
        key, astronomyFailureOf(outcome, message: 'Visibility unavailable'),
        availability: availabilityOf(outcome));

typedef _LayerInput = ({
  AstronomyObserverSite site,
  DateTime start,
  DateTime end
});
typedef _EventInput = ({
  _LayerInput interval,
  CelestialBody body,
  DateTime instant
});

final AutoDisposeFutureProviderFamily<AstronomyOutcome<List<GraphPoint>>,
        _LayerInput> _moonCurveProvider =
    FutureProvider.autoDispose
        .family<AstronomyOutcome<List<GraphPoint>>, _LayerInput>(
  (Ref ref, _LayerInput input) =>
      ref.watch(visibilityServiceProvider).moonCurve(
            site: input.site,
            start: input.start,
            end: input.end,
          ),
);

final AutoDisposeFutureProviderFamily<VisibilityEventLayer, _EventInput>
    _crossingsProvider =
    FutureProvider.autoDispose.family<VisibilityEventLayer, _EventInput>(
  (Ref ref, _EventInput input) =>
      ref.watch(visibilityServiceProvider).certifiedEvents(
            body: input.body,
            instant: input.instant,
            site: input.interval.site,
            start: input.interval.start,
            end: input.interval.end,
          ),
);

/// Optional layers join the current plot independently. Each civil day can
/// contribute its certified crossings even while the other one is pending.
final AutoDisposeProviderFamily<CurrentInput<VisibilityGraphData>, String>
    visibilityGraphStateProvider =
    Provider.autoDispose.family<CurrentInput<VisibilityGraphData>, String>(
  (Ref ref, String objectId) {
    final CurrentInput<VisibilityGraphData> requiredPlot = settledForKey(
      ref.watch(visibilityGraphResultProvider(objectId)),
      ref.watch(visibilityGraphInputKeyProvider(objectId)),
    );
    final VisibilityGraphData? plot = requiredPlot.value;
    final NightInterval? night = plot?.night;
    if (plot == null || night == null || plot.objectCurve.isEmpty) {
      return requiredPlot;
    }
    final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
    if (site == null) return requiredPlot;
    return CurrentInput<VisibilityGraphData>.ready(
        requiredPlot.key, _withNightLayers(ref, plot, night, site),
        availability: requiredPlot.availability);
  },
);

VisibilityGraphData _withNightLayers(Ref ref, VisibilityGraphData plot, NightInterval night,
    AstronomyObserverSite site, {bool satellite = false}) {
    final _LayerInput interval =
        (site: site, start: night.start.toUtc(), end: night.end.toUtc());
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    final tz.TZDateTime start = tz.TZDateTime.from(interval.start, zone);
    final tz.TZDateTime end = tz.TZDateTime.from(interval.end, zone);
    final List<DateTime> days = <DateTime>[
      start,
      if (start.day != end.day) end
    ];

    // A loading day is left out; an errored day keeps a failed outcome, so
    // the graph can name it instead of dropping it (WR-01).
    List<VisibilityEventLayer> events(CelestialBody body) =>
        List<VisibilityEventLayer>.unmodifiable(<VisibilityEventLayer>[
          for (final DateTime day in days)
            if (_settledDay(
                    day,
                    ref.watch(_crossingsProvider(
                        (interval: interval, body: body, instant: day))))
                case final VisibilityEventLayer layer)
              layer,
        ]);

    // A Retry reloads the curve with its previous value still attached: it
    // is loading until the answer, so neither the old outcome nor its pill
    // shows meanwhile.
    final AsyncValue<AstronomyOutcome<List<GraphPoint>>> moon =
        ref.watch(_moonCurveProvider(interval));
    final AstronomyOutcome<List<GraphPoint>>? moonLayer = moon.isLoading
        ? null
        : moon.hasError
            ? AstronomyFailure<List<GraphPoint>>(
                AstronomyFailureKind.calculation,
                recoverable: false,
                cause: moon.error)
            : moon.valueOrNull;

    return plot.withLayers(
          moonLayer: moonLayer,
          sunDays: events(CelestialBody.sun),
          moonDays: events(CelestialBody.moon),
          includeOptimalWindows: !satellite,
        );
}

typedef _SatelliteNight = ({AstronomyObserverSite site, DateTime date, SatelliteElements? orbit});

final _satelliteNightPlotProvider = FutureProvider.autoDispose.family<VisibilityGraphData?, _SatelliteNight>(
    (Ref ref, _SatelliteNight input) async {
  final AstronomyOutcome<ObservingNight> result = await ref.watch(qualifiedObservingEphemerisProvider)
      .observingNightForSite(civilDate: input.date, site: input.site);
  if (result case AstronomyComputed<ObservingNight>(value: final NightInterval night)
      when result.provenance.site == input.site) {
    final SatelliteElements? orbit = input.orbit;
    final List<GraphPoint> points = orbit == null ? const <GraphPoint>[] : await compute(
        _satelliteNightCurve, (orbit: orbit, site: input.site, start: night.start.toUtc(), end: night.end.toUtc()));
    return VisibilityGraphData(night: night, objectCurve: points, moonCurve: const <GraphPoint>[],
        optimalWindows: const <TimeRange>[]);
  }
  return null;
});

List<GraphPoint> _satelliteNightCurve(({SatelliteElements orbit, AstronomyObserverSite site, DateTime start, DateTime end}) input) {
  final SatelliteLook? Function(DateTime)? sample = SatelliteObserving().provisionalPosition(
      input.site, input.orbit.epoch, input.orbit.elements);
  if (sample == null) return const <GraphPoint>[];
  const Duration step = Duration(seconds: 30);
  final List<GraphPoint> points = <GraphPoint>[];
  for (DateTime utc = input.start; utc.isBefore(input.end); utc = utc.add(step)) {
    final SatelliteLook? look = sample(utc);
    // Keep coverage gaps so the plot never joins two separate valid intervals.
    points.add(GraphPoint(time: utc, value: look?.altitude ?? double.nan));
  }
  points.add(GraphPoint(time: input.end, value: sample(input.end)?.altitude ?? double.nan));
  return points;
}

final satelliteVisibilityGraphStateProvider = Provider.autoDispose.family<CurrentInput<VisibilityGraphData>, SatelliteElements?>(
    (Ref ref, SatelliteElements? orbit) {
  final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
  final AstronomyObserverSite? site = ref.watch(satelliteDetailSiteProvider);
  if (observer == null || site == null) return const CurrentInput<VisibilityGraphData>.pending(null);
  final DateTime date = observingFrameDate(observer);
  final ObserverInputKey key = ObserverInputKey.fromAstronomySite(site,
      model: 'satellite-visibility', effectiveHeight: site.verifiedHeight,
      instant: date, identity: '${site.timeZoneId}|${orbit?.epoch}|${orbit?.elements.hashCode}');
  final AsyncValue<VisibilityGraphData?> status = ref.watch(_satelliteNightPlotProvider((site: site, date: date, orbit: orbit)));
  final VisibilityGraphData? plot = status.valueOrNull;
  if (status.isLoading) return CurrentInput<VisibilityGraphData>.pending(key);
  if (plot == null || plot.night == null) {
    return CurrentInput<VisibilityGraphData>.failed(key, const NoObservingNight(), availability: Availability.unavailable);
  }
  return CurrentInput<VisibilityGraphData>.ready(key, _withNightLayers(ref, plot, plot.night!, site, satellite: true),
      availability: Availability.available);
});

VisibilityEventLayer? _settledDay(
    DateTime day, AsyncValue<VisibilityEventLayer> layer) {
  if (layer.isLoading) return null;
  if (layer.hasError) {
    return VisibilityEventLayer(
        day,
        AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation,
            recoverable: false, cause: layer.error));
  }
  return layer.valueOrNull;
}

/// Runs the plotted night's Moon curve again, for a recoverable failure.
/// The object curve, the cloud and the certified markers stay. A press while
/// it reloads does nothing.
void retryVisibilityMoonCurve(WidgetRef ref, String objectId) {
  final NightInterval? night =
      ref.read(visibilityGraphStateProvider(objectId)).value?.night;
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (night == null || site == null) return;
  final _LayerInput interval =
      (site: site, start: night.start.toUtc(), end: night.end.toUtc());
  if (ref.read(_moonCurveProvider(interval)).isLoading) return;
  ref.invalidate(_moonCurveProvider(interval));
}
