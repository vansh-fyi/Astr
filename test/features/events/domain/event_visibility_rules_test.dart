// What this tests: the pure rule layer that rates a celestial event on its real opportunity (Phase 19
// plan 14; CONTEXT "Evaluate visibility"). The real Phase 18 scorer runs underneath, unchanged; the sky
// hours and the geometry are scripted and every value is made up. Fixture behaviour only: nothing here
// was compared with an observation or a provider answer.
//
// The scripted night is 18:00 to 06:00 UTC on 2026-10-11, dark from 20:00 to 04:00 UTC.
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/events/domain/logic/meteor_shower_rule.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _utc(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 10, day, hour, minute);

final NightInterval _night = NightInterval(
  civilDate: DateTime.utc(2026, 10, 11),
  frameStart: _utc(11, 11),
  frameEnd: _utc(12, 11),
  start: _utc(11, 18),
  end: _utc(12, 6),
  hasSunset: true,
  hasSunrise: true,
);

List<CatalogueSkyHour> _sky({double? cloud = 0.1, double nelm = 6.0}) =>
    <CatalogueSkyHour>[
      for (int i = 0; i < 12; i++)
        CatalogueSkyHour(
          start: _utc(11, 18).add(Duration(hours: i)),
          dark: i >= 2 && i <= 9,
          sunAltitudeDegrees: i >= 2 && i <= 9 ? -30 : -5,
          limitingMagnitude: nelm,
          cloudFraction: cloud,
        ),
    ];

/// A geometry from [start] to [end] inclusive every [step], with the altitude [altitude] gives.
CatalogueVisibilityGeometry _geometry(
  DateTime start,
  DateTime end,
  double Function(DateTime) altitude, {
  Duration step = const Duration(minutes: 15),
}) =>
    CatalogueVisibilityGeometry(step: step, samples: <CatalogueGeometrySample>[
      for (DateTime t = start; !t.isAfter(end); t = t.add(step))
        CatalogueGeometrySample(t, altitude(t)),
    ]);

/// 50 degrees from [from] up to [to] and -10 outside it.
double Function(DateTime) _upBetween(DateTime from, DateTime to) =>
    (DateTime t) => !t.isBefore(from) && t.isBefore(to) ? 50 : -10;

CelestialEvent _conjunction({
  DateTime? occurrence,
  DateTime? notBefore,
  DateTime? notAfter,
  List<EventTarget>? targets,
}) =>
    CelestialEvent.instantWindow(
      id: 'conjunction-mars-jupiter',
      type: EventType.conjunction,
      name: 'Mars and Jupiter',
      occurrenceUtc: occurrence ?? _utc(11, 23),
      notBeforeUtc: notBefore,
      notAfterUtc: notAfter,
      targets: targets ??
          const <EventTarget>[
            BodyEventTarget(CelestialBody.mars),
            BodyEventTarget(CelestialBody.jupiter),
          ],
    );

const CatalogueVisibilityMagnitude _bright = CatalogueVisibilityMagnitude.visual(0);

EventVisibilityInput _input(
  CelestialEvent event, {
  List<CatalogueVisibilityGeometry>? geometries,
  List<CatalogueSkyHour>? sky,
  List<CatalogueVisibilityMagnitude>? magnitudes,
  NightInterval? night,
  bool noNight = false,
  DateTime? reference,
  CatalogueVisibilityCause? geometryCause,
}) =>
    EventVisibilityInput(
      event: event,
      night: noNight ? null : night ?? _night,
      noNight: noNight,
      skyHours: sky ?? _sky(),
      geometries: geometries ??
          <CatalogueVisibilityGeometry>[
            for (int i = 0; i < event.targets.length; i++)
              _geometry(_utc(11, 18), _utc(12, 6), (_) => 50),
          ],
      geometryCause: geometryCause,
      magnitudes: magnitudes ??
          <CatalogueVisibilityMagnitude>[
            for (int i = 0; i < event.targets.length; i++) _bright,
          ],
      reference: reference ?? _night.start,
    );

