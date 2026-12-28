// What this tests: the rule that rates a bounded lunar eclipse on how much of its fixed contact interval is
// observable (Phase 19 plan 20; owner decisions OQ-6 and OQ-4C in 19-OWNER-DECISIONS.md). The events are the
// reference eclipses of docs/data/events-eclipse-reference.json, so the contact instants are real; the
// observer's night, the Moon's altitude and the forecast cloud are scripted and made up. Fixture behaviour
// only: nothing here was compared with an observation or a provider answer.
//
// The thresholds under test are labelled proposals the owner accepted: the Moon at least 5 degrees up, and
// shares of 90, 60, 30 and 10 percent of the contact interval for Excellent, Good, Fair and Poor.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import 'package:astr/features/events/data/finders/lunar_eclipse_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:astr/features/events/domain/entities/event_visibility.dart';
import 'package:astr/features/events/domain/logic/eclipse_visibility_rule.dart';
import 'package:astr/features/events/domain/logic/event_ownership.dart';
import 'package:astr/features/events/domain/logic/event_visibility_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

DateTime _utc(String value) => DateTime.parse(value);

/// The reference eclipse of one type, as the finder's own event, built from the fixture's contact instants.
LunarEclipse _reference(String type) {
  final Map<String, dynamic> fixture =
      jsonDecode(File('docs/data/events-eclipse-reference.json').readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> entry = (fixture['lunarEclipses'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> e) => e['type'] == type);
  final Map<String, dynamic> contacts = entry['contacts'] as Map<String, dynamic>;
  DateTime? at(String name) => contacts[name] == null ? null : _utc(contacts[name] as String);
  return LunarEclipse(
    kind: LunarEclipseKind.values.firstWhere((LunarEclipseKind k) => k.name == type),
    greatestUtc: _utc(entry['greatestUtc'] as String),
    p1Utc: at('P1')!,
    u1Utc: at('U1'),
    u2Utc: at('U2'),
    u3Utc: at('U3'),
    u4Utc: at('U4'),
    p4Utc: at('P4')!,
    penumbralMagnitude: (entry['penumbralMagnitude'] as num).toDouble(),
    umbralMagnitude: (entry['umbralMagnitude'] as num).toDouble(),
  );
}

/// A scripted night around [event]: 3 hours before its window to 3 hours after (the Sun is down), unless
/// [start] or [end] say otherwise.
NightInterval _night(CelestialEvent event, {DateTime? start, DateTime? end}) {
  final DateTime s = start ?? event.allowedStartUtc!.subtract(const Duration(hours: 3));
  final DateTime e = end ?? event.allowedEndUtc!.add(const Duration(hours: 3));
  return NightInterval(
    civilDate: DateTime.utc(s.year, s.month, s.day),
    frameStart: s.subtract(const Duration(hours: 6)),
    frameEnd: e.add(const Duration(hours: 6)),
    start: s,
    end: e,
    hasSunset: true,
    hasSunrise: true,
  );
}

/// A one-minute geometry covering [start] to [end] with the altitude [altitude] gives.
CatalogueVisibilityGeometry _geometry(DateTime start, DateTime end, double Function(DateTime) altitude) {
  const Duration step = Duration(minutes: 1);
  return CatalogueVisibilityGeometry(step: step, samples: <CatalogueGeometrySample>[
    for (DateTime t = start; !t.isAfter(end); t = t.add(step)) CatalogueGeometrySample(t, altitude(t)),
  ]);
}

/// The Moon at [high] degrees from [from] on, rising through the 5 degree limit at exactly [from]
/// (one degree a minute), and 4 degrees low before it.
double Function(DateTime) _risesAt(DateTime from, {double high = 40}) => (DateTime t) {
      final double degrees = 5 + t.difference(from).inMicroseconds / 6e7;
      return degrees > high ? high : degrees;
    };

/// The Moon setting through the 5 degree limit at exactly [at], one degree a minute.
double Function(DateTime) _setsAt(DateTime at, {double high = 40}) => (DateTime t) {
      final double degrees = 5 - t.difference(at).inMicroseconds / 6e7;
      return degrees > high ? high : degrees;
    };

EventVisibilityInput _input(
  CelestialEvent event, {
  NightInterval? night,
  bool noNight = false,
  double Function(DateTime)? altitude,
  List<EventCloudHour> cloudHours = const <EventCloudHour>[],
  DateTime? reference,
  CatalogueVisibilityCause? geometryCause,
  List<CatalogueVisibilityGeometry>? geometries,
}) {
  final NightInterval n = night ?? _night(event);
  return EventVisibilityInput(
    event: event,
    night: noNight ? null : n,
    noNight: noNight,
    geometries: geometries ??
        <CatalogueVisibilityGeometry>[
          _geometry(n.start.subtract(const Duration(hours: 1)), n.end.add(const Duration(hours: 1)),
              altitude ?? (DateTime _) => 40),
        ],
    geometryCause: geometryCause,
    cloudHours: cloudHours,
    reference: reference ?? n.start,
  );
}

/// Forecast hours (on the hour) covering [start] to [end], each with the cloud [fraction] gives.
List<EventCloudHour> _cloud(DateTime start, DateTime end, double? Function(DateTime) fraction) {
  final List<EventCloudHour> hours = <EventCloudHour>[];
  for (DateTime h = DateTime.utc(start.year, start.month, start.day, start.hour);
      h.isBefore(end);
      h = h.add(const Duration(hours: 1))) {
    hours.add(EventCloudHour(start: h, cloudFraction: fraction(h)));
  }
  return hours;
}

void main() {
  final CelestialEvent total = LunarEclipseFinder.eventFor(_reference('total'));
  final CelestialEvent partial = LunarEclipseFinder.eventFor(_reference('partial'));
  final CelestialEvent penumbral = LunarEclipseFinder.eventFor(_reference('penumbral'));

  group('registry', () {
    test('eventVisibilityRuleFor maps a lunar eclipse to the eclipse rule', () {
      expect(eventVisibilityRuleFor(EventType.lunarEclipse), isA<EclipseVisibilityRule>());
      expect(eventVisibilityRuleFor(EventType.conjunction), isNot(isA<EclipseVisibilityRule>()));
    });

    test('the window of each eclipse is the umbral contacts, or the penumbral ones for a penumbral eclipse', () {
      expect(total.allowedStartUtc, _reference('total').u1Utc);
      expect(total.allowedEndUtc, _reference('total').u4Utc);
      expect(partial.allowedStartUtc, _reference('partial').u1Utc);
      expect(penumbral.allowedStartUtc, _reference('penumbral').p1Utc);
      expect(penumbral.allowedEndUtc, _reference('penumbral').p4Utc);
    });
  });

  group('the proposals', () {
    test('the owner-accepted values', () {
      expect(kEclipseMinAltitudeDegrees, 5);
      expect(kEclipseExcellentShare, 0.90);
      expect(kEclipseGoodShare, 0.60);
      expect(kEclipseFairShare, 0.30);
      expect(kEclipsePoorShare, 0.10);
    });

    test('a share maps to a tier at and just under each threshold', () {
      expect(eclipseTierForShare(1), CatalogueVisibilityTier.excellent);
      expect(eclipseTierForShare(0.90), CatalogueVisibilityTier.excellent);
      expect(eclipseTierForShare(0.8999), CatalogueVisibilityTier.good);
      expect(eclipseTierForShare(0.60), CatalogueVisibilityTier.good);
      expect(eclipseTierForShare(0.5999), CatalogueVisibilityTier.fair);
      expect(eclipseTierForShare(0.30), CatalogueVisibilityTier.fair);
      expect(eclipseTierForShare(0.2999), CatalogueVisibilityTier.poor);
      expect(eclipseTierForShare(0.10), CatalogueVisibilityTier.poor);
      expect(eclipseTierForShare(0.0999), CatalogueVisibilityTier.veryPoor);
      expect(eclipseTierForShare(0.0001), CatalogueVisibilityTier.veryPoor);
      expect(eclipseTierForShare(0), isNull);
    });
  });

  group('a total eclipse with the Moon high for the whole contact interval', () {
    test('rates at the top tier on exactly the contact interval', () {
      final EventVisibility result = evaluateEventVisibility(_input(total));
      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibility v = result.visibility!;
      expect(v.tier, CatalogueVisibilityTier.excellent);
      expect(v.usableWindows, hasLength(1));
      expect(v.usableWindows.single.start, total.allowedStartUtc);
      expect(v.usableWindows.single.end, total.allowedEndUtc);
      expect(v.window, v.usableWindows.single);
      expect(v.usableDuration, total.allowedEndUtc!.difference(total.allowedStartUtc!));
    });

    test('a missing forecast keeps the clear tier and says the clouds are not included, never Too cloudy', () {
      final EventVisibility result = evaluateEventVisibility(_input(total));
      expect(result.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(result.visibility!.cloudIncluded, isFalse);
      // Hours the forecast does not cover (null fractions) read the same way.
      final EventVisibility uncovered = evaluateEventVisibility(_input(total,
          cloudHours: _cloud(total.allowedStartUtc!, total.allowedEndUtc!, (DateTime _) => null)));
      expect(uncovered.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(uncovered.visibility!.cloudIncluded, isFalse);
      expect(uncovered.visibility!.tier, CatalogueVisibilityTier.excellent);
    });

    test('forecast cloud within the usable limit over the whole interval keeps the tier with clouds included', () {
      final EventVisibility result = evaluateEventVisibility(_input(total,
          cloudHours: _cloud(total.allowedStartUtc!, total.allowedEndUtc!, (DateTime _) => 0.1)));
      expect(result.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(result.visibility!.cloudIncluded, isTrue);
      expect(result.visibility!.tier, CatalogueVisibilityTier.excellent);
    });

    test('forecast cloud over the whole interval is Too cloudy, with clouds included', () {
      final EventVisibility result = evaluateEventVisibility(_input(total,
          cloudHours: _cloud(total.allowedStartUtc!, total.allowedEndUtc!, (DateTime _) => 0.95)));
      expect(result.status, EventVisibilityStatus.tooCloudy);
      expect(result.visibility!.status, CatalogueVisibilityStatus.tooCloudy);
      expect(result.visibility!.cloudIncluded, isTrue);
    });

    test('cloud over some hours lowers the observable share and so the tier', () {
      final DateTime start = total.allowedStartUtc!;
      final DateTime end = total.allowedEndUtc!;
      // The total eclipse's umbral phase is about 3.5 hours; cloud every hour from the second on.
      final DateTime firstClear = DateTime.utc(start.year, start.month, start.day, start.hour + 1);
      final EventVisibility result = evaluateEventVisibility(_input(total,
          cloudHours: _cloud(start, end, (DateTime h) => h.isBefore(firstClear) ? 0.1 : 0.95)));
      final CatalogueVisibility v = result.visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      final double share = v.usableDuration.inMilliseconds / end.difference(start).inMilliseconds;
      expect(share, lessThan(0.5));
      expect(v.tier, eclipseTierForShare(share));
      expect(v.cloudIncluded, isTrue);
      expect(v.usableWindows.single.end, firstClear);
    });
  });

  group('the Moon below the minimum altitude', () {
    test('below 5 degrees for the whole interval is Not visible with no window', () {
      final EventVisibility result = evaluateEventVisibility(_input(total, altitude: (DateTime _) => 4.9));
      // The same no-opportunity result a window that never meets the night gives: no science, no window.
      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.science, isNull);
      expect(result.visibility, isNull);
    });

    test('the Moon below 5 degrees for part of the interval is rated on the rest', () {
      final DateTime rises = total.allowedStartUtc!.add(const Duration(minutes: 30));
      final CatalogueVisibility v = evaluateEventVisibility(_input(total, altitude: _risesAt(rises))).visibility!;
      expect(v.usableWindows.single.start, rises);
    });

    test('exactly 5 degrees counts as observable', () {
      final EventVisibility result = evaluateEventVisibility(_input(total, altitude: (DateTime _) => 5));
      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.tier, CatalogueVisibilityTier.excellent);
    });
  });

  group('part of the contact interval observable', () {
    DateTime atShare(CelestialEvent event, double share) {
      final DateTime start = event.allowedStartUtc!;
      final Duration length = event.allowedEndUtc!.difference(start);
      return start.add(Duration(milliseconds: (length.inMilliseconds * (1 - share)).round()));
    }

    test('the Moon rising halfway through gives the share of the second half', () {
      final DateTime rises = atShare(total, 0.5);
      final CatalogueVisibility v = evaluateEventVisibility(_input(total, altitude: _risesAt(rises))).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.tier, CatalogueVisibilityTier.fair);
      expect(v.usableWindows.single.start, rises);
      expect(v.usableWindows.single.end, total.allowedEndUtc);
    });

    test('each tier follows its share of the whole contact interval, not of what is observable', () {
      final Map<double, CatalogueVisibilityTier> expected = <double, CatalogueVisibilityTier>{
        0.95: CatalogueVisibilityTier.excellent,
        0.75: CatalogueVisibilityTier.good,
        0.45: CatalogueVisibilityTier.fair,
        0.20: CatalogueVisibilityTier.poor,
        0.05: CatalogueVisibilityTier.veryPoor,
      };
      for (final MapEntry<double, CatalogueVisibilityTier> entry in expected.entries) {
        final DateTime rises = atShare(partial, entry.key);
        final CatalogueVisibility v =
            evaluateEventVisibility(_input(partial, altitude: _risesAt(rises))).visibility!;
        expect(v.tier, entry.value, reason: 'share ${entry.key}');
      }
    });

    test('the Moon setting during the interval is rated on the first part', () {
      final DateTime sets = atShare(penumbral, 0.3);
      final CatalogueVisibility v = evaluateEventVisibility(_input(penumbral, altitude: _setsAt(sets))).visibility!;
      expect(v.tier, CatalogueVisibilityTier.good);
      expect(v.usableWindows.single.start, penumbral.allowedStartUtc);
      expect(v.usableWindows.single.end, sets);
    });

    test('a night that covers only part of the interval rates the part inside the night', () {
      final DateTime start = penumbral.allowedStartUtc!;
      final Duration length = penumbral.allowedEndUtc!.difference(start);
      // The night begins 40 percent of the way in.
      final DateTime nightStart = start.add(Duration(milliseconds: (length.inMilliseconds * 0.4).round()));
      final NightInterval night = _night(penumbral, start: nightStart);
      final CatalogueVisibility v = evaluateEventVisibility(_input(penumbral, night: night)).visibility!;
      expect(v.tier, CatalogueVisibilityTier.good, reason: '60 percent of the interval is inside the night');
      expect(v.usableWindows.single.start, nightStart);
    });

    test('an interval that never meets the night has no opportunity', () {
      final NightInterval night = _night(total,
          start: total.allowedEndUtc!.add(const Duration(hours: 1)),
          end: total.allowedEndUtc!.add(const Duration(hours: 9)));
      final EventVisibility result = evaluateEventVisibility(_input(total, night: night));
      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.science, isNull);
    });
  });

  group('the reference instant', () {
    test('during the eclipse the window is ongoing; the rating is of what is left', () {
      final DateTime middle = total.occurrenceUtc;
      final CatalogueVisibility v = evaluateEventVisibility(_input(total, reference: middle)).visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.windowOngoing, isTrue);
      expect(v.usableWindows.single.start, middle);
      expect(v.usableWindows.single.end, total.allowedEndUtc);
    });

    test('after the last contact the eclipse has Ended', () {
      final CatalogueVisibility v = evaluateEventVisibility(
              _input(total, reference: total.allowedEndUtc!.add(const Duration(minutes: 5))))
          .visibility!;
      expect(v.status, CatalogueVisibilityStatus.ended);
      expect(v.endedAt, total.allowedEndUtc);
    });

    test('re-projecting at another reference moves the words without asking again', () {
      final EventVisibility early = evaluateEventVisibility(_input(total));
      final EventVisibility late = early.at(total.allowedEndUtc!.add(const Duration(minutes: 1)));
      expect(early.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(late.visibility!.status, CatalogueVisibilityStatus.ended);
      expect(late.science, same(early.science));
    });
  });

  group('evidence that is missing is named, not guessed', () {
    test('a geometry that fails is unavailable with its own cause', () {
      final EventVisibility result = evaluateEventVisibility(
          _input(total, geometries: const <CatalogueVisibilityGeometry>[],
              geometryCause: CatalogueVisibilityCause.unsupportedPosition));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
    });

    test('a geometry with a gap longer than its step is a failed calculation', () {
      final NightInterval night = _night(total);
      final List<CatalogueGeometrySample> samples = <CatalogueGeometrySample>[
        CatalogueGeometrySample(night.start.subtract(const Duration(hours: 1)), 40),
        CatalogueGeometrySample(night.end.add(const Duration(hours: 1)), 40),
      ];
      final EventVisibility result = evaluateEventVisibility(_input(total,
          night: night,
          geometries: <CatalogueVisibilityGeometry>[
            CatalogueVisibilityGeometry(step: const Duration(minutes: 15), samples: samples),
          ]));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.calculationFailed);
    });

    test('a geometry that does not cover the interval is a failed calculation', () {
      final NightInterval night = _night(total);
      final EventVisibility result = evaluateEventVisibility(_input(total,
          night: night,
          geometries: <CatalogueVisibilityGeometry>[
            _geometry(night.start, night.start.add(const Duration(hours: 1)), (DateTime _) => 40),
          ]));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.calculationFailed);
    });

    test('an eclipse with no target is unavailable', () {
      final CelestialEvent bare = CelestialEvent.bounded(
        id: 'lunar-eclipse-bare',
        type: EventType.lunarEclipse,
        name: 'Total Lunar Eclipse',
        occurrenceUtc: total.occurrenceUtc,
        startUtc: total.allowedStartUtc!,
        endUtc: total.allowedEndUtc!,
      );
      final EventVisibility result = evaluateEventVisibility(_input(bare, geometries: const <CatalogueVisibilityGeometry>[]));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
    });
  });

  group('a frame with no night', () {
    test('keeps its no-night verdict when nothing says where the Moon is', () {
      final EventVisibility result = evaluateEventVisibility(EventVisibilityInput(
          event: total, noNight: true, reference: total.allowedStartUtc!));
      expect(result.status, EventVisibilityStatus.noNight);
    });

    test('is still evaluated by altitude alone when the altitude of the Moon is supplied', () {
      final DateTime start = total.allowedStartUtc!;
      final EventVisibility result = evaluateEventVisibility(EventVisibilityInput(
        event: total,
        noNight: true,
        geometries: <CatalogueVisibilityGeometry>[
          _geometry(start.subtract(const Duration(hours: 1)), total.allowedEndUtc!.add(const Duration(hours: 1)),
              (DateTime _) => 40),
        ],
        reference: start,
      ));
      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.tier, CatalogueVisibilityTier.excellent);
    });
  });

  // --- Solar eclipses (plan 19-34) ---------------------------------------------------------------------
  //
  // The events and the local first and last contacts are the reference's own (docs/data/
  // events-eclipse-reference.json, `solarEclipses`): a global event from its penumbral span and the contacts
  // of a fixed public place from `localCircumstances`. The Sun's altitude and the forecast cloud are
  // scripted and made up. The thresholds are the same owner-accepted proposals as for a lunar eclipse.
  group('a solar eclipse is rated on the local window of the place', () {
    final Map<String, dynamic> solarSection =
        (jsonDecode(File('docs/data/events-eclipse-reference.json').readAsStringSync())
            as Map<String, dynamic>)['solarEclipses'] as Map<String, dynamic>;

    Map<String, dynamic> global(String date) =>
        (solarSection['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
            (Map<String, dynamic> e) => (e['greatestUtc'] as String).startsWith(date));

    Map<String, dynamic> localCase(String date, String site) =>
        ((solarSection['localCircumstances'] as Map<String, dynamic>)['cases'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .firstWhere((Map<String, dynamic> c) =>
                (c['greatestUtc'] as String).startsWith(date) && c['site'] == site);

    CelestialEvent solarEvent(String date) {
      final Map<String, dynamic> g = global(date);
      return CelestialEvent.bounded(
        id: 'solar-eclipse-${g['type']}-$date',
        type: EventType.solarEclipse,
        name: 'Solar Eclipse',
        occurrenceUtc: _utc(g['greatestUtc'] as String),
        startUtc: _utc(g['penumbralFirstContactUtc'] as String),
        endUtc: _utc(g['penumbralLastContactUtc'] as String),
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.sun)],
      );
    }

    EventLocalWindow window(String date, String site) {
      final Map<String, dynamic> c = localCase(date, site);
      return EventLocalWindow(start: _utc(c['firstContactUtc'] as String), end: _utc(c['lastContactUtc'] as String));
    }

    // Reykjavik, the total eclipse of 2026-08-12 (about two hours of partial phases around a minute of
    // totality) and Madrid, the same eclipse seen at 99.95 percent.
    final CelestialEvent eclipse = solarEvent('2026-08-12');
    final EventLocalWindow reykjavik = window('2026-08-12', 'Reykjavik');

    EventVisibilityInput solarInput(
      CelestialEvent event, {
      EventLocalWindow? local,
      double Function(DateTime)? altitude,
      List<EventCloudHour> cloudHours = const <EventCloudHour>[],
      DateTime? reference,
      CatalogueVisibilityCause? geometryCause,
      CataloguePositionLimit? geometryLimit,
    }) {
      final EventLocalWindow? w = local;
      return EventVisibilityInput(
        event: event,
        // A daytime event: no night interval is given or needed, and the frame has none to offer.
        noNight: true,
        localWindow: w,
        geometries: w == null
            ? const <CatalogueVisibilityGeometry>[]
            : <CatalogueVisibilityGeometry>[
                _geometry(w.start.subtract(const Duration(hours: 1)), w.end.add(const Duration(hours: 1)),
                    altitude ?? (DateTime _) => 40),
              ],
        geometryCause: geometryCause,
        geometryLimit: geometryLimit,
        cloudHours: cloudHours,
        reference: reference ?? (w?.start ?? event.allowedStartUtc!).subtract(const Duration(hours: 1)),
      );
    }

    test('the registry maps a solar eclipse to the eclipse rule', () {
      expect(eventVisibilityRuleFor(EventType.solarEclipse), isA<EclipseVisibilityRule>());
    });

    test('a total eclipse with the Sun high for the whole local window rates at the top tier on that window', () {
      final EventVisibility result = evaluateEventVisibility(solarInput(eclipse, local: reykjavik));
      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibility v = result.visibility!;
      expect(v.tier, CatalogueVisibilityTier.excellent);
      expect(v.usableWindows.single.start, reykjavik.start);
      expect(v.usableWindows.single.end, reykjavik.end);
      expect(v.usableDuration, reykjavik.end.difference(reykjavik.start));
      // The window is the place's, not the global penumbral span (which is longer).
      expect(v.usableDuration, lessThan(eclipse.allowedEndUtc!.difference(eclipse.allowedStartUtc!)));
    });

    test('the night plays no part: the same eclipse is rated with or without a night interval', () {
      final NightInterval farNight = NightInterval(
        civilDate: DateTime.utc(2026, 8, 12),
        frameStart: DateTime.utc(2026, 8, 12, 12),
        frameEnd: DateTime.utc(2026, 8, 13, 12),
        start: DateTime.utc(2026, 8, 12, 22),
        end: DateTime.utc(2026, 8, 13, 4),
        hasSunset: true,
        hasSunrise: true,
      );
      final EventVisibilityInput base = solarInput(eclipse, local: reykjavik);
      final EventVisibility withNight = evaluateEventVisibility(EventVisibilityInput(
        event: eclipse,
        night: farNight,
        localWindow: reykjavik,
        geometries: base.geometries,
        reference: base.reference,
      ));
      expect(withNight.status, EventVisibilityStatus.rated);
      expect(withNight.visibility!.usableWindows.single.start, reykjavik.start);
    });

    test('the Sun below 5 degrees for the whole local window is Not visible with no window', () {
      final EventVisibility result =
          evaluateEventVisibility(solarInput(eclipse, local: reykjavik, altitude: (DateTime _) => 4.9));
      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.science, isNull);
      expect(result.visibility, isNull);
    });

    test('a window that ends after sunset is rated on the share before it', () {
      for (final (double, CatalogueVisibilityTier) share in <(double, CatalogueVisibilityTier)>[
        (0.95, CatalogueVisibilityTier.excellent),
        (0.75, CatalogueVisibilityTier.good),
        (0.45, CatalogueVisibilityTier.fair),
        (0.20, CatalogueVisibilityTier.poor),
        (0.05, CatalogueVisibilityTier.veryPoor),
      ]) {
        final DateTime sets = reykjavik.start.add(
            Duration(milliseconds: (reykjavik.end.difference(reykjavik.start).inMilliseconds * share.$1).round()));
        final CatalogueVisibility v =
            evaluateEventVisibility(solarInput(eclipse, local: reykjavik, altitude: _setsAt(sets))).visibility!;
        expect(v.tier, share.$2, reason: 'share ${share.$1}');
        expect(v.usableWindows.single.start, reykjavik.start);
        expect(v.usableWindows.single.end, sets);
      }
    });

    test('a Sun that rises during the window (low at its start) is rated on the part after it', () {
      final DateTime rises = reykjavik.start.add(const Duration(minutes: 30));
      final CatalogueVisibility v =
          evaluateEventVisibility(solarInput(eclipse, local: reykjavik, altitude: _risesAt(rises))).visibility!;
      expect(v.usableWindows.single.start, rises);
      expect(v.usableWindows.single.end, reykjavik.end);
    });

    test('usable cloud over the whole observable window is Too cloudy; some cloud lowers the share', () {
      final EventVisibility cloudy = evaluateEventVisibility(solarInput(eclipse,
          local: reykjavik, cloudHours: _cloud(reykjavik.start, reykjavik.end, (DateTime _) => 0.95)));
      expect(cloudy.status, EventVisibilityStatus.tooCloudy);
      expect(cloudy.visibility!.cloudIncluded, isTrue);

      final DateTime firstClear = DateTime.utc(reykjavik.start.year, reykjavik.start.month, reykjavik.start.day,
          reykjavik.start.hour + 1);
      final CatalogueVisibility partly = evaluateEventVisibility(solarInput(eclipse,
              local: reykjavik,
              cloudHours: _cloud(reykjavik.start, reykjavik.end, (DateTime h) => h.isBefore(firstClear) ? 0.1 : 0.95)))
          .visibility!;
      final double share =
          partly.usableDuration.inMilliseconds / reykjavik.end.difference(reykjavik.start).inMilliseconds;
      expect(partly.status, CatalogueVisibilityStatus.rated);
      expect(partly.tier, eclipseTierForShare(share));
      expect(partly.cloudIncluded, isTrue);
    });

    test('a missing daytime forecast keeps the clear tier with the clouds not included, never Too cloudy', () {
      final EventVisibility none = evaluateEventVisibility(solarInput(eclipse, local: reykjavik));
      expect(none.visibility!.status, CatalogueVisibilityStatus.rated);
      expect(none.visibility!.cloudIncluded, isFalse);
      expect(none.visibility!.tier, CatalogueVisibilityTier.excellent);
      final EventVisibility uncovered = evaluateEventVisibility(solarInput(eclipse,
          local: reykjavik, cloudHours: _cloud(reykjavik.start, reykjavik.end, (DateTime _) => null)));
      expect(uncovered.visibility!.cloudIncluded, isFalse);
      expect(uncovered.visibility!.tier, CatalogueVisibilityTier.excellent);
    });

    test('a place with no local eclipse is Not visible, whatever the Sun does', () {
      // Madrid on 2027-02-06 misses the penumbra by under a minute of arc (the reference records it).
      final CelestialEvent annular = solarEvent('2027-02-06');
      expect(localCase('2027-02-06', 'Madrid')['visible'], isFalse);
      final EventVisibility result = evaluateEventVisibility(solarInput(annular));
      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.science, isNull);
    });

    test('a date past the qualified Earth-rotation range is unavailable, with its limit, and no window is guessed', () {
      final EventVisibility result = evaluateEventVisibility(solarInput(eclipse,
          geometryCause: CatalogueVisibilityCause.unsupportedPosition,
          geometryLimit: CataloguePositionLimit.dateNotSupported));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
      expect(result.science!.limit, CataloguePositionLimit.dateNotSupported);
    });

    test('a Sun geometry that fails, has a gap or does not cover the window is unavailable, never a rating', () {
      final EventVisibility failed = evaluateEventVisibility(solarInput(eclipse,
          local: reykjavik,
          geometryCause: CatalogueVisibilityCause.calculationFailed,
          geometryLimit: CataloguePositionLimit.unavailable));
      expect(failed.status, EventVisibilityStatus.unavailable);
      expect(failed.cause, CatalogueVisibilityCause.calculationFailed);

      final EventVisibility short = evaluateEventVisibility(EventVisibilityInput(
        event: eclipse,
        noNight: true,
        localWindow: reykjavik,
        geometries: <CatalogueVisibilityGeometry>[
          _geometry(reykjavik.start, reykjavik.start.add(const Duration(minutes: 20)), (DateTime _) => 40),
        ],
        reference: reykjavik.start,
      ));
      expect(short.status, EventVisibilityStatus.unavailable);
      expect(short.cause, CatalogueVisibilityCause.calculationFailed);
    });

    test('a solar eclipse whose target is not the Sun is unavailable', () {
      final CelestialEvent moonOnly = CelestialEvent.bounded(
        id: 'solar-eclipse-moon-target',
        type: EventType.solarEclipse,
        name: 'Solar Eclipse',
        occurrenceUtc: eclipse.occurrenceUtc,
        startUtc: eclipse.allowedStartUtc!,
        endUtc: eclipse.allowedEndUtc!,
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.moon)],
      );
      final EventVisibility result = evaluateEventVisibility(solarInput(moonOnly, local: reykjavik));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
    });

    test('during the eclipse the window is ongoing and after the last contact it has Ended', () {
      final DateTime middle = DateTime.fromMillisecondsSinceEpoch(
          (reykjavik.start.millisecondsSinceEpoch + reykjavik.end.millisecondsSinceEpoch) ~/ 2,
          isUtc: true);
      final CatalogueVisibility during =
          evaluateEventVisibility(solarInput(eclipse, local: reykjavik, reference: middle)).visibility!;
      expect(during.windowOngoing, isTrue);
      expect(during.usableWindows.single.start, middle);
      final CatalogueVisibility after = evaluateEventVisibility(
              solarInput(eclipse, local: reykjavik, reference: reykjavik.end.add(const Duration(minutes: 5))))
          .visibility!;
      expect(after.status, CatalogueVisibilityStatus.ended);
      expect(after.endedAt, reykjavik.end);
    });

    test('a morning eclipse belongs to the frame that began the previous noon, and to that one only (OQ-4C)', () {
      tz_data.initializeTimeZones();
      final tz.Location zone = tz.getLocation('Atlantic/Reykjavik');
      // 2025-03-29: the greatest eclipse is before local noon (UTC+0 all year).
      final CelestialEvent morning = solarEvent('2025-03-29');
      expect(morning.occurrenceUtc.hour, lessThan(12));
      expect(eventsOwnedBy(<CelestialEvent>[morning], zone, DateTime.utc(2025, 3, 28), includeOverlap: true),
          <CelestialEvent>[morning]);
      expect(eventsOwnedBy(<CelestialEvent>[morning], zone, DateTime.utc(2025, 3, 29), includeOverlap: true),
          isEmpty);
      // An afternoon eclipse belongs to the frame that begins that day's noon.
      expect(eventsOwnedBy(<CelestialEvent>[eclipse], zone, DateTime.utc(2026, 8, 12), includeOverlap: true),
          <CelestialEvent>[eclipse]);
      expect(eventsOwnedBy(<CelestialEvent>[eclipse], zone, DateTime.utc(2026, 8, 11), includeOverlap: true),
          isEmpty);
    });
  });
}
