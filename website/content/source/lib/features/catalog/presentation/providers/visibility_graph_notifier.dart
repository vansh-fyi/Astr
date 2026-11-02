import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../../domain/services/i_visibility_service.dart';
import 'object_detail_notifier.dart';
import 'rise_set_provider.dart';
import 'visibility_service_provider.dart';

// An object's visibility graph depends on the observer: the place, the night
// and the object's position over it. It is keyed by the object plus those
// inputs. A new place or date is pending in the same frame with no points,
// a minute of the same night recalculates nothing, and a reply for a
// superseded key is rejected. The graph never waits for weather: the cloud
// layer is the widget's own optional input.

/// The graph's identity: the object, the place and the observing frame (which
/// fixes the night the graph spans).
final ProviderFamily<ObserverInputKey?, String> visibilityGraphInputKeyProvider =
    Provider.family<ObserverInputKey?, String>((Ref ref, String objectId) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'object-visibility-v1', instant: observingFrameDate(observer), identity: objectId);
});

/// The graph for the current key. The inputs are read once, before any await,
/// and the result is tagged with that key, so work for another place or night
/// can never be shown under the current one. A night that does not exist is a
/// confirmed no-night result, an object without a position is unsupported, and
/// any thrown or failed calculation is unavailable.
final FutureProviderFamily<CurrentInput<VisibilityGraphData>, String> visibilityGraphResultProvider =
    FutureProvider.family<CurrentInput<VisibilityGraphData>, String>((Ref ref, String objectId) async {
  final ObserverInputKey? key = ref.watch(visibilityGraphInputKeyProvider(objectId));
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<VisibilityGraphData>.pending(null);

  // Identity facts do not depend on the observer: wait for them, and rebuild
  // only when the object itself changes, not on every loading flag.
  final (CelestialObject? object, bool loading) =
      ref.watch(objectDetailNotifierProvider(objectId).select((ObjectDetailState s) => (s.object, s.isLoading)));
  if (object == null) {
    return loading
        ? CurrentInput<VisibilityGraphData>.pending(key)
        : CurrentInput<VisibilityGraphData>.failed(key, const ObjectInputMissing(), availability: Availability.unavailable);
  }
  if (object.ephemerisId == null && (object.ra == null || object.dec == null)) {
    return CurrentInput<VisibilityGraphData>.failed(key, ObjectInputUnsupported(object.name), availability: Availability.missingCoverage);
  }

  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  final IVisibilityService visibility = ref.watch(visibilityServiceProvider);
  try {
    final ObservingNight night = await ephemeris.getObservingNight(
      instant: observer.selectedDate,
      lat: observer.location.latitude,
      long: observer.location.longitude,
    );
    if (night is! NightInterval) {
      return CurrentInput<VisibilityGraphData>.failed(key, const NoObservingNight(), availability: Availability.confirmedAbsence);
    }
    final Either<Failure, VisibilityGraphData> result = await visibility.calculateVisibility(
      object: object,
      location: observer.location,
      startTime: night.start,
      endTime: night.end,
    );
    return result.fold(
      (Failure failure) => CurrentInput<VisibilityGraphData>.failed(key, failure, availability: Availability.unavailable),
      (VisibilityGraphData data) => CurrentInput<VisibilityGraphData>.ready(key, data, availability: Availability.available),
    );
  } on Object catch (error) {
    return CurrentInput<VisibilityGraphData>.failed(key, error, availability: Availability.unavailable);
  }
});

/// The keyed projection screens read: pending for any key but the current one.
final ProviderFamily<CurrentInput<VisibilityGraphData>, String> visibilityGraphStateProvider =
    Provider.family<CurrentInput<VisibilityGraphData>, String>((Ref ref, String objectId) =>
        settledForKey(ref.watch(visibilityGraphResultProvider(objectId)), ref.watch(visibilityGraphInputKeyProvider(objectId))));