void main() {
  group('two targets and one allowed window', () {
    test('targets up together are rated on the common window only', () {
      final EventVisibility result = evaluateEventVisibility(_input(
        _conjunction(),
        geometries: <CatalogueVisibilityGeometry>[
          // Mars is up 22:00 to 24:00; Jupiter 21:00 to 01:00.
          _geometry(_utc(11, 18), _utc(12, 6), _upBetween(_utc(11, 22), _utc(12, 0))),
          _geometry(_utc(11, 18), _utc(12, 6), _upBetween(_utc(11, 21), _utc(12, 1))),
        ],
      ));

      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibility v = result.visibility!;
      expect(v.status, CatalogueVisibilityStatus.rated);
      expect(v.tier, CatalogueVisibilityTier.excellent);
      // The weakest band at each instant: Mars's 21:50 and 23:55 crossings, not Jupiter's wider window.
      expect(v.usableWindows.single.start, _utc(11, 21, 50));
      expect(v.usableWindows.single.end, _utc(11, 23, 55));
      expect(v.strongWindows.single.start, _utc(11, 21, 55));
      expect(v.strongWindows.single.end, _utc(11, 23, 50));
    });

    test('targets up at different times have no common window and read Not visible', () {
      final EventVisibility result = evaluateEventVisibility(_input(
        _conjunction(),
        geometries: <CatalogueVisibilityGeometry>[
          _geometry(_utc(11, 18), _utc(12, 6), _upBetween(_utc(11, 20), _utc(11, 22))),
          _geometry(_utc(11, 18), _utc(12, 6), _upBetween(_utc(12, 2), _utc(12, 4))),
        ],
      ));

      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.visibility!.status, CatalogueVisibilityStatus.notVisible);
      expect(result.visibility!.usableWindows, isEmpty);
    });

    test('the faintest target sets the magnitude margin', () {
      final CelestialEvent event = _conjunction();
      // With a 6.0 limit a magnitude-0 pair is strong; a magnitude-5.5 partner leaves a margin under 1, so
      // the same geometry is usable only.
      final EventVisibility result = evaluateEventVisibility(_input(
        event,
        magnitudes: const <CatalogueVisibilityMagnitude>[
          _bright,
          CatalogueVisibilityMagnitude.visual(5.5),
        ],
      ));

      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.strongDuration, Duration.zero);
      expect(result.visibility!.usableDuration, greaterThan(Duration.zero));
      expect(result.visibility!.tier, isNot(CatalogueVisibilityTier.excellent));
    });

    test('the clip trims a window that starts before the allowed start', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(11, 23, 30),
        notBefore: _utc(11, 23),
        notAfter: _utc(12, 0, 30),
      );
      expect(clipToAllowedWindow(event, _night),
          (start: _utc(11, 23), end: _utc(12, 0, 30)));

      // The geometry and the sky are handed over for the clip only.
      final EventVisibility result = evaluateEventVisibility(_input(
        event,
        geometries: <CatalogueVisibilityGeometry>[
          for (int i = 0; i < 2; i++) _geometry(_utc(11, 23), _utc(12, 0, 30), (_) => 50),
        ],
      ));

      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibilityWindow window = result.visibility!.window!;
      expect(window.start, _utc(11, 23));
      expect(window.end, _utc(12, 0, 30));
      expect(result.visibility!.usableDuration, const Duration(minutes: 90));
      expect(result.science!.nightStart, _utc(11, 23));
      expect(result.science!.nightEnd, _utc(12, 0, 30));
    });

    test('an after-midnight event keeps its window inside the night', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(12, 2),
        notBefore: _utc(12, 1),
        notAfter: _utc(12, 3),
      );

      final EventVisibility result = evaluateEventVisibility(_input(event));

      expect(result.status, EventVisibilityStatus.rated);
      final CatalogueVisibilityWindow window = result.visibility!.window!;
      expect(window.start, _utc(12, 1));
      expect(window.end, _utc(12, 3));
      expect(result.visibility!.tier, CatalogueVisibilityTier.excellent);
    });

    test('a window that runs past the night is cut at the night end', () {
      // The 12 hour half-width runs far past 06:00 and before 18:00; only the night is rated.
      final EventVisibility result = evaluateEventVisibility(_input(
        _conjunction(occurrence: _utc(12, 5)),
      ));

      expect(result.science!.nightStart, _utc(11, 18));
      expect(result.science!.nightEnd, _utc(12, 6));
      expect(result.status, EventVisibilityStatus.rated);
    });

    test('a passed occurrence with window remaining is rated from the reference forward', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(11, 23),
        notBefore: _utc(11, 22),
        notAfter: _utc(12, 3),
      );

      final EventVisibility midway =
          evaluateEventVisibility(_input(event, reference: _utc(12, 1)));
      expect(midway.status, EventVisibilityStatus.rated);
      expect(midway.visibility!.windowOngoing, isTrue);
      expect(midway.visibility!.usableDuration, const Duration(hours: 2));

      final EventVisibility after =
          evaluateEventVisibility(_input(event, reference: _utc(12, 4)));
      expect(after.status, EventVisibilityStatus.ended);
      expect(after.visibility!.endedAt, _utc(12, 3));
    });

    test('re-projecting at another reference does not repeat the classification', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(11, 23),
        notBefore: _utc(11, 22),
        notAfter: _utc(12, 3),
      );
      final EventVisibility first =
          evaluateEventVisibility(_input(event, reference: _utc(11, 22)));

      final EventVisibility later = first.at(_utc(12, 4));

      expect(later.status, EventVisibilityStatus.ended);
      expect(identical(later.science, first.science), isTrue);
      expect(first.at(_utc(11, 22)), first);
    });

    test('a daylight-only window is Not visible', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(11, 14),
        notBefore: _utc(11, 12),
        notAfter: _utc(11, 16),
      );
      expect(clipToAllowedWindow(event, _night), isNull);

      final EventVisibility result = evaluateEventVisibility(_input(event));

      expect(result.status, EventVisibilityStatus.notVisible);
      expect(result.science, isNull);
    });
  });

  group('frames with no night and informational events', () {
    test('a no-night frame gives a rateable event no verdict', () {
      final EventVisibility result =
          evaluateEventVisibility(_input(_conjunction(), noNight: true));
      expect(result.status, EventVisibilityStatus.noNight);
      expect(result.visibility, isNull);
    });

    test('an informational event is never rated, on a night or without one', () {
      final CelestialEvent equinox = CelestialEvent.informational(
        id: 'equinox-2026-09',
        type: EventType.equinox,
        name: 'September equinox',
        occurrenceUtc: _utc(11, 20),
      );

      final EventVisibility onNight = evaluateEventVisibility(_input(equinox));
      final EventVisibility noNight =
          evaluateEventVisibility(_input(equinox, noNight: true));

      expect(onNight.status, EventVisibilityStatus.informational);
      expect(onNight.science, isNull);
      expect(noNight.status, EventVisibilityStatus.informational);
    });
  });

  group('the outcomes the scorer keeps distinct', () {
    test('usable cloud over a clear opportunity is Too cloudy', () {
      final EventVisibility result =
          evaluateEventVisibility(_input(_conjunction(), sky: _sky(cloud: 1)));
      expect(result.status, EventVisibilityStatus.tooCloudy);
      expect(result.visibility!.cloudIncluded, isTrue);
    });

    test('a missing forecast is the clear-sky tier with the clouds not included, never Too cloudy', () {
      final EventVisibility result =
          evaluateEventVisibility(_input(_conjunction(), sky: _sky(cloud: null)));
      expect(result.status, EventVisibilityStatus.rated);
      expect(result.visibility!.cloudIncluded, isFalse);
    });

    test('a geometry that could not be calculated is unavailable with its own cause and limit', () {
      final EventVisibility result = evaluateEventVisibility(EventVisibilityInput(
        event: _conjunction(),
        night: _night,
        skyHours: _sky(),
        geometryCause: CatalogueVisibilityCause.unsupportedPosition,
        reference: _night.start,
      ));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedPosition);
    });

    test('an unknown brightness is unavailable, not rated', () {
      final EventVisibility result = evaluateEventVisibility(_input(
        _conjunction(),
        magnitudes: const <CatalogueVisibilityMagnitude>[
          _bright,
          CatalogueVisibilityMagnitude.unknown(),
        ],
      ));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unknownBrightness);
    });

    test('a sky that could not be built is unavailable with the sky cause', () {
      final EventVisibility result = evaluateEventVisibility(EventVisibilityInput(
        event: _conjunction(),
        night: _night,
        skyCause: CatalogueVisibilityCause.unavailableZone,
        geometries: <CatalogueVisibilityGeometry>[
          for (int i = 0; i < 2; i++) _geometry(_utc(11, 18), _utc(12, 6), (_) => 50),
        ],
        magnitudes: const <CatalogueVisibilityMagnitude>[_bright, _bright],
        reference: _night.start,
      ));
      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unavailableZone);
    });

    test('an event with no targets and an event that looks at the Sun are unavailable', () {
      final EventVisibility none = evaluateEventVisibility(
          _input(_conjunction(targets: const <EventTarget>[])));
      expect(none.cause, CatalogueVisibilityCause.unsupportedPosition);

      final EventVisibility sun = evaluateEventVisibility(_input(_conjunction(
          targets: const <EventTarget>[BodyEventTarget(CelestialBody.sun)])));
      expect(sun.cause, CatalogueVisibilityCause.unsupportedFamily);
    });
  });

  group('compositeGeometry', () {
    test('is the pointwise minimum of the targets on their shared instants', () {
      final CatalogueVisibilityGeometry? composite = compositeGeometry(<CatalogueVisibilityGeometry>[
        _geometry(_utc(11, 18), _utc(11, 19), (DateTime t) => t.minute == 30 ? 20 : 60),
        _geometry(_utc(11, 18), _utc(11, 19), (_) => 40),
      ]);

      expect(composite!.samples.map((CatalogueGeometrySample s) => s.altitudeDegrees),
          <double>[40, 40, 20, 40, 40]);
      expect(composite.step, const Duration(minutes: 15));
    });

    test('a target with no sample at an instant is never padded or bridged', () {
      final CatalogueVisibilityGeometry whole =
          _geometry(_utc(11, 18), _utc(11, 19), (_) => 50);
      final CatalogueVisibilityGeometry gap = CatalogueVisibilityGeometry(
        step: const Duration(minutes: 15),
        samples: <CatalogueGeometrySample>[
          for (final int m in <int>[0, 15, 45, 60])
            CatalogueGeometrySample(_utc(11, 18, m), 50),
        ],
      );

      expect(compositeGeometry(<CatalogueVisibilityGeometry>[whole, gap]), isNull);
    });

    test('targets that share no instant give no geometry', () {
      expect(
        compositeGeometry(<CatalogueVisibilityGeometry>[
          _geometry(_utc(11, 18), _utc(11, 19), (_) => 50),
          _geometry(_utc(11, 18, 5), _utc(11, 19), (_) => 50),
        ]),
        isNull,
      );
    });

    test('a coarse target and a fine one share the coarse instants', () {
      final CatalogueVisibilityGeometry? composite = compositeGeometry(<CatalogueVisibilityGeometry>[
        _geometry(_utc(11, 18), _utc(11, 19), (_) => 50),
        _geometry(_utc(11, 18), _utc(11, 19), (_) => 45, step: const Duration(minutes: 5)),
      ]);
      expect(composite!.step, const Duration(minutes: 15));
      expect(composite.samples.length, 5);
    });
  });

  group('the rule registry and the reference instant', () {
    test('informational types and body types have their rules', () {
      expect(eventVisibilityRuleFor(EventType.equinox), isA<InformationalEventRule>());
      expect(eventVisibilityRuleFor(EventType.solstice), isA<InformationalEventRule>());
      for (final EventType t in <EventType>[
        EventType.moonPhase,
        EventType.conjunction,
        EventType.opposition,
        EventType.greatestElongation,
      ]) {
        expect(eventVisibilityRuleFor(t), isA<CompositeObjectEventRule>(), reason: t.name);
      }
    });

    test('the unmodelled rule never rates with a star rule, and every type now has its own rule', () {
      final CelestialEvent shower = CelestialEvent.multiNight(
        id: 'perseids-2026',
        type: EventType.meteorShower,
        name: 'Perseids',
        occurrenceUtc: _utc(11, 23),
        startUtc: _utc(10, 12),
        endUtc: _utc(14, 12),
        targets: const <EventTarget>[FixedEventTarget('Perseus', 48, 58)],
      );
      // The meteor shower rule landed in plan 19-22, so no type is left without its own rule.
      expect(eventVisibilityRuleFor(EventType.meteorShower), isA<MeteorShowerRule>());
      expect(<EventType>[for (final EventType t in EventType.values) if (eventVisibilityRuleFor(t) is UnmodelledEventRule) t],
          isEmpty);

      final EventVisibility result = const UnmodelledEventRule().evaluate(_input(shower));

      expect(result.status, EventVisibilityStatus.unavailable);
      expect(result.cause, CatalogueVisibilityCause.unsupportedFamily);
    });

    test('the selected night is rated from the selected instant, every other night from its start', () {
      expect(
        eventReferenceFor(
            frameIsSelected: true, selectedInstant: _utc(11, 21, 7), nightStart: _utc(11, 18)),
        _utc(11, 21, 7),
      );
      expect(
        eventReferenceFor(
            frameIsSelected: false, selectedInstant: _utc(11, 21, 7), nightStart: _utc(12, 18)),
        _utc(12, 18),
      );
    });

    test('the same event reads differently from the night start and from a later selected instant', () {
      final CelestialEvent event = _conjunction(
        occurrence: _utc(11, 23),
        notBefore: _utc(11, 22),
        notAfter: _utc(12, 3),
      );
      final EventVisibility fromStart =
          evaluateEventVisibility(_input(event, reference: _utc(11, 18)));
      final EventVisibility fromSelected =
          evaluateEventVisibility(_input(event, reference: _utc(12, 2)));

      expect(fromStart.visibility!.usableDuration, const Duration(hours: 5));
      expect(fromSelected.visibility!.usableDuration, const Duration(hours: 1));
    });
  });
}
