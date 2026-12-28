// What this tests: the rule that rates a meteor shower on its peak night by the radiant's altitude and the dark,
// clear sky (Phase 19 plan 22; owner decision OQ-4B in 19-OWNER-DECISIONS.md). The shower is invented (a radiant
// of made-up coordinates), and the night, the sky hours, the radiant's altitude and the forecast cloud are
// scripted: fixture behaviour only, nothing compared with an observation or a source.
//
// The thresholds under test are labelled proposals the owner accepted: the radiant at least 20 degrees up, a
// limiting magnitude of at least 5.0, and shares of 75, 50, 25 and 10 percent of the dark time of the window
// for Excellent, Good, Fair and Poor. The rate-altitude factor is unverified and is not applied.
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/events/data/finders/meteor_shower_finder.dart';
import 'package:astr/features/events/data/meteor_shower_table.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:astr/features/events/domain/entities/event_visibility.dart';
import 'package:astr/features/events/domain/logic/event_visibility_rules.dart';
import 'package:astr/features/events/domain/logic/meteor_shower_rule.dart';
import 'package:flutter_test/flutter_test.dart';

/// The night: 19:00 UTC on 12 August to 05:00 UTC on 13 August 2026. The sky is dark from 21:00 to 03:00.
final DateTime _nightStart = DateTime.utc(2026, 8, 12, 19);
final DateTime _nightEnd = DateTime.utc(2026, 8, 13, 5);
final DateTime _darkStart = DateTime.utc(2026, 8, 12, 21);
final DateTime _darkEnd = DateTime.utc(2026, 8, 13, 3);

/// The peak at midnight UTC, so the window (the peak plus or minus 12 hours) holds the whole night.
final CelestialEvent _shower = MeteorShowerFinder.eventFor(
  const MeteorShower(
    code: 'XTA',
    name: 'Test Shower A',
    activityStart: MeteorMonthDay(8, 1),
    activityEnd: MeteorMonthDay(8, 20),
    peakSolarLongitudeDegrees: 140,
    radiantRaDegrees: 45,
    radiantDecDegrees: 55,
  ),
  DateTime.utc(2026, 8, 13),
);

NightInterval get _night => NightInterval(
      civilDate: DateTime.utc(2026, 8, 12),
      frameStart: DateTime.utc(2026, 8, 12, 12),
      frameEnd: DateTime.utc(2026, 8, 13, 12),
      start: _nightStart,
      end: _nightEnd,
      hasSunset: true,
      hasSunrise: true,
    );

/// Hourly sky from 19:00 to 05:00, dark from 21:00 to 03:00, each hour with [limiting] as its limiting magnitude.
List<CatalogueSkyHour> _sky({double Function(DateTime)? limiting}) => <CatalogueSkyHour>[
      for (DateTime h = _nightStart; h.isBefore(_nightEnd); h = h.add(const Duration(hours: 1)))
        CatalogueSkyHour(
          start: h,
          dark: !h.isBefore(_darkStart) && h.isBefore(_darkEnd),
          sunAltitudeDegrees: !h.isBefore(_darkStart) && h.isBefore(_darkEnd) ? -30 : -10,
          limitingMagnitude: (limiting ?? (DateTime _) => 6.0)(h),
          cloudFraction: null,
        ),
    ];

/// A one-minute geometry from an hour before the night to an hour after, with the altitude [altitude] gives.
CatalogueVisibilityGeometry _geometry(double Function(DateTime) altitude) {
  const Duration step = Duration(minutes: 1);
  return CatalogueVisibilityGeometry(step: step, samples: <CatalogueGeometrySample>[
    for (DateTime t = _nightStart.subtract(const Duration(hours: 1));
        !t.isAfter(_nightEnd.add(const Duration(hours: 1)));
        t = t.add(step))
      CatalogueGeometrySample(t, altitude(t)),
  ]);
}

