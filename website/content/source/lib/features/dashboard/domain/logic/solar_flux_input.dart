import 'package:equatable/equatable.dart';

import '../../../../core/utils/astr_sky_model.dart';
import '../entities/solar_cycle_table.dart';
import '../entities/space_weather.dart';

/// Where a solar flux value came from (D-22). There is no "missing": the resolver always lands on
/// one of these three.
enum SolarFluxProvenance {
  /// The trailing 30 day mean of NOAA's live product, still within its maximum age.
  live,

  /// The bundled predicted-cycle value for the month.
  estimated,

  /// The reference flux [AstrSkyModel.fRef] (airglow deviation 0), used when there is neither a
  /// usable live value nor a table row. Counted as estimated for the disclosure rule.
  reference,
}

/// The solar flux the airglow term runs on, with its provenance.
class SolarFluxInput extends Equatable {
  /// Creates an input of [f30] sfu from [provenance].
  const SolarFluxInput({required this.f30, required this.provenance});

  /// The reference input: [AstrSkyModel.fRef] sfu, provenance [SolarFluxProvenance.reference]. The
  /// airglow deviation is exactly 0 here.
  static const SolarFluxInput reference =
      SolarFluxInput(f30: AstrSkyModel.fRef, provenance: SolarFluxProvenance.reference);

  /// The 30 day trailing 10.7 cm flux in sfu. Always finite and positive.
  final double f30;

  /// Where [f30] came from.
  final SolarFluxProvenance provenance;

  @override
  List<Object?> get props => <Object?>[f30, provenance];
}

/// Resolves the solar flux input and applies the D-36 disclosure rule. Pure: no clock, no I/O.
abstract final class SolarFluxResolver {
  /// The smallest sky-brightness change, in magnitudes, worth telling the user about. A proposal
  /// tied to the measured between-night scatter 0.1304 mag (docs/data/zones/preregistration.json);
  /// reversible: this one constant; held equal to natural_constants.resolvable_mag in the shared
  /// vectors.
  static const double airglowResolvableMag = 0.13;

  /// The flux to use at [now].
  ///
  /// [live] is a usable cached value, or null; the cache owns the maximum-age rule and passes a
  /// value only while it is still allowed. Without it, the [table] month containing [now] gives an
  /// estimated value; with no table or no row for that month, the result is [SolarFluxInput.reference].
  /// The returned flux is never null and never zero.
  static SolarFluxInput resolve({SolarFlux30Day? live, required DateTime now, SolarCycleTable? table}) {
    if (live != null) {
      return SolarFluxInput(f30: live.mean30, provenance: SolarFluxProvenance.live);
    }
    final double? predicted = table?.fluxForMonth(now);
    if (predicted != null && predicted.isFinite && predicted > 0) {
      return SolarFluxInput(f30: predicted, provenance: SolarFluxProvenance.estimated);
    }
    return SolarFluxInput.reference;
  }

  /// Whether the interface may say the flux is estimated (D-36): the value did not come from the live
  /// source and `|gamma (F - F_REF)|` is at least [airglowResolvableMag], an inclusive comparison in
  /// magnitudes. A live value is never disclosed as estimated, and at [AstrSkyModel.fRef] the
  /// deviation is 0, so the reference is never disclosed.
  static bool airglowDisclosable(SolarFluxInput input) {
    if (input.provenance == SolarFluxProvenance.live) return false;
    final double deviationMag = (AstrSkyModel.gammaMagPerSfu * (input.f30 - AstrSkyModel.fRef)).abs();
    return deviationMag >= airglowResolvableMag;
  }
}
