import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../../../data_layer/models/zone_data.dart';
import '../../../data_layer/repositories/cached_zone_repository.dart';
import '../../../data_layer/services/h3_service.dart';
import '../../domain/entities/light_pollution.dart';
import '../../domain/repositories/i_light_pollution_service.dart';

/// Adapts validated zone measurements without inferring data from absence.
class LightPollutionRepository implements ILightPollutionService {
  LightPollutionRepository({
    required CachedZoneRepository zoneRepository,
    required H3Service h3Service,
  })  : _zoneRepository = zoneRepository,
        _h3Service = h3Service;

  final CachedZoneRepository _zoneRepository;
  final H3Service _h3Service;

  /// H3 Resolution used for zone lookups.
  /// Resolution 8 = ~461m average cell edge length (optimal for stargazing precision).
  static const int _h3Resolution = 8;

  @override
  Future<Either<Failure, LightPollution>> getLightPollution(GeoLocation location) async {
    final DataEnvelope<LightPollution> result = await getLightPollutionData(location);
    final LightPollution? data = result.payload;
    if (data != null) return Right<Failure, LightPollution>(data);
    return Left<Failure, LightPollution>(ServerFailure(result.availability == Availability.missingCoverage
        ? 'Light pollution data does not cover this location.'
        : 'Light pollution lookup failed: ${result.reason?.name ?? result.availability.name}'));
  }

  @override
  Future<DataEnvelope<LightPollution>> getLightPollutionData(GeoLocation location) async {
    final BigInt h3Index;
    try {
      h3Index = _h3Service.latLonToH3(location.latitude, location.longitude, _h3Resolution);
    } on Object catch (e) {
      debugPrint('LightPollutionRepository: Lookup failed: $e');
      return const DataEnvelope<LightPollution>.failed(FailureReason.unsupportedRequest);
    }
    final DataEnvelope<ZoneData> zone = await _zoneRepository.getZone(h3Index);
    return zone.map((ZoneData zoneData) => LightPollution(
      visibilityIndex: zoneData.astrZone,
      brightnessRatio: zoneData.ratio,
      mpsas: zoneData.sqm,
      source: LightPollutionSource.precise,
      isStale: zoneData.isStale,
      lastUpdated: zoneData.fetchedAt,
      zone: zoneData.astrZone.toString(),
    ));
  }
}