/// The radiant rising through the 20 degree limit at exactly [from], one degree a minute, 40 degrees at most.
double Function(DateTime) _risesAt(DateTime from) => (DateTime t) {
      final double degrees = 20 + t.difference(from).inMicroseconds / 6e7;
      return degrees > 40 ? 40 : degrees;
    };

/// The radiant setting through the 20 degree limit at exactly [at], one degree a minute.
double Function(DateTime) _setsAt(DateTime at) => (DateTime t) {
      final double degrees = 20 - t.difference(at).inMicroseconds / 6e7;
      return degrees > 40 ? 40 : degrees;
    };

EventVisibilityInput _input({
  CelestialEvent? event,
  bool noNight = false,
  double Function(DateTime)? altitude,
  double Function(DateTime)? limiting,
  List<CatalogueSkyHour>? hours,
  bool noSky = false,
  List<EventCloudHour> cloudHours = const <EventCloudHour>[],
  DateTime? reference,
  CatalogueVisibilityCause? geometryCause,
  List<CatalogueVisibilityGeometry>? geometries,
}) =>
    EventVisibilityInput(
      event: event ?? _shower,
      night: noNight ? null : _night,
      noNight: noNight,
      skyHours: noSky ? null : (hours ?? _sky(limiting: limiting)),
      skyCause: noSky ? CatalogueVisibilityCause.skyUnavailable : null,
      geometries: geometries ?? <CatalogueVisibilityGeometry>[_geometry(altitude ?? (DateTime _) => 40)],
      geometryCause: geometryCause,
      cloudHours: cloudHours,
      reference: reference ?? _nightStart,
    );

List<EventCloudHour> _cloud(double? Function(DateTime) fraction) => <EventCloudHour>[
      for (DateTime h = _nightStart; h.isBefore(_nightEnd); h = h.add(const Duration(hours: 1)))
        EventCloudHour(start: h, cloudFraction: fraction(h)),
    ];

EventVisibility _rate(EventVisibilityInput input) => evaluateEventVisibility(input);

/// The result when the radiant rises through the limit with [upFor] of the dark time (six hours) left.
EventVisibility _withRadiantUpFor(Duration upFor) => _rate(_input(altitude: _risesAt(_darkEnd.subtract(upFor))));

