// Object visibility scorer (18-11; D-13, D-15, D-16, D-17).
//
// Two kinds of evidence. The shared vectors (docs/data/object-visibility-vectors.json) hold every case to the
// Python reference and the web port: intervals, rating, window, reason and local label, field for field. The
// cases written here by hand state their expected values in the test, so a change to the reference and the
// vectors together cannot move them. Fixture behaviour and calculation parity only: nothing here was compared
// with an observation, a provider answer or a device.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _utc(String text) => DateTime.parse(text).toUtc();

final DateTime _t0 = _utc('2026-12-26T18:00:00.000Z');
final DateTime _end = _utc('2026-12-27T06:00:00.000Z');

CatalogueVisibilityFamily _family(String name) =>
    CatalogueVisibilityFamily.values.byName(name);
CatalogueVisibilityCause _cause(String name) =>
    CatalogueVisibilityCause.values.byName(name);

CatalogueVisibilityInput _input(Map<String, dynamic> c) {
  final Map<String, dynamic> night = c['night'] as Map<String, dynamic>;
  final Map<String, dynamic> m = c['magnitude'] as Map<String, dynamic>;
  final Map<String, dynamic>? g = c['geometry'] as Map<String, dynamic>?;
  final Map<String, dynamic>? s = c['sky'] as Map<String, dynamic>?;
  CatalogueVisibilityGeometry? geometry;
  if (g != null) {
    final DateTime start = _utc(g['startUtc'] as String);
    geometry = CatalogueVisibilityGeometry(
      step: Duration(seconds: g['stepSeconds'] as int),
      samples: <CatalogueGeometrySample>[
        for (final dynamic row in g['samples'] as List<dynamic>)
          CatalogueGeometrySample(
            start.add(
                Duration(seconds: ((row as List<dynamic>)[0] as num).toInt())),
            (row[1] as num).toDouble(),
          ),
      ],
    );
  }
  List<CatalogueSkyHour>? sky;
  if (s != null) {
    final DateTime start = _utc(s['startUtc'] as String);
    final List<dynamic> hours = s['hours'] as List<dynamic>;
    sky = <CatalogueSkyHour>[
      for (int i = 0; i < hours.length; i++)
        CatalogueSkyHour(
          start: start.add(Duration(hours: i)),
          dark: (hours[i] as Map<String, dynamic>)['dark'] as bool,
          sunAltitudeDegrees:
              ((hours[i] as Map<String, dynamic>)['sun'] as num).toDouble(),
          limitingMagnitude:
              ((hours[i] as Map<String, dynamic>)['nelm'] as num).toDouble(),
          cloudFraction:
              ((hours[i] as Map<String, dynamic>)['cloud'] as num?)?.toDouble(),
        ),
    ];
  }
  return CatalogueVisibilityInput(
    nightStart: _utc(night['startUtc'] as String),
    nightEnd: _utc(night['endUtc'] as String),
    family: _family(c['family'] as String),
    magnitude: CatalogueVisibilityMagnitude(
      value: (m['value'] as num?)?.toDouble(),
      kind: CatalogueMagnitudeKind.values.byName(m['kind'] as String),
      estimated: m['estimated'] as bool,
    ),
    geometry: geometry,
    geometryCause: c['geometryCause'] == null
        ? null
        : _cause(c['geometryCause'] as String),
    sky: sky,
    skyCause: c['skyCause'] == null ? null : _cause(c['skyCause'] as String),
  );
}

ObserverUtcOffset _offsets(Map<String, dynamic> spec) {
  final int initial = spec['initialMinutes'] as int;
  final List<(DateTime, int)> changes = <(DateTime, int)>[
    for (final dynamic c in spec['changes'] as List<dynamic>)
      (
        _utc((c as Map<String, dynamic>)['atUtc'] as String),
        c['minutes'] as int
      ),
  ];
  return (DateTime instant) {
    int minutes = initial;
    for (final (DateTime at, int m) in changes) {
      if (!at.isAfter(instant)) minutes = m;
    }
    return Duration(minutes: minutes);
  };
}

int _ms(DateTime t) => t.millisecondsSinceEpoch;

List<List<int>> _spans(List<CatalogueVisibilityWindow> windows) => <List<int>>[
      for (final CatalogueVisibilityWindow w in windows)
        <int>[_ms(w.start), _ms(w.end), if (w.twilightEstimate) 1 else 0],
    ];

