// SolarSystemGeometry: the geometry extracted from JplAstroEngine must return
// what the private implementation returned. The pinned values below were
// recorded from the private _Geometry before it was moved, at 2026-07-15
// 20:00 UTC on the bundled DE442s kernel.
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/solar_system_geometry.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime pinned = DateTime.utc(2026, 7, 15, 20);

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('SolarSystemGeometry', () {
    test('Moon geocentric distance and ecliptic longitude equal the values the private code produced', () {
      final SolarSystemGeometry moon = SolarSystemGeometry.atUtc(kernel, pinned, 301);
      expect(moon.geocentricAu, closeTo(0.0024371914348508515, 1e-9));
      expect(moon.eclipticLongitude, closeTo(133.1690653240969, 1e-9));
      expect(moon.eclipticLatitude, closeTo(1.5237667185268686, 1e-9));
      expect(moon.phaseDegrees, closeTo(160.0829024081556, 1e-9));
      expect(moon.heliocentricAu, closeTo(1.0141311055277733, 1e-9));
    });

    test('atUtc and at agree for the same instant', () {
      final double tdb = EphemerisTime.utcToTdbSeconds(pinned, LeapSeconds.at(pinned).offset);
      final double tt = SolarSystemGeometry.ttDaysOf(pinned);
      final SolarSystemGeometry viaUtc = SolarSystemGeometry.atUtc(kernel, pinned, 301);
      final SolarSystemGeometry viaTdb = SolarSystemGeometry.at(kernel, tdb, 301, tt);
      expect(tt, closeTo(9692.334134074074, 1e-9));
      expect(viaUtc.geocentricAu, viaTdb.geocentricAu);
      expect(viaUtc.eclipticLongitude, viaTdb.eclipticLongitude);
      expect(viaUtc.eclipticLatitude, viaTdb.eclipticLatitude);
      expect(viaUtc.phaseDegrees, viaTdb.phaseDegrees);
      expect(viaUtc.ttDays, viaTdb.ttDays);
    });

    test('the Sun returns a longitude in [0, 360) and a zero phase angle', () {
      final SolarSystemGeometry sun = SolarSystemGeometry.atUtc(kernel, pinned, 10);
      expect(sun.eclipticLongitude, greaterThanOrEqualTo(0));
      expect(sun.eclipticLongitude, lessThan(360));
      expect(sun.eclipticLongitude, closeTo(113.35492229052021, 1e-9));
      expect(sun.geocentricAu, closeTo(1.016422863008553, 1e-9));
      expect(sun.phaseDegrees, 0);
    });

    test('a UTC instant in a non-UTC DateTime resolves to the same geometry', () {
      final SolarSystemGeometry a = SolarSystemGeometry.atUtc(kernel, pinned, 301);
      final SolarSystemGeometry b = SolarSystemGeometry.atUtc(kernel, pinned.toLocal(), 301);
      expect(b.eclipticLongitude, a.eclipticLongitude);
    });
  });

  group('SolarSystemGeometry aberrated', () {
    test('leaves the default untouched and never changes a distance or the phase angle', () {
      final SolarSystemGeometry plain = SolarSystemGeometry.atUtc(kernel, pinned, 301);
      final SolarSystemGeometry apparent = SolarSystemGeometry.atUtc(kernel, pinned, 301, aberrated: true);
      expect(plain.eclipticLongitude, closeTo(133.1690653240969, 1e-9));
      expect(apparent.geocentricAu, plain.geocentricAu);
      expect(apparent.heliocentricAu, plain.heliocentricAu);
      expect(apparent.phaseDegrees, plain.phaseDegrees);
    });

    test('moves the Sun back by the annual aberration constant, 20.5 arcsec to within the orbit eccentricity', () {
      final SolarSystemGeometry plain = SolarSystemGeometry.atUtc(kernel, pinned, 10);
      final SolarSystemGeometry apparent = SolarSystemGeometry.atUtc(kernel, pinned, 10, aberrated: true);
      final double shiftArcsec = (apparent.eclipticLongitude - plain.eclipticLongitude) * 3600;
      // kappa = 20.49552 arcsec; the Earth's orbital eccentricity moves it by up to 0.34 arcsec.
      expect(shiftArcsec, inInclusiveRange(-20.9, -20.1));
      expect((apparent.eclipticLatitude - plain.eclipticLatitude).abs() * 3600, lessThan(0.05));
    });

    test('moves the Moon by the aberration of its own direction, opposite in sign to the Sun at Full Moon', () {
      // 2026-07-29 full Moon: the Moon is opposite the Sun, so its aberration is of opposite sign.
      final DateTime fullMoon = DateTime.utc(2026, 7, 29, 14, 36);
      final double sun = (SolarSystemGeometry.atUtc(kernel, fullMoon, 10, aberrated: true).eclipticLongitude -
              SolarSystemGeometry.atUtc(kernel, fullMoon, 10).eclipticLongitude) *
          3600;
      final double moon = (SolarSystemGeometry.atUtc(kernel, fullMoon, 301, aberrated: true).eclipticLongitude -
              SolarSystemGeometry.atUtc(kernel, fullMoon, 301).eclipticLongitude) *
          3600;
      expect(sun, lessThan(-19));
      expect(moon, greaterThan(19));
    });
  });
}
