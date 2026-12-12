import '../entities/solar_cycle_table.dart';
import '../entities/space_weather.dart';

/// RED skeleton.
enum SolarFluxProvenance { live, estimated, reference }

/// RED skeleton.
class SolarFluxInput {
  const SolarFluxInput({required this.f30, required this.provenance});
  static const SolarFluxInput reference = SolarFluxInput(f30: 0, provenance: SolarFluxProvenance.live);
  final double f30;
  final SolarFluxProvenance provenance;
}

/// RED skeleton.
class SolarFluxResolver {
  static const double airglowResolvableMag = 0;
  static SolarFluxInput resolve({SolarFlux30Day? live, required DateTime now, SolarCycleTable? table}) =>
      SolarFluxInput.reference;
  static bool airglowDisclosable(SolarFluxInput input) => true;
}