/// A night with the sky of the shared vectors: 12 hours from 18:00 UTC, dark from 20:00 to 04:00.
List<CatalogueSkyHour> _sky({
  double nelm = 5.5,
  double? cloud = 0.1,
  Set<int> dark = const <int>{2, 3, 4, 5, 6, 7, 8, 9},
  double twilightSun = -14,
}) =>
    <CatalogueSkyHour>[
      for (int i = 0; i < 12; i++)
        CatalogueSkyHour(
          start: _t0.add(Duration(hours: i)),
          dark: dark.contains(i),
          sunAltitudeDegrees: dark.contains(i)
              ? -30
              : (i == 0 ? -8 : (i == 11 ? -9 : twilightSun)),
          limitingMagnitude: dark.contains(i) ? nelm : 3,
          cloudFraction: cloud,
        ),
    ];

CatalogueVisibilityGeometry _geometry(List<double> altitudes,
        {Duration step = const Duration(minutes: 15)}) =>
    CatalogueVisibilityGeometry(
      step: step,
      samples: <CatalogueGeometrySample>[
        for (int i = 0; i < altitudes.length; i++)
          CatalogueGeometrySample(_t0.add(step * i), altitudes[i]),
      ],
    );

CatalogueVisibilityInput _star({
  required double magnitude,
  required List<double> altitudes,
  List<CatalogueSkyHour>? sky,
  CatalogueVisibilityFamily family = CatalogueVisibilityFamily.star,
}) =>
    CatalogueVisibilityInput(
      nightStart: _t0,
      nightEnd: _end,
      family: family,
      magnitude: CatalogueVisibilityMagnitude.visual(magnitude),
      geometry: _geometry(altitudes),
      sky: sky ?? _sky(),
    );