void main() {
  group('registry and constants', () {
    test('the meteor shower type has its own rule', () {
      expect(eventVisibilityRuleFor(EventType.meteorShower), isA<MeteorShowerRule>());
    });

    test('the proposals are the ones the owner accepted', () {
      expect(kMeteorMinRadiantAltitudeDegrees, 20);
      expect(kMeteorMinLimitingMagnitude, 5);
      expect(kMeteorExcellentShare, 0.75);
      expect(kMeteorGoodShare, 0.50);
      expect(kMeteorFairShare, 0.25);
      expect(kMeteorPoorShare, 0.10);
    });

    test('a share maps to a tier at and just under each threshold', () {
      expect(meteorTierForShare(1), CatalogueVisibilityTier.excellent);
      expect(meteorTierForShare(0.75), CatalogueVisibilityTier.excellent);
      expect(meteorTierForShare(0.7499), CatalogueVisibilityTier.good);
      expect(meteorTierForShare(0.50), CatalogueVisibilityTier.good);
      expect(meteorTierForShare(0.4999), CatalogueVisibilityTier.fair);
      expect(meteorTierForShare(0.25), CatalogueVisibilityTier.fair);
      expect(meteorTierForShare(0.2499), CatalogueVisibilityTier.poor);
      expect(meteorTierForShare(0.10), CatalogueVisibilityTier.poor);
      expect(meteorTierForShare(0.0999), CatalogueVisibilityTier.veryPoor);
      expect(meteorTierForShare(0.0001), CatalogueVisibilityTier.veryPoor);
      expect(meteorTierForShare(0), isNull);
      expect(meteorTierForShare(double.nan), isNull);
    });
  });

  group('a high radiant on a dark, clear night', () {
    test('rates at the top tier over exactly the dark hours', () {
      final EventVisibility result = _rate(_input());
      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibility v = result.visibility!;
      expect(v.tier, CatalogueVisibilityTier.excellent);
      expect(v.usableWindows, hasLength(1));
      expect(v.usableWindows.single.start, _darkStart);
      expect(v.usableWindows.single.end, _darkEnd);
      expect(v.window, v.usableWindows.single);
      expect(v.usableDuration, const Duration(hours: 6));
    });

    test('a missing forecast keeps the clear tier and says the clouds are not included, never Too cloudy', () {
      final CatalogueVisibility none = _rate(_input()).visibility!;
      expect(none.status, CatalogueVisibilityStatus.rated);
      expect(none.cloudIncluded, isFalse);
      // Hours the forecast does not cover (null fractions) read the same way.
      final CatalogueVisibility uncovered = _rate(_input(cloudHours: _cloud((DateTime _) => null))).visibility!;
      expect(uncovered.status, CatalogueVisibilityStatus.rated);
      expect(uncovered.cloudIncluded, isFalse);
      expect(uncovered.tier, CatalogueVisibilityTier.excellent);
    });

    test('forecast cloud within the usable limit keeps the tier, with clouds included', () {
      final CatalogueVisibility v = _rate(_input(cloudHours: _cloud((DateTime _) => 0.1))).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.cloudIncluded, isTrue);
      expect(v.tier, CatalogueVisibilityTier.excellent);
    });

    test('forecast cloud over every counted hour is Too cloudy, with clouds included', () {
      final EventVisibility result = _rate(_input(cloudHours: _cloud((DateTime _) => 0.95)));
      expect(result.status, EventVisibilityStatus.tooCloudy);
      expect(result.visibility!.cloudIncluded, isTrue);
    });

    test('cloud over some of the dark hours lowers the share and so the tier', () {
      final DateTime clearUntil = DateTime.utc(2026, 8, 12, 23);
      final CatalogueVisibility v =
          _rate(_input(cloudHours: _cloud((DateTime h) => h.isBefore(clearUntil) ? 0.1 : 0.95))).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      // Two of six dark hours are clear: a third, which is Fair.
      expect(v.usableDuration, const Duration(hours: 2));
      expect(v.tier, CatalogueVisibilityTier.fair);
      expect(v.usableWindows.single.end, clearUntil);
      expect(v.cloudIncluded, isTrue);
    });

    test('cloud over the hours the radiant is down does not count against the night', () {
      // The radiant is only up from 23:00; cloud before it is irrelevant.
      final DateTime radiantUp = DateTime.utc(2026, 8, 12, 23);
      final CatalogueVisibility v = _rate(_input(
        altitude: _risesAt(radiantUp),
        cloudHours: _cloud((DateTime h) => h.isBefore(radiantUp) ? 0.95 : 0.1),
      )).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.usableDuration, const Duration(hours: 4));
      expect(v.tier, CatalogueVisibilityTier.good);
    });
  });

  group('the radiant altitude', () {
    test('a radiant below the minimum all night is Not visible', () {
      final EventVisibility result = _rate(_input(altitude: (DateTime _) => 19.9));
      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.visibility, isNull);
    });

    test('a radiant at exactly the minimum counts', () {
      final EventVisibility result = _rate(_input(altitude: (DateTime _) => 20));
      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.usableDuration, const Duration(hours: 6));
    });

    test('a radiant that rises or sets through the limit counts only the time above it', () {
      final DateTime rises = DateTime.utc(2026, 8, 13);
      final CatalogueVisibility up = _rate(_input(altitude: _risesAt(rises))).visibility!;
      expect(up.usableDuration, const Duration(hours: 3));
      expect(up.usableWindows.single.start, rises);
      expect(up.usableWindows.single.end, _darkEnd);
      final CatalogueVisibility down = _rate(_input(altitude: _setsAt(rises))).visibility!;
      expect(down.usableDuration, const Duration(hours: 3));
      expect(down.usableWindows.single.start, _darkStart);
      expect(down.usableWindows.single.end, rises);
    });

    test('a radiant that is up only in the twilight, outside the dark hours, is Not visible', () {
      // Up only after 03:00, when the sky is no longer dark.
      final EventVisibility result = _rate(_input(altitude: _risesAt(_darkEnd)));
      expect(result.status, EventVisibilityStatus.notVisible);
    });
  });

  group('the sky', () {
    test('a bright Moon (a limiting magnitude under 5.0 every dark hour) is Not visible', () {
      final EventVisibility result = _rate(_input(limiting: (DateTime _) => 4.9));
      expect(result.status, EventVisibilityStatus.notVisible);
    });

    test('a limiting magnitude of exactly 5.0 counts', () {
      final EventVisibility result = _rate(_input(limiting: (DateTime _) => 5));
      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.tier, CatalogueVisibilityTier.excellent);
    });

    test('the Moon rising spoils the later hours: the share is of the whole dark time', () {
      // The limiting magnitude falls below 5.0 from 00:00 on, so three of the six dark hours count.
      final DateTime moonUp = DateTime.utc(2026, 8, 13);
      final CatalogueVisibility v = _rate(_input(limiting: (DateTime h) => h.isBefore(moonUp) ? 6.2 : 4.5)).visibility!;
      expect(v.usableDuration, const Duration(hours: 3));
      expect(v.tier, CatalogueVisibilityTier.good);
    });

    test('an hour that is not dark never counts, however high the radiant', () {
      final List<CatalogueSkyHour> allTwilight = <CatalogueSkyHour>[
        for (final CatalogueSkyHour h in _sky())
          CatalogueSkyHour(
              start: h.start, dark: false, sunAltitudeDegrees: -12, limitingMagnitude: 6, cloudFraction: null),
      ];
      expect(_rate(_input(hours: allTwilight)).status, EventVisibilityStatus.notVisible);
    });

    test('no sky is unavailable with the cause, never a verdict', () {
      final EventVisibility result = _rate(_input(noSky: true));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.skyUnavailable);
    });
  });

  group('the share tiers', () {
    test('75 percent of the dark time is Excellent and a minute short of it is Good', () {
      expect(_withRadiantUpFor(const Duration(hours: 4, minutes: 30)).visibility!.tier, CatalogueVisibilityTier.excellent);
      expect(_withRadiantUpFor(const Duration(hours: 4, minutes: 29)).visibility!.tier, CatalogueVisibilityTier.good);
    });

    test('50 percent is Good and a minute short of it is Fair', () {
      expect(_withRadiantUpFor(const Duration(hours: 3)).visibility!.tier, CatalogueVisibilityTier.good);
      expect(_withRadiantUpFor(const Duration(hours: 2, minutes: 59)).visibility!.tier, CatalogueVisibilityTier.fair);
    });

    test('25 percent is Fair and a minute short of it is Poor', () {
      expect(_withRadiantUpFor(const Duration(hours: 1, minutes: 30)).visibility!.tier, CatalogueVisibilityTier.fair);
      expect(_withRadiantUpFor(const Duration(hours: 1, minutes: 29)).visibility!.tier, CatalogueVisibilityTier.poor);
    });

    test('10 percent is Poor and under it is Very poor', () {
      expect(_withRadiantUpFor(const Duration(minutes: 36)).visibility!.tier, CatalogueVisibilityTier.poor);
      expect(_withRadiantUpFor(const Duration(minutes: 35)).visibility!.tier, CatalogueVisibilityTier.veryPoor);
      expect(_withRadiantUpFor(const Duration(minutes: 1)).visibility!.tier, CatalogueVisibilityTier.veryPoor);
    });

    test('the share is of the dark time inside the window, not of the whole night', () {
      // A window of 23:00 to 05:00 holds four dark hours (23:00 to 03:00); the radiant is up for all of them.
      final CelestialEvent narrow = CelestialEvent.multiNight(
        id: 'narrow',
        type: EventType.meteorShower,
        name: 'Test Shower A',
        occurrenceUtc: DateTime.utc(2026, 8, 13),
        startUtc: DateTime.utc(2026, 8, 12, 23),
        endUtc: DateTime.utc(2026, 8, 13, 5),
        targets: const <EventTarget>[FixedEventTarget('Test Shower A', 45, 55)],
      );
      final CatalogueVisibility v = _rate(_input(event: narrow)).visibility!;
      expect(v.tier, CatalogueVisibilityTier.excellent);
      expect(v.usableDuration, const Duration(hours: 4));
    });
  });

  group('time and the other outcomes', () {
    test('a reference inside the dark time rates what is left, with the window under way', () {
      final CatalogueVisibility v = _rate(_input(reference: DateTime.utc(2026, 8, 13, 1))).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.usableDuration, const Duration(hours: 2));
      expect(v.windowOngoing, isTrue);
    });

    test('a reference after the last qualifying hour is Ended', () {
      final EventVisibility result = _rate(_input(reference: DateTime.utc(2026, 8, 13, 4)));
      expect(result.status, EventVisibilityStatus.ended);
      expect(result.visibility!.endedAt, _darkEnd);
    });

    test('a frame with no night has no verdict', () {
      expect(_rate(_input(noNight: true)).status, EventVisibilityStatus.noNight);
    });

    test('a window that never meets the night is Not visible', () {
      final CelestialEvent faraway = MeteorShowerFinder.eventFor(
        const MeteorShower(
          code: 'XTA',
          name: 'Test Shower A',
          activityStart: MeteorMonthDay(8, 1),
          activityEnd: MeteorMonthDay(8, 20),
          peakSolarLongitudeDegrees: 140,
          radiantRaDegrees: 45,
          radiantDecDegrees: 55,
        ),
        DateTime.utc(2026, 8, 20),
      );
      expect(_rate(_input(event: faraway)).status, EventVisibilityStatus.notVisible);
    });

    test('an informational event is never rated by this rule', () {
      final CelestialEvent plain = CelestialEvent.informational(
          id: 'i', type: EventType.meteorShower, name: 'x', occurrenceUtc: DateTime.utc(2026, 8, 13));
      expect(const MeteorShowerRule().evaluate(_input(event: plain)).status, EventVisibilityStatus.informational);
    });

    test('a geometry that failed carries its cause, and a gap in the radiant altitude is never bridged', () {
      final EventVisibility failed = _rate(_input(geometryCause: CatalogueVisibilityCause.calculationFailed));
      expect(failed.status, EventVisibilityStatus.unavailable);
      expect(failed.cause, CatalogueVisibilityCause.calculationFailed);

      final CatalogueVisibilityGeometry gappy = CatalogueVisibilityGeometry(
        step: const Duration(minutes: 1),
        samples: <CatalogueGeometrySample>[
          CatalogueGeometrySample(_nightStart.subtract(const Duration(hours: 1)), 40),
          CatalogueGeometrySample(_nightEnd.add(const Duration(hours: 1)), 40),
        ],
      );
      final EventVisibility gap = _rate(_input(geometries: <CatalogueVisibilityGeometry>[gappy]));
      expect(gap.status, EventVisibilityStatus.unavailable);
      expect(gap.cause, CatalogueVisibilityCause.calculationFailed);
      expect(_rate(_input(geometries: const <CatalogueVisibilityGeometry>[])).cause, CatalogueVisibilityCause.calculationFailed);
    });

    test('an event that does not look at one fixed radiant is not rated', () {
      final CelestialEvent body = CelestialEvent.multiNight(
        id: 'body',
        type: EventType.meteorShower,
        name: 'x',
        occurrenceUtc: DateTime.utc(2026, 8, 13),
        startUtc: DateTime.utc(2026, 8, 12, 12),
        endUtc: DateTime.utc(2026, 8, 13, 12),
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.moon)],
      );
      final EventVisibility result = _rate(_input(event: body));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
    });
  });
}
