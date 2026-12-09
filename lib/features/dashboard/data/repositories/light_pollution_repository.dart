import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/utils/astr_zone_scale.dart';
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

  static double? artificialRatioFor(ZoneData zone) {
    if (zone.r case final double ratio) {
      return ratio.isFinite && ratio >= 0 ? ratio : null;
    }
    // Sparse darkness uses the verdict convention with an unknown physical ratio.
    if (zone.implicit) return 0;
    final String? release = zone.release?.id;
    if (release != null && release != 'legacy-unversioned') return null;
    if (zone.radiance case final double radiance when radiance.isFinite && radiance >= 0) {
      return AstrZoneScale.legacyRatioFromRadiance(radiance);
    }
    return null;
  }

  @override
  Future<Either<Failure, LightPollution>> getLightPollution(GeoLocation location) async {
    final DataEnvelope<LightPollution> result = await getLightPollutionData(location);
    final LightPollution? data = result.payload;
    if (data != null) return Right<Failure, LightPollution>(data);
    return Left<Failure, LightPollution>(ServerFailure(
        'Light pollution lookup failed: ${result.reason?.name ?? result.availability.name}'));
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
    final ZoneData? data = zone.payload;
    if (data == null) {
      return DataEnvelope<LightPollution>(
        availability: zone.availability,
        provenance: zone.provenance,
        reason: zone.reason,
        message: zone.message,
      );
    }
    final double? artificialRatio = artificialRatioFor(data);
    final double? sqm = data.sqm ?? (data.implicit ? AstrZoneScale.referenceSqm : null);
    if (artificialRatio == null || sqm == null) {
      return const DataEnvelope<LightPollution>.failed(FailureReason.malformedResponse);
    }
    return zone.map((ZoneData value) => LightPollution(
      visibilityIndex: value.astrZone,
      radiance: value.radiance,
      artificialRatio: artificialRatio,
      mpsas: sqm,
      source: LightPollutionSource.precise,
      isStale: value.isStale,
      lastUpdated: value.fetchedAt,
      zone: value.astrZone.toString(),
      zoneRelease: value.release,
      implicit: value.implicit,
      rUpperBound: value.rUpperBound,
    ));
  }
}
