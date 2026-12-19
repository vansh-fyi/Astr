import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../domain/entities/celestial_object.dart';

/// The catalogue, release and credit of the star records below.
const String hipparcosSource = 'Hipparcos main catalogue (CDS I/239); Credit: ESA; CC BY-NC 3.0 IGO';

FixedSkyInput _hipparcos(int hip, double ra, double dec, double pmRaCosDec, double pmDec) => FixedSkyInput(
      sourceId: 'HIP $hip',
      source: hipparcosSource,
      raDegrees: ra,
      decDegrees: dec,
      // ICRS at the catalogue epoch, TT.
      epochJulianYear: 1991.25,
      properMotion: ProperMotion(raCosDecMasPerYear: pmRaCosDec, decMasPerYear: pmDec),
    );

/// The listed stars by their seed object id, as packed in
/// `assets/sky_map/bright.bin`: position and proper motion only. No parallax
/// is pinned and I/239 has no radial velocity, so both stay unknown
/// (docs/fixed-sky-qualification.md).
final Map<String, FixedSkyInput> _records = <String, FixedSkyInput>{
  'sirius': _hipparcos(32349, 101.288543, -16.713143, -546.01, -1223.08),
  'canopus': _hipparcos(30438, 95.987879, -52.695719, 19.99, 23.67),
  'arcturus': _hipparcos(69673, 213.918110, 19.187270, -1093.45, -1999.40),
  'vega': _hipparcos(91262, 279.234116, 38.782992, 201.02, 287.46),
  'capella': _hipparcos(24608, 79.172063, 45.999029, 75.52, -427.13),
  'rigel': _hipparcos(24436, 78.634465, -8.201639, 1.87, -0.56),
  'procyon': _hipparcos(37279, 114.827242, 5.227507, -716.57, -1034.58),
  'betelgeuse': _hipparcos(27989, 88.792869, 7.407036, 27.33, 10.86),
  'altair': _hipparcos(97649, 297.694505, 8.867385, 536.82, 385.54),
  'aldebaran': _hipparcos(21421, 68.980000, 16.509761, 62.78, -189.36),
};

/// The approved record for a listed object, found by its stable seed identity,
/// or null. An object without a record keeps its stored direction: the
/// deep-sky centres and constellations have no measured motion here. An object
/// without a stored direction stays without a sky position.
FixedSkyInput? fixedSkySeedInput(CelestialObject object) =>
    object.ra == null || object.dec == null ? null : _records[object.id];
