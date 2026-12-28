// What this tests: the common-window rule for a two-target event, proved from independent event instants
// (Phase 19 plan 17, decision OQ-5). The instant of each conjunction is read from the CSPICE reference in
// docs/data/events-geometry-reference.json, the event is built through ConjunctionFinder's own factory, the
// two targets' altitudes and the night's sky are scripted, and the real Phase 18 scorer runs underneath
// through evaluateEventVisibility. Fixture behaviour only: the altitudes and the sky are made up, and
// nothing here was compared with an observation of the sky.
//
// The scripted night starts six hours after the reference instant, so the event's 12 hour viewing window
// reaches only the first hours of the night: the rating is the intersection of the allowed window, the
// night and the usable windows of both targets, never the night or one target alone.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/services/catalogue_visibility.dart';
import 'package:astr/features/events/data/finders/conjunction_finder.dart';
import 'package:astr/features/events/index.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-geometry-reference.json').readAsStringSync()) as Map<String, dynamic>;

CelestialBody _body(String displayName) =>
    CelestialBody.values.firstWhere((CelestialBody b) => b.displayName == displayName);

/// The first reference conjunction of [pairClass] in the fixture.
Map<String, dynamic> _reference(String pairClass) => (_fixture()['conjunctions'] as List<dynamic>)
    .cast<Map<String, dynamic>>()
    .firstWhere((Map<String, dynamic> r) => r['class'] == pairClass);

/// One scripted night, 12 hours starting six hours after the occurrence (on the hour), dark from the second
/// hour to the eleventh, with a clear, good sky.
class _Scene {
  _Scene(DateTime occurrence)
      : start = DateTime.utc(occurrence.year, occurrence.month, occurrence.day, occurrence.hour)
            .add(const Duration(hours: 6)) {
    night = NightInterval(
      civilDate: DateTime.utc(start.year, start.month, start.day),
      frameStart: start.subtract(const Duration(hours: 7)),
      frameEnd: start.add(const Duration(hours: 17)),
      start: start,
      end: start.add(const Duration(hours: 12)),
      hasSunset: true,
      hasSunrise: true,
    );
  }

  final DateTime start;
  late final NightInterval night;

  DateTime at(double hours) => start.add(Duration(minutes: (hours * 60).round()));

  List<CatalogueSkyHour> get sky => <CatalogueSkyHour>[
        for (int i = 0; i < 12; i++)
          CatalogueSkyHour(
            start: start.add(Duration(hours: i)),
            dark: i >= 1 && i <= 10,
            sunAltitudeDegrees: i >= 1 && i <= 10 ? -30 : -5,
            limitingMagnitude: 6,
            cloudFraction: 0.1,
          ),
      ];

  /// Altitude 50 degrees from `from` hours up to `to` hours after the night starts, -10 outside it.
  CatalogueVisibilityGeometry up(double from, double to) => _geometry(
      (DateTime t) => !t.isBefore(at(from)) && t.isBefore(at(to)) ? 50 : -10);

  CatalogueVisibilityGeometry _geometry(double Function(DateTime) altitude) {
    const Duration step = Duration(minutes: 15);
    return CatalogueVisibilityGeometry(step: step, samples: <CatalogueGeometrySample>[
      for (DateTime t = start; !t.isAfter(start.add(const Duration(hours: 12))); t = t.add(step))
        CatalogueGeometrySample(t, altitude(t)),
    ]);
  }

  EventVisibility evaluate(CelestialEvent event, List<CatalogueVisibilityGeometry> geometries) =>
      evaluateEventVisibility(EventVisibilityInput(
        event: event,
        night: night,
        skyHours: sky,
        geometries: geometries,
        magnitudes: <CatalogueVisibilityMagnitude>[
          for (int i = 0; i < event.targets.length; i++) const CatalogueVisibilityMagnitude.visual(0),
        ],
        reference: start,
      ));
}

