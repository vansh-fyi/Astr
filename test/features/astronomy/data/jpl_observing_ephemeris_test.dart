// JplObservingEphemeris on the bundled DE442s against independent CSPICE
// event references and its own validated chain, through the one typed
// observing provider (11-07: no coordinate-only or untyped entry remains).
// Moon illumination against CSPICE is checked on the astro engine, which owns
// the Moon phase.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/horizon_events.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../dashboard/presentation/providers/tonight_highlights_provider_test.dart' show Observer;

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/ephemeris/$name').readAsStringSync()) as Map<String, dynamic>;

const AstronomyObserverSite _greenwich = AstronomyObserverSite(
  latitudeDegrees: 51.4779,
  longitudeDegrees: -0.0015,
  timeZoneId: 'Europe/London',
);

const AstronomyObserverSite _tromso = AstronomyObserverSite(
  latitudeDegrees: 69.6492,
  longitudeDegrees: 18.9553,
  timeZoneId: 'Europe/Oslo',
);

double _tdbAt(DateTime utc) => EphemerisTime.utcToTdbSeconds(utc, LeapSeconds.at(utc).offset);

/// The bundled kernel with one target segment ending early, so a kernel
/// endpoint falls inside the Earth-rotation range.
class _ShortenedKernel implements SpkType2 {
  _ShortenedKernel(this._inner, this._target, this._endTdbSeconds);

  final SpkType2 _inner;
  final int _target;
  final double _endTdbSeconds;

  @override
  List<Map<String, Object>> get inventory => <Map<String, Object>>[
        for (final Map<String, Object> segment in _inner.inventory)
          segment['target'] == _target ? <String, Object>{...segment, 'endTdbSeconds': _endTdbSeconds} : segment,
      ];

  @override
  List<double> state(int target, int observer, double tdbSeconds) => _inner.state(target, observer, tdbSeconds);
}

/// The Object detail screen's catalogue: only [objects], never complete.
class _Objects implements CatalogObjectSource {
  const _Objects(this.objects);
  final List<CelestialObject> objects;
  @override
  String get provider => 'test';
  @override
  int get schemaVersion => 1;
  @override
  bool get isComplete => false;
  @override
  Future<CelestialObject?> find(String id) async =>
      objects.where((CelestialObject object) => object.id == id).firstOrNull;
}

const CelestialObject _mars = CelestialObject(
    id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: '', magnitude: -0.5, ephemerisId: 4);

Matcher _unsupported<T>(AstronomyCoverageLimit limit) =>
    isA<AstronomyDateUnsupported<T>>().having((AstronomyDateUnsupported<T> outcome) => outcome.limit, 'limit', limit);

