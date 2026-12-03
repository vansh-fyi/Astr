import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/astronomy/domain/entities/astronomy_observer_site.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../../features/context/presentation/providers/astr_context_provider.dart';

typedef AstronomySiteCoordinates = ({double latitude, double longitude});

/// Supplies source-verified WGS84 height for exactly these coordinates.
/// Current location and weather sources do not provide a verified datum.
final ProviderFamily<VerifiedEllipsoidalHeight?, AstronomySiteCoordinates> verifiedAstronomyHeightProvider =
    Provider.family<VerifiedEllipsoidalHeight?, AstronomySiteCoordinates>((Ref ref, AstronomySiteCoordinates site) => null);

/// The selected site can resolve before observing-night or weather results.
final Provider<AstronomyObserverSite?> astronomyObserverSiteProvider = Provider<AstronomyObserverSite?>((Ref ref) {
  final AstrContext? context = ref.watch(astrContextProvider).asData?.value;
  if (context == null) return null;
  final AstronomySiteCoordinates coordinates = (
    latitude: context.location.latitude,
    longitude: context.location.longitude,
  );
  return AstronomyObserverSite(
    latitudeDegrees: coordinates.latitude,
    longitudeDegrees: coordinates.longitude,
    timeZoneId: context.timezone,
    verifiedHeight: ref.watch(verifiedAstronomyHeightProvider(coordinates)),
  );
});