void main() {
  for (final String pairClass in <String>['moon', 'planet']) {
    group('the common window of a $pairClass pair, from its reference instant', () {
      late Map<String, dynamic> reference;
      late CelestialEvent event;
      late _Scene scene;

      setUp(() {
        reference = _reference(pairClass);
        event = ConjunctionFinder.eventFor(
          first: _body(reference['first'] as String),
          second: _body(reference['second'] as String),
          time: DateTime.parse(reference['utc'] as String),
        );
        scene = _Scene(event.occurrenceUtc);
      });

      test('the event is the reference instant with a window of 12 hours either side and both bodies', () {
        expect(event.occurrenceUtc, DateTime.parse(reference['utc'] as String));
        expect(event.kind, EventKind.instantWindow);
        expect(event.allowedStartUtc, event.occurrenceUtc.subtract(const Duration(hours: 12)));
        expect(event.allowedEndUtc, event.occurrenceUtc.add(const Duration(hours: 12)));
        expect(event.targets, <EventTarget>[
          BodyEventTarget(_body(reference['first'] as String)),
          BodyEventTarget(_body(reference['second'] as String)),
        ]);
        // The night starts after the occurrence, so the window reaches only part of it.
        expect(scene.start.isAfter(event.occurrenceUtc), isTrue);
        expect(event.allowedEndUtc!.isBefore(scene.night.end), isTrue);
        expect(event.allowedEndUtc!.isAfter(scene.start), isTrue);
      });

      test('targets above the horizon together are rated on the common window only', () {
        // The first body is up 1 to 4 hours into the night, the second 2 to 8 hours: together 2 to 4 hours.
        final EventVisibility result = scene.evaluate(event, <CatalogueVisibilityGeometry>[
          scene.up(1, 4),
          scene.up(2, 8),
        ]);

        expect(result.status, EventVisibilityStatus.rated);
        final CatalogueVisibility visibility = result.visibility!;
        expect(visibility.status, CatalogueVisibilityStatus.rated);
        expect(visibility.usableWindows, isNotEmpty);
        // Interpolation of the 15 minute samples can move an edge by up to one step, not further.
        final DateTime earliest = scene.at(2).subtract(const Duration(minutes: 15));
        final DateTime latest = scene.at(4).add(const Duration(minutes: 15));
        for (final CatalogueVisibilityWindow window in visibility.usableWindows) {
          expect(window.start.isBefore(earliest), isFalse, reason: 'starts no earlier than the later target rises');
          expect(window.end.isAfter(latest), isFalse, reason: 'ends no later than the earlier target sets');
        }
      });

      test('targets up at different times have no common window and read Not visible', () {
        final EventVisibility result = scene.evaluate(event, <CatalogueVisibilityGeometry>[
          scene.up(0.5, 3),
          scene.up(4, 7),
        ]);

        expect(result.status, EventVisibilityStatus.notVisible);
        expect(result.visibility!.status, CatalogueVisibilityStatus.notVisible);
        expect(result.visibility!.usableWindows, isEmpty);
      });

      test('a target below the horizon throughout reads Not visible however high the other is', () {
        final EventVisibility result = scene.evaluate(event, <CatalogueVisibilityGeometry>[
          scene.up(100, 101),
          scene.up(0, 12),
        ]);

        expect(result.status, EventVisibilityStatus.notVisible);
        expect(result.visibility!.usableWindows, isEmpty);
      });

      test('targets up all night are rated no later than the event window ends', () {
        final EventVisibility result = scene.evaluate(event, <CatalogueVisibilityGeometry>[
          scene.up(0, 12),
          scene.up(0, 12),
        ]);

        expect(result.status, EventVisibilityStatus.rated);
        final List<CatalogueVisibilityWindow> windows = result.visibility!.usableWindows;
        expect(windows, isNotEmpty);
        for (final CatalogueVisibilityWindow window in windows) {
          expect(window.end.isAfter(event.allowedEndUtc!), isFalse, reason: 'the clip is the allowed window');
        }
        // The window is cut by the event's allowed window, not by the night or the targets.
        expect(event.allowedEndUtc!.difference(windows.last.end), lessThan(const Duration(minutes: 15)));
      });
    });
  }
}