TypeMatcher<AstronomyFailure<T>> _failure<T>(AstronomyFailureKind kind, {required bool recoverable}) =>
    isA<AstronomyFailure<T>>()
        .having((AstronomyFailure<T> outcome) => outcome.kind, 'kind', kind)
        .having((AstronomyFailure<T> outcome) => outcome.recoverable, 'recoverable', recoverable);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();
  late SpkType2 kernel;
  late JplObservingEphemeris sut;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
    sut = JplObservingEphemeris(loadKernel: () async => kernel);
    await sut.init();
  });

  Map<String, dynamic> window(String site, String start, int target) =>
      (_fixture('event_reference.json')['windows'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((Map<String, dynamic> w) => w['site'] == site && w['startUtc'] == start && w['target'] == target);

  Map<String, dynamic> qualifiedWindow(String name, int? target) =>
      (_fixture('phase11_event_reference.json')['windows'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((Map<String, dynamic> w) => w['name'] == name && w['target'] == target);

  ProviderContainer providerContainer([JplObservingEphemeris? adapter]) {
    final ProviderContainer container = adapter == null
        ? ProviderContainer()
        : ProviderContainer(overrides: <Override>[
            jplObservingEphemerisProvider.overrideWithValue(adapter),
          ]);
    addTearDown(container.dispose);
    return container;
  }

  test('both provider names are one typed provider on one adapter with the UTC daylight policy', () async {
    expect(identical(qualifiedObservingEphemerisProvider, observingEphemerisProvider), isTrue);
    final ProviderContainer container = providerContainer();
    final IQualifiedObservingEphemeris service = container.read(qualifiedObservingEphemerisProvider);
    final IObservingEphemeris startup = container.read(observingEphemerisProvider);
    expect(service, same(startup));
    expect(service, same(container.read(jplObservingEphemerisProvider)));
    final DateTime date = DateTime.utc(2023, 12, 1, 12);
    final AstronomyComputed<DailyAstronomyEvents> outcome = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: date,
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(outcome.provenance.kernelSha256, BundledKernel.sha256);
    expect(outcome.provenance.targetNaifId, 10);
    expect(outcome.provenance.height, isA<AssumedEllipsoidalHeight>());
    expect(outcome.provenance.site, _greenwich);
    expect(outcome.value.isComplete, isTrue);
    expect(outcome.value.peakAltitudeUtc?.hour, 11);
    expect(outcome.value.crossings.map((AstronomyCrossing e) => e.kind),
        <AstronomyCrossingKind>[AstronomyCrossingKind.rise, AstronomyCrossingKind.set]);
    final List<Map<String, dynamic>> events =
        (window('Greenwich', '2023-12-01T00:00:00Z', 10)['events'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (int i = 0; i < events.length; i++) {
      final DateTime want = DateTime.parse(events[i]['utc'] as String);
      expect(outcome.value.crossings[i].utc.difference(want).abs(), lessThan(const Duration(seconds: 5)));
    }
    // A local civil day that starts before the end is partly supported, so the
    // refused day is the one after the end whichever offset Greenwich keeps.
    final AstronomyOutcome<DailyAstronomyEvents> cutoff = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: JplOperationCoverage.rotationEndUtc.add(const Duration(days: 2)),
      site: _greenwich,
    );
    expect(
        cutoff,
        isA<AstronomyDateUnsupported<DailyAstronomyEvents>>().having(
            (AstronomyDateUnsupported<DailyAstronomyEvents> result) => result.limit,
            'limit',
            AstronomyCoverageLimit.earthRotation));
  });

  test('a disjoint failed sample span preserves a certified rise through the provider', () async {
    final double firstUnusableTdb = _tdbAt(DateTime.utc(2023, 12, 1, 13));
    final ProviderContainer container = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      evaluateBody: (TopocentricFrame frame, int target) {
        if (frame.tdb >= firstUnusableTdb) throw StateError('Geometry unavailable');
        return frame.body(target);
      },
    ));
    final AstronomyComputed<DailyAstronomyEvents> outcome =
        await container.read(qualifiedObservingEphemerisProvider).dailyEvents(
              body: CelestialBody.sun,
              instant: DateTime.utc(2023, 12, 1, 12),
              site: _greenwich,
            ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(outcome.value.crossings.single.kind, AstronomyCrossingKind.rise);
    expect(outcome.value.rise, isA<AstronomyEventCrossings>());
    expect(
        outcome.value.set,
        isA<AstronomyEventIndeterminate>().having(
            (AstronomyEventIndeterminate slot) => slot.cause, 'cause', AstronomyEventUncertainty.invalidSample));
    expect(outcome.value.wholeDayState, isNull);
    expect(outcome.value.isComplete, isFalse);
    expect(outcome.value.limitation, same(outcome.value.set));
  });

  test('a cutoff inside the civil day preserves a rise and prevents out-of-range samples', () async {
    final DateTime cutoff = DateTime.utc(2023, 12, 1, 12);
    final List<double> evaluations = <double>[];
    final ProviderContainer container = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      coverage: JplOperationCoverage(rotationEndUtc: cutoff),
      evaluateBody: (TopocentricFrame frame, int target) {
        evaluations.add(frame.tdb);
        return frame.body(target);
      },
    ));
    final AstronomyComputed<DailyAstronomyEvents> outcome =
        await container.read(qualifiedObservingEphemerisProvider).dailyEvents(
              body: CelestialBody.sun,
              instant: cutoff,
              site: _greenwich,
            ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(outcome.value.crossings.single.kind, AstronomyCrossingKind.rise);
    expect(
        outcome.value.set,
        isA<AstronomyEventIndeterminate>()
            .having(
                (AstronomyEventIndeterminate slot) => slot.cause, 'cause', AstronomyEventUncertainty.incompleteCoverage)
            .having((AstronomyEventIndeterminate slot) => slot.coverageLimit, 'limit',
                AstronomyCoverageLimit.earthRotation));
    expect(outcome.value.wholeDayState, isNull);
    expect(outcome.value.limitation, same(outcome.value.set));
    expect(outcome.value.peakAltitudeUtc, isNull);
    expect(evaluations, isNotEmpty);
    expect(evaluations.every((double tdb) => tdb < _tdbAt(cutoff)), isTrue);
  });

  test('observer civil midnights form a half-open day across DST', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    final AstronomyComputed<DailyAstronomyEvents> first = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: DateTime.utc(2025, 3, 30, 12),
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    final AstronomyComputed<DailyAstronomyEvents> next = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: first.value.endUtc,
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(first.value.endUtc.difference(first.value.startUtc), const Duration(hours: 23));
    expect(first.value.endUtc, next.value.startUtc);
    expect(first.value.crossings.last.utc.isBefore(next.value.startUtc), isTrue);
    expect(next.value.crossings.first.utc.isBefore(next.value.startUtc), isFalse);
  });

  test('civil-day qualification follows the independent named-target fixture through the provider', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    final Iterable<Map<String, dynamic>> windows =
        (_fixture('phase11_event_reference.json')['windows'] as List<dynamic>).cast<Map<String, dynamic>>().where(
              (Map<String, dynamic> row) =>
                  row['target'] != null && <String>{'civilDay', 'grazingDay'}.contains(row['windowClass']),
            );
    expect(windows.map((Map<String, dynamic> row) => row['target']).toSet(), hasLength(10));
    for (final Map<String, dynamic> row in windows) {
      final String name = '${row['name']} NAIF ${row['target']}';
      final CelestialBody body =
          CelestialBody.values.singleWhere((CelestialBody body) => JplObservingEphemeris.naifId(body) == row['target']);
      final DateTime start = DateTime.parse(row['startUtc'] as String);
      final DateTime end = DateTime.parse(row['endUtc'] as String);
      final VerifiedEllipsoidalHeight height = VerifiedEllipsoidalHeight(
        metres: (row['heightMetres'] as num).toDouble(),
        source: 'Pinned Phase 11 reference fixture',
      );
      final AstronomyComputed<DailyAstronomyEvents> outcome = await service.dailyEvents(
        body: body,
        instant: start.add(const Duration(hours: 1)),
        site: AstronomyObserverSite(
          latitudeDegrees: (row['latitude'] as num).toDouble(),
          longitudeDegrees: (row['longitude'] as num).toDouble(),
          timeZoneId: row['zone'] as String,
          verifiedHeight: height,
        ),
      ) as AstronomyComputed<DailyAstronomyEvents>;
      expect(outcome.provenance.height, same(height), reason: name);
      expect(outcome.provenance.targetNaifId, row['target'], reason: name);
      final DailyAstronomyEvents day = outcome.value;
      expect(day.startUtc, start, reason: name);
      expect(day.endUtc, end, reason: name);
      if (row['name'] == 'Arctic grazing civil day') {
        expect(day.isComplete, isFalse, reason: name);
        expect(day.rise, isA<AstronomyEventIndeterminate>(), reason: name);
        expect(day.set, isA<AstronomyEventIndeterminate>(), reason: name);
        expect(day.wholeDayState, isNull, reason: name);
        continue;
      }
      final List<Map<String, dynamic>> expected = (row['crossings'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(day.isComplete, isTrue, reason: name);
      expect(day.crossings, hasLength(expected.length), reason: name);
      for (int i = 0; i < expected.length; i++) {
        expect(day.crossings[i].kind.name, expected[i]['kind'], reason: name);
        final DateTime reference = DateTime.parse(expected[i]['utc'] as String);
        expect(day.crossings[i].utc.difference(reference).abs(), lessThan(const Duration(seconds: 30)), reason: name);
      }
      switch (row['outcome']) {
        case 'alwaysAbove':
          expect(day.wholeDayState, AstronomyHorizonState.alwaysAbove, reason: name);
        case 'alwaysBelow':
          expect(day.wholeDayState, AstronomyHorizonState.alwaysBelow, reason: name);
        default:
          expect(day.wholeDayState, isNull, reason: name);
      }
      if (!expected.any((Map<String, dynamic> crossing) => crossing['kind'] == 'rise')) {
        expect(day.rise, isA<AstronomyEventAbsent>(), reason: name);
      }
      if (!expected.any((Map<String, dynamic> crossing) => crossing['kind'] == 'set')) {
        expect(day.set, isA<AstronomyEventAbsent>(), reason: name);
      }
    }
  });

  test('input limits are typed before loading and a transient loader failure can be retried', () async {
    int attempts = 0;
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async {
        if (++attempts == 1) throw StateError('Temporary asset read failure');
        return kernel;
      },
    )).read(qualifiedObservingEphemerisProvider);
    Future<AstronomyOutcome<DailyAstronomyEvents>> events(DateTime instant, AstronomyObserverSite site) =>
        service.dailyEvents(body: CelestialBody.sun, instant: instant, site: site);

    final DateTime supported = DateTime.utc(2023, 12, 1, 12);
    expect(
        await events(LeapSeconds.verifiedUntil.add(const Duration(days: 1)), _greenwich),
        isA<AstronomyDateUnsupported<DailyAstronomyEvents>>().having(
            (AstronomyDateUnsupported<DailyAstronomyEvents> result) => result.limit,
            'limit',
            AstronomyCoverageLimit.utcTai));
    expect(
        await events(
            supported,
            const AstronomyObserverSite(
              latitudeDegrees: 51.4779,
              longitudeDegrees: -0.0015,
              timeZoneId: 'Europe/London',
              isGroundSite: false,
            )),
        isA<AstronomyVerifiedHeightRequired<DailyAstronomyEvents>>());
    expect(attempts, 0);
    expect(
        await events(supported, _greenwich),
        isA<AstronomyFailure<DailyAstronomyEvents>>()
            .having(
                (AstronomyFailure<DailyAstronomyEvents> result) => result.kind, 'kind', AstronomyFailureKind.kernelLoad)
            .having((AstronomyFailure<DailyAstronomyEvents> result) => result.recoverable, 'recoverable', true));
    expect(await events(supported, _greenwich), isA<AstronomyComputed<DailyAstronomyEvents>>());
    expect(attempts, 2);
  });

  test('failure of all usable geometry is a whole-operation failure', () async {
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      evaluateBody: (_, __) => throw StateError('Calculation failed'),
    )).read(qualifiedObservingEphemerisProvider);
    final AstronomyOutcome<DailyAstronomyEvents> outcome = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: DateTime.utc(2023, 12, 1, 12),
      site: _greenwich,
    );
    expect(
        outcome,
        isA<AstronomyFailure<DailyAstronomyEvents>>()
            .having((AstronomyFailure<DailyAstronomyEvents> result) => result.kind, 'kind',
                AstronomyFailureKind.calculation)
            .having((AstronomyFailure<DailyAstronomyEvents> result) => result.recoverable, 'recoverable', false));
  });

  test('the typed provider matches the independent 25-hour noon frame at a verified site', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    final Map<String, dynamic> row = qualifiedWindow('London local-noon night frame', 10);
    const VerifiedEllipsoidalHeight height = VerifiedEllipsoidalHeight(metres: 46, source: 'CSPICE site fixture');
    const AstronomyObserverSite site = AstronomyObserverSite(
      latitudeDegrees: 51.4779,
      longitudeDegrees: -0.0015,
      timeZoneId: 'Europe/London',
      verifiedHeight: height,
    );
    final AstronomyComputed<ObservingNight> result = await service.observingNightForSite(
      civilDate: DateTime(2025, 10, 25),
      site: site,
    ) as AstronomyComputed<ObservingNight>;
    final NightInterval night = result.value as NightInterval;
    expect(night.frameStart.toUtc(), DateTime.parse(row['startUtc'] as String));
    expect(night.frameEnd.toUtc(), DateTime.parse(row['endUtc'] as String));
    expect(night.frameEnd.difference(night.frameStart), const Duration(hours: 25));
    final List<Map<String, dynamic>> crossings = (row['crossings'] as List<dynamic>).cast<Map<String, dynamic>>();
    expect(night.hasSunset && night.hasSunrise, isTrue);
    expect(night.start.difference(DateTime.parse(crossings[0]['utc'] as String)).abs(),
        lessThan(const Duration(seconds: 5)));
    expect(night.end.difference(DateTime.parse(crossings[1]['utc'] as String)).abs(),
        lessThan(const Duration(seconds: 5)));
    expect(result.provenance.height, height);
  });

  test('typed selection holds the preceding night until sunrise over a disjoint cutoff', () async {
    final DateTime cutoff = DateTime.utc(2023, 12, 1, 18);
    final List<double> samples = <double>[];
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      coverage: JplOperationCoverage(rotationEndUtc: cutoff),
      evaluateBody: (TopocentricFrame frame, int target) {
        samples.add(frame.tdb);
        return frame.body(target);
      },
    )).read(qualifiedObservingEphemerisProvider);
    final AstronomyComputed<ObservingNight> preceding = await service.observingNightAtSite(
      instant: DateTime.utc(2023, 12, 1, 4),
      site: _greenwich,
    ) as AstronomyComputed<ObservingNight>;
    expect(preceding.value.civilDate, DateTime(2023, 11, 30));
    expect(preceding.value, isA<NightInterval>());
    expect(samples, isNotEmpty);
    expect(samples.every((double tdb) => tdb <= _tdbAt(DateTime.utc(2023, 12, 1, 12))), isTrue);

    final NightInterval night = preceding.value as NightInterval;
    final AstronomyOutcome<ObservingNight> atSunrise =
        await service.observingNightAtSite(instant: night.end, site: _greenwich);
    expect(atSunrise, isA<AstronomyDateUnsupported<ObservingNight>>());
    expect(
        await service.observingNightForSite(civilDate: DateTime(2023, 12), site: _greenwich),
        isA<AstronomyDateUnsupported<ObservingNight>>().having(
          (AstronomyDateUnsupported<ObservingNight> outcome) => outcome.limit,
          'limit',
          AstronomyCoverageLimit.earthRotation,
        ));
    expect(samples.every((double tdb) => tdb < _tdbAt(cutoff)), isTrue);
  });

  test('verified polar topology, a missing observer height and invalid inputs are distinct', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    Future<AstronomyOutcome<ObservingNight>> night(DateTime date, AstronomyObserverSite site) =>
        service.observingNightForSite(civilDate: date, site: site);
    final AstronomyComputed<ObservingNight> summer =
        await night(DateTime(2025, 6, 21), _tromso) as AstronomyComputed<ObservingNight>;
    expect(summer.value, isA<NoNight>());
    final AstronomyComputed<ObservingNight> winter =
        await night(DateTime(2025, 12, 21), _tromso) as AstronomyComputed<ObservingNight>;
    final NightInterval winterNight = winter.value as NightInterval;
    expect(winterNight.start, winterNight.frameStart);
    expect(winterNight.end, winterNight.frameEnd);
    expect(winterNight.hasSunset || winterNight.hasSunrise, isFalse);
    expect(
        await night(
            DateTime(2025, 6, 21),
            const AstronomyObserverSite(
              latitudeDegrees: 69.6492,
              longitudeDegrees: 18.9553,
              timeZoneId: 'Europe/Oslo',
              isGroundSite: false,
            )),
        isA<AstronomyVerifiedHeightRequired<ObservingNight>>());
    expect(
        await night(
            DateTime(2025, 6, 21),
            const AstronomyObserverSite(
              latitudeDegrees: double.nan,
              longitudeDegrees: 18.9553,
              timeZoneId: 'Europe/Oslo',
            )),
        isA<AstronomyFailure<ObservingNight>>().having(
          (AstronomyFailure<ObservingNight> outcome) => outcome.kind,
          'kind',
          AstronomyFailureKind.invalidInput,
        ));
  });

  test('a partially failed polar-day calculation cannot certify NoNight', () async {
    final double sampleCutoff = _tdbAt(DateTime.utc(2025, 6, 21, 17));
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      evaluateBody: (TopocentricFrame frame, int target) =>
          frame.tdb >= sampleCutoff ? throw StateError('Sample failed') : frame.body(target),
    )).read(qualifiedObservingEphemerisProvider);
    expect(
      await service.observingNightForSite(civilDate: DateTime(2025, 6, 21), site: _tromso),
      isA<AstronomyFailure<ObservingNight>>().having(
        (AstronomyFailure<ObservingNight> outcome) => outcome.kind,
        'kind',
        AstronomyFailureKind.calculation,
      ),
    );
  });

  test('stored fixed directions match independent standard-altitude rise and set', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    final Map<String, dynamic> row = qualifiedWindow('Quito near rotation coverage start', null);
    const AstronomyObserverSite site = AstronomyObserverSite(
      latitudeDegrees: -0.1807,
      longitudeDegrees: -78.4678,
      timeZoneId: 'America/Guayaquil',
      verifiedHeight: VerifiedEllipsoidalHeight(metres: 2850, source: 'CSPICE site fixture'),
    );
    final DateTime instant = DateTime.parse(row['startUtc'] as String);
    final AstronomyComputed<DailyAstronomyEvents> result = await service.fixedDailyEvents(
      ra: 101.287155,
      dec: -16.716116,
      instant: instant,
      site: site,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(result.provenance.targetIdentity, AstronomyTargetIdentity.fixedDirection);
    expect(result.provenance.targetNaifId, isNull);
    expect(result.value.isComplete, true);
    expect(result.value.crossings.map((AstronomyCrossing crossing) => crossing.kind),
        <AstronomyCrossingKind>[AstronomyCrossingKind.set, AstronomyCrossingKind.rise]);
    final List<Map<String, dynamic>> crossings = (row['crossings'] as List<dynamic>).cast<Map<String, dynamic>>();
    for (int i = 0; i < crossings.length; i++) {
      final DateTime expected = DateTime.parse(crossings[i]['utc'] as String);
      expect(result.value.crossings[i].utc.difference(expected).abs(), lessThan(const Duration(seconds: 5)));
    }
    expect(
      await service.fixedDailyEvents(ra: double.infinity, dec: 0, instant: instant, site: site),
      isA<AstronomyFailure<DailyAstronomyEvents>>().having(
        (AstronomyFailure<DailyAstronomyEvents> outcome) => outcome.kind,
        'kind',
        AstronomyFailureKind.invalidInput,
      ),
    );
  });

  test('qualified trajectories sample the exact site and interval, including an off-grid end', () async {
    final IQualifiedObservingEphemeris service = providerContainer().read(qualifiedObservingEphemerisProvider);
    const VerifiedEllipsoidalHeight height = VerifiedEllipsoidalHeight(metres: 58, source: 'Survey fixture');
    const AstronomyObserverSite sydney = AstronomyObserverSite(
      latitudeDegrees: -33.8568,
      longitudeDegrees: 151.2153,
      timeZoneId: 'Australia/Sydney',
      verifiedHeight: height,
    );
    final DateTime start = DateTime.utc(2026, 7, 15, 20);
    final DateTime end = start.add(const Duration(hours: 1, minutes: 10));
    final AstronomyComputed<AstronomyTrajectory> jupiter = await service.altitudeTrajectory(
      body: CelestialBody.jupiter,
      start: start,
      end: end,
      site: sydney,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(jupiter.value.startUtc, start);
    expect(jupiter.value.endUtc, end);
    expect(jupiter.value.step, const Duration(minutes: 15));
    expect(jupiter.value.samples.map((AstronomyAltitudeSample sample) => sample.utc), <DateTime>[
      for (int minutes = 0; minutes <= 60; minutes += 15) start.add(Duration(minutes: minutes)),
      end,
    ]);
    expect(jupiter.provenance.site, sydney);
    expect(jupiter.provenance.height, same(height));
    expect(jupiter.provenance.targetNaifId, 5);
    expect(jupiter.provenance.targetIdentity, AstronomyTargetIdentity.systemBarycentre);
    expect(jupiter.value.samples.last.altitudeDegrees,
        const JplOperationCoverage().topocentricFrame(kernel, end, sydney, height).body(5).altitudeDegrees);

    final AstronomyComputed<AstronomyTrajectory> vega = await service.fixedTrajectory(
      ra: 279.234735,
      dec: 38.783689,
      start: DateTime.utc(2026, 7, 15, 22),
      end: DateTime.utc(2026, 7, 15, 23),
      site: _greenwich,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(vega.provenance.targetIdentity, AstronomyTargetIdentity.fixedDirection);
    expect(vega.provenance.height, isA<AssumedEllipsoidalHeight>());
    expect(vega.value.samples, hasLength(5));
    expect(vega.value.samples.every((AstronomyAltitudeSample s) => s.altitudeDegrees > 60), isTrue);

    expect(await service.altitudeTrajectory(body: CelestialBody.sun, start: end, end: start, site: sydney),
        _failure<AstronomyTrajectory>(AstronomyFailureKind.invalidInput, recoverable: false));
    expect(await service.fixedTrajectory(ra: 361, dec: 0, start: start, end: end, site: sydney),
        _failure<AstronomyTrajectory>(AstronomyFailureKind.invalidInput, recoverable: false));
    expect(
        await service.altitudeTrajectory(
          body: CelestialBody.sun,
          start: start,
          end: end,
          site: const AstronomyObserverSite(latitudeDegrees: 91, longitudeDegrees: 0, timeZoneId: 'UTC'),
        ),
        _failure<AstronomyTrajectory>(AstronomyFailureKind.invalidInput, recoverable: false));
  });

  test('a curve needs its whole interval supported, while disjoint daily markers stay', () async {
    final DateTime cutoff = DateTime.utc(2023, 12, 1, 18);
    final List<double> evaluations = <double>[];
    final JplObservingEphemeris adapter = JplObservingEphemeris(
      loadKernel: () async => kernel,
      coverage: JplOperationCoverage(rotationEndUtc: cutoff),
      evaluateBody: (TopocentricFrame frame, int target) {
        evaluations.add(frame.tdb);
        return frame.body(target);
      },
    );
    final IQualifiedObservingEphemeris service = providerContainer(adapter).read(qualifiedObservingEphemerisProvider);
    final DateTime start = DateTime.utc(2023, 12, 1, 12);
    final DateTime end = start.add(const Duration(hours: 12));
    expect(await service.altitudeTrajectory(body: CelestialBody.sun, start: start, end: end, site: _greenwich),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation));
    expect(await service.altitudeTrajectory(body: CelestialBody.sun, start: start, end: cutoff, site: _greenwich),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation),
        reason: 'the coverage end is exclusive');
    expect(await service.fixedTrajectory(ra: 279.234735, dec: 38.783689, start: start, end: end, site: _greenwich),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation));
    expect(evaluations, isEmpty, reason: 'an unsupported curve is rejected before sampling');
    expect(await service.altitudeTrajectory(body: CelestialBody.moon, start: start, end: end, site: _greenwich),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation),
        reason: 'the Moon curve keeps its typed limit; it never throws or reads as an empty curve');

    final DateTime lastSupported = cutoff.subtract(const Duration(minutes: 1));
    final AstronomyComputed<AstronomyTrajectory> inside = await service.altitudeTrajectory(
      body: CelestialBody.sun,
      start: start,
      end: lastSupported,
      site: _greenwich,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(inside.value.samples, hasLength(25));
    expect(inside.value.samples.last.utc, lastSupported);
    expect(evaluations.every((double tdb) => tdb < _tdbAt(cutoff)), isTrue);

    final AstronomyComputed<DailyAstronomyEvents> day = await service.dailyEvents(
      body: CelestialBody.sun,
      instant: start,
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(day.value.rise, isA<AstronomyEventCrossings>());
    expect(day.value.set, isA<AstronomyEventCrossings>());
    expect(day.value.isComplete, isFalse);
  });

  test('a target kernel endpoint inside the curve is unsupported for that target only', () async {
    final DateTime segmentEnd = DateTime.utc(2023, 12, 1, 18);
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => _ShortenedKernel(kernel, 5, _tdbAt(segmentEnd)),
    )).read(qualifiedObservingEphemerisProvider);
    final DateTime start = DateTime.utc(2023, 12, 1, 12);
    expect(
        await service.altitudeTrajectory(
            body: CelestialBody.jupiter, start: start, end: start.add(const Duration(hours: 12)), site: _greenwich),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.kernel));
    final AstronomyComputed<AstronomyTrajectory> before = await service.altitudeTrajectory(
      body: CelestialBody.jupiter,
      start: start,
      end: DateTime.utc(2023, 12, 1, 17),
      site: _greenwich,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(before.value.samples.last.utc, DateTime.utc(2023, 12, 1, 17));
    final AstronomyComputed<AstronomyTrajectory> sun = await service.altitudeTrajectory(
      body: CelestialBody.sun,
      start: start,
      end: start.add(const Duration(hours: 12)),
      site: _greenwich,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(sun.value.samples, hasLength(49));
  });

  test('one failed or non-finite sample fails the whole curve with its cause; a sibling body still computes', () async {
    final double failFrom = _tdbAt(DateTime.utc(2023, 12, 1, 15));
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      evaluateBody: (TopocentricFrame frame, int target) {
        if (frame.tdb >= failFrom && target == 301) throw StateError('Moon geometry unavailable');
        if (frame.tdb >= failFrom && target == 5) {
          return const HorizontalPosition(
              altitudeDegrees: double.nan, azimuthDegrees: 0, distanceKm: 1, lightTimeSeconds: 0);
        }
        return frame.body(target);
      },
    )).read(qualifiedObservingEphemerisProvider);
    final DateTime start = DateTime.utc(2023, 12, 1, 12);
    final DateTime end = start.add(const Duration(hours: 12));
    Future<AstronomyOutcome<AstronomyTrajectory>> curve(CelestialBody body) =>
        service.altitudeTrajectory(body: body, start: start, end: end, site: _greenwich);
    expect(
        await curve(CelestialBody.moon),
        _failure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false)
            .having((AstronomyFailure<AstronomyTrajectory> outcome) => outcome.cause, 'cause', isA<StateError>()));
    expect(
        await curve(CelestialBody.jupiter),
        _failure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false).having(
            (AstronomyFailure<AstronomyTrajectory> outcome) => '${outcome.cause}',
            'cause',
            contains('Non-finite altitude')));
    expect(((await curve(CelestialBody.sun)) as AstronomyComputed<AstronomyTrajectory>).value.samples, hasLength(49));
  });

  test('a supported polar no-night stays computed beside an unsupported curve', () async {
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(
      loadKernel: () async => kernel,
      coverage: JplOperationCoverage(rotationEndUtc: DateTime.utc(2025, 6, 23)),
    )).read(qualifiedObservingEphemerisProvider);
    final AstronomyComputed<ObservingNight> night = await service.observingNightForSite(
      civilDate: DateTime(2025, 6, 21),
      site: _tromso,
    ) as AstronomyComputed<ObservingNight>;
    expect(night.value, isA<NoNight>());
    expect(
        await service.altitudeTrajectory(
          body: CelestialBody.sun,
          start: DateTime.utc(2025, 6, 22, 12),
          end: DateTime.utc(2025, 6, 24, 12),
          site: _tromso,
        ),
        _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation));
    final AstronomyComputed<AstronomyTrajectory> frame = await service.altitudeTrajectory(
      body: CelestialBody.sun,
      start: night.value.frameStart,
      end: night.value.frameEnd,
      site: _tromso,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(
        frame.value.samples.every((AstronomyAltitudeSample s) => s.altitudeDegrees > sunEventAltitudeDegrees), isTrue);
    expect(
        ((await service.observingNightForSite(civilDate: DateTime(2025, 6, 21), site: _tromso))
                as AstronomyComputed<ObservingNight>)
            .value,
        isA<NoNight>());
  });

  test('a recoverable load failure is forgotten for one same-key Retry; concurrent calls share each load', () async {
    final List<Completer<SpkType2>> loads = <Completer<SpkType2>>[];
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(loadKernel: () {
      final Completer<SpkType2> load = Completer<SpkType2>();
      loads.add(load);
      return load.future;
    })).read(qualifiedObservingEphemerisProvider);
    final DateTime start = DateTime.utc(2023, 12, 1, 12);
    final DateTime end = start.add(const Duration(hours: 12));
    Future<AstronomyOutcome<AstronomyTrajectory>> curve() =>
        service.altitudeTrajectory(body: CelestialBody.moon, start: start, end: end, site: _greenwich);
    Future<AstronomyOutcome<AstronomyTrajectory>> unsupportedDate() => service.altitudeTrajectory(
        body: CelestialBody.moon,
        start: LeapSeconds.verifiedUntil,
        end: LeapSeconds.verifiedUntil.add(const Duration(hours: 1)),
        site: _greenwich);
    Future<AstronomyOutcome<AstronomyTrajectory>> unknownHeight() => service.altitudeTrajectory(
        body: CelestialBody.moon,
        start: start,
        end: end,
        site: const AstronomyObserverSite(
          latitudeDegrees: 51.4779,
          longitudeDegrees: -0.0015,
          timeZoneId: 'Europe/London',
          isGroundSite: false,
        ));

    final List<Future<Object>> failing = <Future<Object>>[
      curve(),
      service.fixedTrajectory(ra: 279.234735, dec: 38.783689, start: start, end: end, site: _greenwich),
      service.observingNightForSite(civilDate: DateTime(2023, 12), site: _greenwich),
    ];
    expect(loads, hasLength(1));
    loads.single.completeError(StateError('Temporary asset read failure'));
    expect(
        await Future.wait(failing), everyElement(_failure<Object>(AstronomyFailureKind.kernelLoad, recoverable: true)));

    for (int i = 0; i < 2; i++) {
      expect(await unsupportedDate(), _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.utcTai));
      expect(await unknownHeight(), isA<AstronomyVerifiedHeightRequired<AstronomyTrajectory>>());
    }
    expect(loads, hasLength(1), reason: 'ineligible requests never load or retry');

    final List<Future<AstronomyOutcome<AstronomyTrajectory>>> retried = <Future<AstronomyOutcome<AstronomyTrajectory>>>[
      curve(),
      curve(),
      service.altitudeTrajectory(body: CelestialBody.sun, start: start, end: end, site: _greenwich),
    ];
    expect(loads, hasLength(2));
    loads.last.complete(kernel);
    final List<AstronomyOutcome<AstronomyTrajectory>> results = await Future.wait(retried);
    expect(results, everyElement(isA<AstronomyComputed<AstronomyTrajectory>>()));
    List<double> values(AstronomyOutcome<AstronomyTrajectory> outcome) =>
        (outcome as AstronomyComputed<AstronomyTrajectory>)
            .value
            .samples
            .map((AstronomyAltitudeSample s) => s.altitudeDegrees)
            .toList();
    expect(values(results[0]), values(results[1]));
    expect(await curve(), isA<AstronomyComputed<AstronomyTrajectory>>());
    expect(await unsupportedDate(), _unsupported<AstronomyTrajectory>(AstronomyCoverageLimit.utcTai));
    expect(loads, hasLength(2));
  });

  test('a malformed kernel is not re-read and never offers Retry', () async {
    int attempts = 0;
    final IQualifiedObservingEphemeris service = providerContainer(JplObservingEphemeris(loadKernel: () {
      attempts++;
      throw const FormatException('Not a DAF/SPK file');
    })).read(qualifiedObservingEphemerisProvider);
    for (int i = 0; i < 2; i++) {
      expect(
          await service.altitudeTrajectory(
            body: CelestialBody.sun,
            start: DateTime.utc(2023, 12, 1, 12),
            end: DateTime.utc(2023, 12, 1, 13),
            site: _greenwich,
          ),
          _failure<AstronomyTrajectory>(AstronomyFailureKind.kernelLoad, recoverable: false));
    }
    expect(attempts, 1);
  });

  test('Sun rise and set at Greenwich match the CSPICE event reference', () async {
    // Europe/London is UTC in December, so the local day is the reference window.
    final AstronomyComputed<DailyAstronomyEvents> day = await sut.dailyEvents(
      body: CelestialBody.sun,
      instant: DateTime.utc(2023, 12, 1, 12),
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(day.value.isComplete, isTrue);
    final List<dynamic> events = window('Greenwich', '2023-12-01T00:00:00Z', 10)['events'] as List<dynamic>;
    expect(day.value.crossings, hasLength(events.length));
    for (final dynamic e in events) {
      final Map<String, dynamic> event = e as Map<String, dynamic>;
      final DateTime want = DateTime.parse(event['utc'] as String);
      final AstronomyEventSlot slot = event['kind'] == 'rise' ? day.value.rise : day.value.set;
      expect((slot as AstronomyEventCrossings).crossings.single.utc.difference(want).inMilliseconds.abs(),
          lessThan(5000),
          reason: '${event['kind']}');
    }
    expect(day.value.peakAltitudeUtc!.hour, 11, reason: 'local noon at Greenwich, early December');
  });

  test('a culmination minutes after midnight is the day peak, not an edge sample (WR-02)', () async {
    // A direction on the equator that crosses the Greenwich meridian at about
    // 00:03 UTC on 1 December 2023, and again at about 23:59. Its highest
    // 10-minute sample is an edge of the day, yet the day holds the
    // culmination: the peak is found, never left null.
    final DateTime midnight = DateTime.utc(2023, 12);
    final AstronomyComputed<DailyAstronomyEvents> day = await sut.fixedDailyEvents(
      ra: 70.043,
      dec: 0,
      instant: DateTime.utc(2023, 12, 1, 12),
      site: _greenwich,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(day.value.isComplete, isTrue);
    final DateTime? peak = day.value.peakAltitudeUtc;
    expect(peak, isNotNull);
    final Duration fromStart = peak!.difference(midnight);
    final Duration toEnd = midnight.add(const Duration(days: 1)).difference(peak);
    expect(fromStart < const Duration(minutes: 10) || toEnd < const Duration(minutes: 10), isTrue,
        reason: 'the culmination near a day edge, at $peak');
    expect(fromStart > Duration.zero && toEnd > Duration.zero, isTrue);
  });

  test('altitude curves are the validated chain sampled every 15 minutes', () async {
    final DateTime start = DateTime.utc(2026, 7, 15, 20);
    const AstronomyObserverSite sydney = AstronomyObserverSite(
      latitudeDegrees: -33.8568,
      longitudeDegrees: 151.2153,
      timeZoneId: 'Australia/Sydney',
    );
    final AstronomyComputed<AstronomyTrajectory> curve = await sut.altitudeTrajectory(
      body: CelestialBody.jupiter,
      start: start,
      end: start.add(const Duration(hours: 12)),
      site: sydney,
    ) as AstronomyComputed<AstronomyTrajectory>;
    expect(curve.value.samples, hasLength(49));
    final double direct = TopocentricFrame(
            kernel: kernel,
            utc: start,
            utcTaiOffset: LeapSeconds.at(start).offset,
            ut1MinusUtcSeconds: 0,
            site: const ObservingSite(
                latitudeDegrees: -33.8568,
                longitudeDegrees: 151.2153,
                ellipsoidHeightMetres: 0,
                equatorialRadiusKm: 6378.137,
                flattening: 1 / 298.257223563))
        .body(5)
        .altitudeDegrees;
    expect(curve.value.samples.first.altitudeDegrees, direct);
  });

  test('the observing night: a normal night, polar day and polar night', () async {
    final ObservingNight greenwich = (await sut.observingNightForSite(civilDate: DateTime(2023, 12), site: _greenwich)
            as AstronomyComputed<ObservingNight>)
        .value;
    expect(greenwich, isA<NightInterval>());
    final DateTime sunset = DateTime.parse((window('Greenwich', '2023-12-01T00:00:00Z', 10)['events'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((Map<String, dynamic> e) => e['kind'] == 'set')['utc'] as String);
    expect((greenwich as NightInterval).start.difference(sunset).inMilliseconds.abs(), lessThan(5000));
    expect(greenwich.hasSunset && greenwich.hasSunrise, isTrue);

    Future<ObservingNight> tromso(DateTime civilDate) async =>
        (await sut.observingNightForSite(civilDate: civilDate, site: _tromso) as AstronomyComputed<ObservingNight>)
            .value;
    expect(await tromso(DateTime(2025, 6, 21)), isA<NoNight>());
    final ObservingNight polar = await tromso(DateTime(2024, 12, 21));
    expect(polar, isA<NightInterval>());
    expect((polar as NightInterval).hasSunset || polar.hasSunrise, isFalse);
  });

  test('a body with no event that day is a confirmed absence, not an invented time', () async {
    final AstronomyComputed<DailyAstronomyEvents> day = await sut.dailyEvents(
      body: CelestialBody.sun,
      instant: DateTime.utc(2025, 6, 21, 12),
      site: _tromso,
    ) as AstronomyComputed<DailyAstronomyEvents>;
    expect(day.value.isComplete, isTrue);
    expect(day.value.rise, isA<AstronomyEventAbsent>());
    expect(day.value.set, isA<AstronomyEventAbsent>());
    expect(day.value.wholeDayState, AstronomyHorizonState.alwaysAbove);
  });

  group('the Object detail route on the one typed provider', () {
    // Mars at Dehradun on the evening of 12 October 2026 (Asia/Kolkata): the
    // night spans two civil dates, so the Sun and Moon each have two marker
    // days. Only the adapter is replaced; every app provider on the route is
    // the default one reading observingEphemerisProvider.
    Future<VisibilityGraphData> settledPlot(JplObservingEphemeris adapter, {required bool moonCurve}) async {
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        jplObservingEphemerisProvider.overrideWithValue(adapter),
        astrContextProvider.overrideWith(Observer.new),
        catalogRepositoryProvider.overrideWithValue(CatalogRepositoryImpl(source: const _Objects(<CelestialObject>[_mars]))),
      ]);
      addTearDown(container.dispose);
      container.listen<CurrentInput<VisibilityGraphData>>(visibilityGraphStateProvider(_mars.id), (_, __) {});
      for (int i = 0; i < 1500; i++) {
        final CurrentInput<VisibilityGraphData> state = container.read(visibilityGraphStateProvider(_mars.id));
        final VisibilityGraphData? plot = state.value;
        if (plot != null &&
            plot.sunDays.length == 2 &&
            plot.moonDays.length == 2 &&
            (!moonCurve || plot.moonCurve.isNotEmpty)) {
          expect(state.availability, Availability.available);
          expect(state.key, isNotNull);
          return plot;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      fail('the Object plot and its marker days did not settle');
    }

    void expectRequiredPlot(VisibilityGraphData plot) {
      expect(plot.night, isNotNull);
      expect(plot.objectCurve.length, greaterThan(40), reason: 'the whole night every 15 minutes');
      expect(plot.sunDays.map((VisibilityEventLayer day) => day.day),
          everyElement(isA<AstronomyComputed<DailyAstronomyEvents>>()));
    }

    test('with every input supported the Moon days and curve are computed', () async {
      final VisibilityGraphData plot =
          await settledPlot(JplObservingEphemeris(loadKernel: () async => kernel), moonCurve: true);
      expectRequiredPlot(plot);
      expect(plot.moonDays.map((VisibilityEventLayer day) => day.day),
          everyElement(isA<AstronomyComputed<DailyAstronomyEvents>>()));
    });

    test('an unsupported Moon marker never invalidates the geometric plot or reads as no moonrise', () async {
      // The Moon's own kernel segment ends the day before; the Sun, Earth and
      // Mars segments are untouched, so only the Moon layers lose support.
      final VisibilityGraphData plot = await settledPlot(
          JplObservingEphemeris(
              loadKernel: () async => _ShortenedKernel(kernel, 301, _tdbAt(DateTime.utc(2026, 10, 11)))),
          moonCurve: false);
      expectRequiredPlot(plot);
      expect(plot.moonCurve, isEmpty);
      expect(plot.moonCrossings, isEmpty);
      for (final VisibilityEventLayer day in plot.moonDays) {
        expect(day.day, _unsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel));
        expect(day.day, isNot(isA<AstronomyComputed<DailyAstronomyEvents>>()),
            reason: 'an unsupported date is never a computed day with no moonrise');
      }
    });

    test('a failed Moon calculation keeps its own cause beside the same plot', () async {
      final VisibilityGraphData plot = await settledPlot(
          JplObservingEphemeris(
            loadKernel: () async => kernel,
            evaluateBody: (TopocentricFrame frame, int target) =>
                target == 301 ? throw StateError('Moon evaluation failed') : frame.body(target),
          ),
          moonCurve: false);
      expectRequiredPlot(plot);
      expect(plot.moonCurve, isEmpty);
      expect(plot.moonCrossings, isEmpty);
      for (final VisibilityEventLayer day in plot.moonDays) {
        expect(day.day, _failure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false));
        expect(day.day, isNot(_unsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel)),
            reason: 'a failure and an unsupported date stay distinct causes');
      }
    });
  });
}