void main() {
  final Map<String, dynamic> vectors = jsonDecode(
          File('docs/data/object-visibility-vectors.json').readAsStringSync())
      as Map<String, dynamic>;
  final List<Map<String, dynamic>> cases = <Map<String, dynamic>>[
    for (final dynamic c in vectors['cases'] as List<dynamic>)
      c as Map<String, dynamic>,
  ];

  group('shared vectors (Python reference, Dart, web port)', () {
    test('the vectors cover every status, every tier and every cause', () {
      final Set<String> statuses = <String>{};
      final Set<String> tiers = <String>{};
      final Set<String> causes = <String>{};
      for (final Map<String, dynamic> c in cases) {
        for (final dynamic r in c['references'] as List<dynamic>) {
          final Map<String, dynamic> e =
              (r as Map<String, dynamic>)['expected'] as Map<String, dynamic>;
          statuses.add(e['status'] as String);
          if (e['tier'] != null) tiers.add(e['tier'] as String);
          if (e['cause'] != null) causes.add(e['cause'] as String);
        }
      }
      expect(cases.length, greaterThan(60));
      expect(
          statuses,
          CatalogueVisibilityStatus.values
              .map((CatalogueVisibilityStatus s) => s.name)
              .toSet());
      expect(
          tiers,
          CatalogueVisibilityTier.values
              .map((CatalogueVisibilityTier t) => t.name)
              .toSet());
      expect(
          causes,
          CatalogueVisibilityCause.values
              .map((CatalogueVisibilityCause k) => k.name)
              .toSet());
    });

    test('the policy of the vectors is the policy of the code', () {
      final Map<String, dynamic> policy =
          vectors['policy'] as Map<String, dynamic>;
      final Map<String, dynamic> usable =
          policy['usable'] as Map<String, dynamic>;
      final Map<String, dynamic> strong =
          policy['strong'] as Map<String, dynamic>;
      expect(usable['cloudAtMost'], AstrSkyModel.cloudUsableMax);
      expect(strong['cloudAtMost'], AstrSkyModel.cloudStarryMax);
      expect(usable['altitudeAboveDegrees'],
          CatalogueVisibilityClassification.usableAltitudeAbove);
      expect(strong['altitudeAboveDegrees'],
          CatalogueVisibilityClassification.strongAltitudeAbove);
      expect(usable['magnitudeMarginAtLeast'],
          CatalogueVisibilityClassification.usableMarginAtLeast);
      expect(strong['magnitudeMarginAtLeast'],
          CatalogueVisibilityClassification.strongMarginAtLeast);
      final Map<String, dynamic> twilight =
          policy['twilightPlanet'] as Map<String, dynamic>;
      expect(twilight['sunAtMostDegrees'],
          CatalogueVisibilityClassification.twilightSunAtMost);
      expect(twilight['magnitudeAtMost'],
          CatalogueVisibilityClassification.twilightMagnitudeAtMost);
      expect(twilight['altitudeAtLeastDegrees'],
          CatalogueVisibilityClassification.twilightAltitudeAtLeast);
    });

    for (final Map<String, dynamic> c in cases) {
      test('${c['key']}: intervals, rating, window, reason and clock', () {
        final CatalogueVisibilityClassification classified =
            CatalogueVisibilityClassification.classify(_input(c));
        expect(
            jsonDecode(jsonEncode(classified.debugIntervals())), c['intervals'],
            reason: 'classified intervals');
        for (final dynamic r in c['references'] as List<dynamic>) {
          final Map<String, dynamic> ref = r as Map<String, dynamic>;
          final Map<String, dynamic> e =
              ref['expected'] as Map<String, dynamic>;
          final CatalogueVisibility v =
              classified.at(_utc(ref['at'] as String));
          final String at = ref['at'] as String;
          expect(v.status.name, e['status'], reason: '$at status');
          expect(v.cause?.name, e['cause'], reason: '$at cause');
          expect(v.tier?.name, e['tier'], reason: '$at tier');
          expect(v.strongDuration.inMilliseconds, e['strongMs'],
              reason: '$at strong');
          expect(v.usableDuration.inMilliseconds, e['usableMs'],
              reason: '$at usable');
          expect(_spans(v.strongWindows), e['strongWindows'],
              reason: '$at strong windows');
          expect(_spans(v.usableWindows), e['usableWindows'],
              reason: '$at usable windows');
          final Map<String, dynamic>? w = e['window'] as Map<String, dynamic>?;
          if (w == null) {
            expect(v.window, isNull, reason: '$at window');
          } else {
            expect(_ms(v.window!.start), w['startMs'],
                reason: '$at window start');
            expect(_ms(v.window!.end), w['endMs'], reason: '$at window end');
            expect(v.window!.strength.name, w['strength'],
                reason: '$at window strength');
            expect(v.windowOngoing, w['ongoing'], reason: '$at ongoing');
            expect(v.window!.twilightEstimate, w['twilight'],
                reason: '$at window twilight');
          }
          expect(v.cloudIncluded, e['cloudIncluded'],
              reason: '$at cloud included');
          expect(v.twilightEstimate, e['twilightEstimate'],
              reason: '$at twilight estimate');
          expect(v.endedAt == null ? null : _ms(v.endedAt!), e['endedAtMs'],
              reason: '$at ended at');
          if (c['clock'] != null) {
            final CatalogueVisibilityClock? clock =
                v.clock(_offsets(c['clock'] as Map<String, dynamic>));
            final Map<String, dynamic>? want =
                e['clock'] as Map<String, dynamic>?;
            if (want == null) {
              expect(clock, isNull, reason: '$at clock');
            } else {
              expect(clock!.kind.name, want['kind'], reason: '$at clock kind');
              expect(clock.hour, want['hour'], reason: '$at clock hour');
              expect(clock.minute, want['minute'], reason: '$at clock minute');
              expect(clock.dayOffset, want['dayOffset'],
                  reason: '$at clock day offset');
            }
          }
        }
      });
    }
  });

  group('limits, written by hand (just below, at and above)', () {
    final List<double> flat = List<double>.filled(49, 60);

    test(
        'a magnitude margin of 0 is usable and 1.0 is strong; just below each is not',
        () {
      CatalogueVisibility score(double magnitude) => scoreCatalogueVisibility(
          _star(magnitude: magnitude, altitudes: flat), _t0);
      expect(score(5.51).status, CatalogueVisibilityStatus.notVisible);
      expect(score(5.5).status, CatalogueVisibilityStatus.rated);
      expect(score(5.5).strongDuration, Duration.zero);
      expect(score(5.5).usableDuration, const Duration(hours: 8));
      expect(score(4.51).strongDuration, Duration.zero);
      expect(score(4.5).strongDuration, const Duration(hours: 8));
    });

    test(
        'altitude must be strictly above 10 for usable and above 30 for strong',
        () {
      CatalogueVisibility score(double altitude) => scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: List<double>.filled(49, altitude)),
          _t0);
      expect(score(10).status, CatalogueVisibilityStatus.notVisible);
      expect(score(10.001).usableDuration, const Duration(hours: 8));
      expect(score(30).strongDuration, Duration.zero);
      expect(score(30).usableDuration, const Duration(hours: 8));
      expect(score(30.001).strongDuration, const Duration(hours: 8));
    });

    test(
        'cloud 0.50 still allows strong and 0.70 still allows usable; above each does not',
        () {
      CatalogueVisibility score(double cloud) => scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: flat, sky: _sky(cloud: cloud)), _t0);
      expect(score(0.5).strongDuration, const Duration(hours: 8));
      expect(score(0.51).strongDuration, Duration.zero);
      expect(score(0.51).usableDuration, const Duration(hours: 8));
      expect(score(0.7).usableDuration, const Duration(hours: 8));
      expect(score(0.71).status, CatalogueVisibilityStatus.tooCloudy);
    });

    test(
        'the ladder is strictly more than: 60 strong minutes is Good, 60 usable minutes is Poor',
        () {
      final CatalogueVisibility strong60 = scoreCatalogueVisibility(
          _star(
              magnitude: 2,
              altitudes: List<double>.filled(49, 45),
              sky: _sky(dark: <int>{2})),
          _t0);
      expect(strong60.strongDuration, const Duration(minutes: 60));
      expect(strong60.tier, CatalogueVisibilityTier.good);
      final CatalogueVisibility usable60 = scoreCatalogueVisibility(
          _star(
              magnitude: 2,
              altitudes: List<double>.filled(49, 25),
              sky: _sky(dark: <int>{2})),
          _t0);
      expect(usable60.usableDuration, const Duration(minutes: 60));
      expect(usable60.tier, CatalogueVisibilityTier.poor);
    });

    test(
        'a crossing between two samples is interpolated and rounded to the millisecond',
        () {
      // 20:00 is sample 8. The altitude rises from -5 to 25 degrees by 20:15 and passes 10 at 20:07:30.
      final List<double> altitudes = <double>[
        ...List<double>.filled(9, -5),
        ...List<double>.filled(40, 25)
      ];
      final CatalogueVisibility v = scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: altitudes, sky: _sky(dark: <int>{2})),
          _t0);
      expect(v.window!.start, _utc('2026-12-26T20:07:30.000Z'));
      expect(v.window!.end, _utc('2026-12-26T21:00:00.000Z'));
      expect(v.usableDuration, const Duration(minutes: 52, seconds: 30));
      expect(v.tier, CatalogueVisibilityTier.poor);
    });
  });

  group('windows', () {
    test(
        'disjoint intervals contribute to one rating and the longer one is chosen',
        () {
      final List<double> altitudes = <double>[
        ...List<double>.filled(8, 5),
        ...List<double>.filled(3, 45),
        ...List<double>.filled(9, 5),
        ...List<double>.filled(3, 45),
        ...List<double>.filled(26, 5),
      ];
      final CatalogueVisibility v = scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: altitudes), _t0);
      expect(v.strongWindows, hasLength(2));
      expect(
          v.strongWindows.every((CatalogueVisibilityWindow w) =>
              w.duration < const Duration(hours: 1)),
          isTrue);
      expect(v.strongDuration, greaterThan(const Duration(hours: 1)));
      expect(v.tier, CatalogueVisibilityTier.excellent);
      expect(v.window, v.strongWindows[1]);
    });

    test('a usable window under way does not beat a later strong window', () {
      final List<double> altitudes = <double>[
        ...List<double>.filled(16, 25),
        ...List<double>.filled(33, 45)
      ];
      final CatalogueVisibility v = scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: altitudes),
          _utc('2026-12-26T20:30:00Z'));
      expect(v.window!.strength, CatalogueVisibilityStrength.strong);
      expect(v.windowOngoing, isFalse);
      expect(v.window!.start.isAfter(_utc('2026-12-26T21:30:00Z')), isTrue);
    });

    test(
        'an ongoing strong window wins over a longer later one, then loses once it has ended',
        () {
      final List<double> altitudes = <double>[
        ...List<double>.filled(8, 5),
        ...List<double>.filled(6, 45),
        ...List<double>.filled(6, 5),
        ...List<double>.filled(29, 45),
      ];
      final CatalogueVisibilityInput input =
          _star(magnitude: 2, altitudes: altitudes);
      final CatalogueVisibilityClassification classified =
          CatalogueVisibilityClassification.classify(input);
      final CatalogueVisibility during =
          classified.at(_utc('2026-12-26T20:30:00Z'));
      expect(during.windowOngoing, isTrue);
      expect(during.window!.start, _utc('2026-12-26T20:30:00Z'));
      final CatalogueVisibility after =
          classified.at(_utc('2026-12-26T22:30:00Z'));
      expect(after.windowOngoing, isFalse);
      expect(after.window!.duration, greaterThan(const Duration(hours: 4)));
    });

    test('half-open: a window is under way at its start and over at its end',
        () {
      final CatalogueVisibility v = scoreCatalogueVisibility(
        _star(
            magnitude: 2,
            altitudes: List<double>.filled(49, 45),
            sky: _sky(dark: <int>{2})),
        _utc('2026-12-26T20:00:00Z'),
      );
      expect(v.windowOngoing, isTrue);
      expect(v.window!.isOngoingAt(_utc('2026-12-26T20:00:00Z')), isTrue);
      expect(v.window!.isOngoingAt(_utc('2026-12-26T21:00:00Z')), isFalse);
      final CatalogueVisibility over = scoreCatalogueVisibility(
        _star(
            magnitude: 2,
            altitudes: List<double>.filled(49, 45),
            sky: _sky(dark: <int>{2})),
        _utc('2026-12-26T21:00:00Z'),
      );
      expect(over.status, CatalogueVisibilityStatus.ended);
      expect(over.endedAt, _utc('2026-12-26T21:00:00Z'));
    });

    test(
        'one classification serves every reference and the same answer comes back',
        () {
      final CatalogueVisibilityClassification classified =
          CatalogueVisibilityClassification.classify(
              _star(magnitude: 2, altitudes: List<double>.filled(49, 45)));
      final DateTime r = _utc('2026-12-26T22:00:00Z');
      expect(classified.at(r), classified.at(r));
      expect(classified.at(_utc('2026-12-20T12:00:00Z')).usableDuration,
          const Duration(hours: 8));
      expect(classified.at(r).usableDuration, const Duration(hours: 6));
    });
  });

  group('reasons stay distinct', () {
    test(
        'Not visible, Too cloudy, ended and unavailable are four different results',
        () {
      final List<double> flat = List<double>.filled(49, 60);
      final CatalogueVisibility notVisible = scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: List<double>.filled(49, -5)), _t0);
      final CatalogueVisibility cloudy = scoreCatalogueVisibility(
          _star(magnitude: 2, altitudes: flat, sky: _sky(cloud: 0.9)), _t0);
      final CatalogueVisibility ended = scoreCatalogueVisibility(
        _star(magnitude: 2, altitudes: <double>[
          ...List<double>.filled(17, 45),
          ...List<double>.filled(32, -10)
        ]),
        _utc('2026-12-26T23:00:00Z'),
      );
      final CatalogueVisibility unavailable = scoreCatalogueVisibility(
        CatalogueVisibilityInput(
          nightStart: _t0,
          nightEnd: _end,
          family: CatalogueVisibilityFamily.star,
          magnitude: const CatalogueVisibilityMagnitude.unknown(),
          geometry: _geometry(flat),
          sky: _sky(),
        ),
        _t0,
      );
      expect(
        <CatalogueVisibilityStatus>[
          notVisible.status,
          cloudy.status,
          ended.status,
          unavailable.status
        ],
        <CatalogueVisibilityStatus>[
          CatalogueVisibilityStatus.notVisible,
          CatalogueVisibilityStatus.tooCloudy,
          CatalogueVisibilityStatus.ended,
          CatalogueVisibilityStatus.unavailable,
        ],
      );
      expect(unavailable.cause, CatalogueVisibilityCause.unknownBrightness);
      expect(unavailable.tier, isNull);
    });

    test(
        'missing weather is a labelled clear-sky estimate, never clear sky assumed silently',
        () {
      final CatalogueVisibility v = scoreCatalogueVisibility(
          _star(
              magnitude: 2,
              altitudes: List<double>.filled(49, 60),
              sky: _sky(cloud: null)),
          _t0);
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.cloudIncluded, isFalse);
    });

    test(
        'weather that is complete where it matters is used, a gap there is an estimate',
        () {
      final List<CatalogueSkyHour> hours = _sky();
      final List<CatalogueSkyHour> twilightGap = <CatalogueSkyHour>[
        for (final CatalogueSkyHour h in hours)
          CatalogueSkyHour(
            start: h.start,
            dark: h.dark,
            sunAltitudeDegrees: h.sunAltitudeDegrees,
            limitingMagnitude: h.limitingMagnitude,
            cloudFraction: h.dark ? h.cloudFraction : null,
          ),
      ];
      expect(
          scoreCatalogueVisibility(
                  _star(
                      magnitude: 2,
                      altitudes: List<double>.filled(49, 60),
                      sky: twilightGap),
                  _t0)
              .cloudIncluded,
          isTrue);
      final List<CatalogueSkyHour> darkGap = <CatalogueSkyHour>[
        for (final CatalogueSkyHour h in hours)
          CatalogueSkyHour(
            start: h.start,
            dark: h.dark,
            sunAltitudeDegrees: h.sunAltitudeDegrees,
            limitingMagnitude: h.limitingMagnitude,
            cloudFraction: h.start == _utc('2026-12-26T22:00:00Z')
                ? null
                : h.cloudFraction,
          ),
      ];
      expect(
          scoreCatalogueVisibility(
                  _star(
                      magnitude: 2,
                      altitudes: List<double>.filled(49, 60),
                      sky: darkGap),
                  _t0)
              .cloudIncluded,
          isFalse);
    });

    test('the polar and bright-twilight cases', () {
      CatalogueVisibilityInput planet(
              double magnitude, List<CatalogueSkyHour> sky, double altitude) =>
          _star(
            magnitude: magnitude,
            altitudes: List<double>.filled(49, altitude),
            sky: sky,
            family: CatalogueVisibilityFamily.planet,
          );
      final List<CatalogueSkyHour> noDark = _sky(dark: const <int>{});
      final CatalogueVisibility venus =
          scoreCatalogueVisibility(planet(-4, noDark, 20), _t0);
      expect(venus.status, CatalogueVisibilityStatus.rated);
      expect(venus.strongDuration, Duration.zero);
      expect(venus.twilightEstimate, isTrue);
      expect(venus.tier, CatalogueVisibilityTier.fair);
      expect(scoreCatalogueVisibility(planet(0.01, noDark, 20), _t0).cause,
          CatalogueVisibilityCause.noAstronomicalNight);
      expect(
          scoreCatalogueVisibility(
                  planet(
                      -4, _sky(dark: const <int>{}, twilightSun: -11.99), 20),
                  _t0)
              .cause,
          CatalogueVisibilityCause.noAstronomicalNight);
      expect(
          scoreCatalogueVisibility(
                  planet(0, _sky(dark: const <int>{}, twilightSun: -12), 10),
                  _t0)
              .status,
          CatalogueVisibilityStatus.rated);
      expect(
          scoreCatalogueVisibility(
                  planet(0, _sky(dark: const <int>{}, twilightSun: -12), 9.999),
                  _t0)
              .status,
          CatalogueVisibilityStatus.notVisible);
    });

    test('causes are named in the order position, brightness, zone', () {
      CatalogueVisibilityCause? cause({
        CatalogueVisibilityGeometry? geometry,
        CatalogueVisibilityCause? geometryCause,
        CatalogueVisibilityMagnitude? magnitude,
        List<CatalogueSkyHour>? sky,
        CatalogueVisibilityCause? skyCause,
      }) =>
          scoreCatalogueVisibility(
            CatalogueVisibilityInput(
              nightStart: _t0,
              nightEnd: _end,
              family: CatalogueVisibilityFamily.star,
              magnitude:
                  magnitude ?? const CatalogueVisibilityMagnitude.visual(2),
              geometry: geometry,
              geometryCause: geometryCause,
              sky: sky,
              skyCause: skyCause,
            ),
            _t0,
          ).cause;
      final CatalogueVisibilityGeometry good =
          _geometry(List<double>.filled(49, 45));
      expect(
          cause(
              geometryCause: CatalogueVisibilityCause.staleOrbit,
              magnitude: const CatalogueVisibilityMagnitude.unknown()),
          CatalogueVisibilityCause.staleOrbit);
      expect(
          cause(
              geometry: good,
              magnitude: const CatalogueVisibilityMagnitude.unknown(),
              skyCause: CatalogueVisibilityCause.unavailableZone),
          CatalogueVisibilityCause.unknownBrightness);
      expect(
          cause(
              geometry: good,
              skyCause: CatalogueVisibilityCause.unavailableZone),
          CatalogueVisibilityCause.unavailableZone);
      expect(cause(geometry: good), CatalogueVisibilityCause.skyUnavailable);
      expect(cause(), CatalogueVisibilityCause.calculationFailed);
    });
  });

  group('evidence limits', () {
    test('only a visual apparent magnitude is compared with the limit', () {
      for (final CatalogueMagnitudeKind kind in <CatalogueMagnitudeKind>[
        CatalogueMagnitudeKind.absolute,
        CatalogueMagnitudeKind.cometTotal,
        CatalogueMagnitudeKind.integratedExtended,
        CatalogueMagnitudeKind.otherBand,
      ]) {
        final CatalogueVisibility v = scoreCatalogueVisibility(
          CatalogueVisibilityInput(
            nightStart: _t0,
            nightEnd: _end,
            family: CatalogueVisibilityFamily.star,
            magnitude: CatalogueVisibilityMagnitude(value: 2, kind: kind),
            geometry: _geometry(List<double>.filled(49, 45)),
            sky: _sky(),
          ),
          _t0,
        );
        expect(v.cause, CatalogueVisibilityCause.incompatibleBrightness,
            reason: kind.name);
      }
    });

    test(
        'an extended source gets no naked-eye verdict from its magnitude, whatever the label',
        () {
      for (final CatalogueVisibilityFamily family
          in <CatalogueVisibilityFamily>[
        CatalogueVisibilityFamily.deepSky,
        CatalogueVisibilityFamily.comet
      ]) {
        expect(
          scoreCatalogueVisibility(
                  _star(
                      magnitude: 3.4,
                      altitudes: List<double>.filled(49, 60),
                      family: family),
                  _t0)
              .cause,
          CatalogueVisibilityCause.incompatibleBrightness,
          reason: family.name,
        );
      }
    });

    test(
        'the Sun and satellites are not scored; an estimated magnitude is flagged',
        () {
      for (final CatalogueVisibilityFamily family
          in <CatalogueVisibilityFamily>[
        CatalogueVisibilityFamily.sun,
        CatalogueVisibilityFamily.satellite
      ]) {
        expect(
            scoreCatalogueVisibility(
                    _star(
                        magnitude: -3,
                        altitudes: List<double>.filled(49, 60),
                        family: family),
                    _t0)
                .cause,
            CatalogueVisibilityCause.unsupportedFamily);
      }
      final CatalogueVisibility v = scoreCatalogueVisibility(
        CatalogueVisibilityInput(
          nightStart: _t0,
          nightEnd: _end,
          family: CatalogueVisibilityFamily.asteroid,
          magnitude:
              const CatalogueVisibilityMagnitude.visual(2, estimated: true),
          geometry: _geometry(List<double>.filled(49, 45)),
          sky: _sky(),
        ),
        _t0,
      );
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.magnitudeEstimated, isTrue);
    });

    test(
        'a trajectory step is read: five-minute samples work, a gap longer than the step does not',
        () {
      final CatalogueVisibilityInput five = CatalogueVisibilityInput(
        nightStart: _t0,
        nightEnd: _end,
        family: CatalogueVisibilityFamily.asteroid,
        magnitude: const CatalogueVisibilityMagnitude.visual(2),
        geometry: _geometry(List<double>.filled(145, 45),
            step: const Duration(minutes: 5)),
        sky: _sky(),
      );
      expect(scoreCatalogueVisibility(five, _t0).status,
          CatalogueVisibilityStatus.rated);
      expect(
        scoreCatalogueVisibility(
          CatalogueVisibilityInput(
            nightStart: _t0,
            nightEnd: _end,
            family: CatalogueVisibilityFamily.star,
            magnitude: const CatalogueVisibilityMagnitude.visual(2),
            geometry: CatalogueVisibilityGeometry(
                step: const Duration(minutes: 5),
                samples: _geometry(List<double>.filled(49, 45)).samples),
            sky: _sky(),
          ),
          _t0,
        ).cause,
        CatalogueVisibilityCause.calculationFailed,
      );
    });

    test(
        'a sky that does not cover the night, or a non-finite value, is never extended or read',
        () {
      expect(
          scoreCatalogueVisibility(
                  _star(
                      magnitude: 2,
                      altitudes: List<double>.filled(49, 45),
                      sky: _sky().take(6).toList()),
                  _t0)
              .cause,
          CatalogueVisibilityCause.skyUnavailable);
      expect(
          scoreCatalogueVisibility(
                  _star(magnitude: 2, altitudes: <double>[
                    ...List<double>.filled(48, 45),
                    double.nan
                  ]),
                  _t0)
              .cause,
          CatalogueVisibilityCause.calculationFailed);
    });
  });

  group('local from and until', () {
    test(
        'from rounds up to the minute, until rounds down, and a skipped hour is never shown',
        () {
      final CatalogueVisibilityClassification classified =
          CatalogueVisibilityClassification.classify(
        _star(
            magnitude: 2,
            altitudes: <double>[
              ...List<double>.filled(14, 25),
              35,
              ...List<double>.filled(34, 45)
            ],
            sky: _sky(dark: <int>{2, 3})),
      );
      Duration utc(DateTime t) => Duration.zero;
      final CatalogueVisibilityClock from =
          classified.at(_utc('2026-12-26T21:00:00Z')).clock(utc)!;
      expect((from.kind, from.hour, from.minute),
          (CatalogueVisibilityClockKind.from, 21, 23));
      final CatalogueVisibilityClock until =
          classified.at(_utc('2026-12-26T21:30:00Z')).clock(utc)!;
      expect((until.kind, until.hour, until.minute),
          (CatalogueVisibilityClockKind.until, 22, 0));
      Duration london(DateTime t) => t.isBefore(_utc('2027-03-29T01:00:00Z'))
          ? Duration.zero
          : const Duration(hours: 1);
      final DateTime springStart = _utc('2027-03-28T18:00:00Z');
      final CatalogueVisibilityClassification spring =
          CatalogueVisibilityClassification.classify(
        CatalogueVisibilityInput(
          nightStart: springStart,
          nightEnd: springStart.add(const Duration(hours: 12)),
          family: CatalogueVisibilityFamily.star,
          magnitude: const CatalogueVisibilityMagnitude.visual(2),
          geometry: CatalogueVisibilityGeometry(
            step: const Duration(minutes: 15),
            samples: <CatalogueGeometrySample>[
              for (int i = 0; i < 49; i++)
                CatalogueGeometrySample(
                    springStart.add(Duration(minutes: 15 * i)), 45),
            ],
          ),
          sky: <CatalogueSkyHour>[
            for (int i = 0; i < 12; i++)
              CatalogueSkyHour(
                start: springStart.add(Duration(hours: i)),
                dark: i >= 7 && i <= 9,
                sunAltitudeDegrees: i >= 7 && i <= 9 ? -30 : -8,
                limitingMagnitude: 5.5,
                cloudFraction: 0.1,
              ),
          ],
        ),
      );
      final CatalogueVisibilityClock across =
          spring.at(springStart).clock(london)!;
      expect((across.hour, across.minute, across.dayOffset), (2, 0, 1));
    });
  });

  test('the scorer reaches no data layer, clock, service or provider', () {
    final String source =
        File('lib/features/catalog/domain/services/catalogue_visibility.dart')
            .readAsStringSync();
    final Iterable<String> imports =
        RegExp(r"^import\s+'([^']+)';", multiLine: true)
            .allMatches(source)
            .map((RegExpMatch m) => m.group(1)!);
    expect(
        imports.where((String i) =>
            i.contains('/data/') ||
            i.contains('provider') ||
            i.contains('flutter_riverpod')),
        isEmpty);
    expect(source.contains('DateTime.now'), isFalse);
  });
}
