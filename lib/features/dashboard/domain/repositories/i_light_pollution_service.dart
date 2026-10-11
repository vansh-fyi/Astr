import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../entities/light_pollution.dart';

abstract class ILightPollutionService {
  /// Light pollution with availability and provenance; missing coverage is
  /// never reported as a dark sky.
  Future<DataEnvelope<LightPollution>> getLightPollutionData(GeoLocation location);

  Future<Either<Failure, LightPollution>> getLightPollution(GeoLocation location);
}
