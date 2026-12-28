// One shared visibility result for an object, read by an Objects row and by the
// detail page (D-12, D-15, D-16, D-17; docs/catalogue-spec.md section 9 and
// docs/planets-sky.mdx, "Showing the visibility").
//
// The result is assembled in two layers so a clock tick never repeats science:
//
//  * [catalogueVisibilityScienceProvider] is the scientific layer. It pairs the
//    qualified geometry of [CatalogueVisibilityTrajectories] with the keyed
//    hourly sky of [skySamplesResultProvider], checks that both stand on the
//    same model, site and night, and classifies the whole night once with the
//    pure [CatalogueVisibilityClassification]. It reads no reference clock, so
//    its value is the same at every minute of the night. It is keyed by the
//    canonical object, the photometry, the actual observer, height and civil
//    night, and the sky's own content (Zone, Moon, weather and aerosol).
//  * [catalogueVisibilityProvider] projects those classified intervals at the
//    observer's reference instant (the live clock, or the selected time) and
//    words them. A tick or a change of live or selected mode reprojects; it
//    never asks for a trajectory or a forecast again.
//
// Work is bounded by [CatalogueVisibilityScheduler]: at most four calculations
// run at once, the settled results are a small least-recently-used cache, the
// same key shares one in-flight calculation, a detail request goes first, and
// work nobody still wants (a row scrolled away, an observer that changed) is
// dropped before it starts and its late answer is never written.
import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_glass.dart' show AstrTone;
import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart'
    show FixedSkyInput;
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/domain/logic/sky_verdict.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart' show selectedNightFrameProvider;
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../data/repositories/fixed_sky_seed_inputs.dart';
import '../../data/services/catalogue_observing_impl.dart'
    show CatalogueDeviceObserving;
import '../../data/services/catalogue_visibility_trajectories.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/object_id.dart';
import '../../domain/services/catalogue_visibility.dart';
import '../../domain/services/i_catalogue_observing.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_detail_sections_provider.dart' show CataloguePositionLimit;
import 'catalogue_observing_provider.dart';
import 'catalogue_recents_provider.dart';

/// The scientific key's model string.
const String catalogueVisibilityModel = 'catalogue-visibility-1';

// --- What is asked --------------------------------------------------------------

/// The object a visibility is asked for: the identity an Objects row or the detail
/// page holds, with the canonical ID the qualified service needs and the brightness
/// the page states for it. Equality is by what the calculation reads.
@immutable
final class CatalogueVisibilitySubject extends Equatable {
  const CatalogueVisibilitySubject({required this.object, required this.id});

  final CelestialObject object;

  /// The canonical identity of [object], or null when none is bound (a seed that the ID
  /// ledger does not name): nothing is then computed for it.
  final ObjectId? id;

  /// How the scorer treats the object, or null for an identity it has no model for
  /// (a constellation). A moon of another planet is a satellite here: never scored.
  CatalogueVisibilityFamily? get family {
    // Only its presence marks a solar-system body, which is told apart by name (the seed lists the Sun as
    // a star and the Moon as a satellite).
    if (object.ephemerisId != null) {
      return switch (object.name.toLowerCase()) {
        'sun' => CatalogueVisibilityFamily.sun,
        'moon' => CatalogueVisibilityFamily.moon,
        _ => CatalogueVisibilityFamily.planet,
      };
    }
    return switch (object.type) {
      CelestialType.planet => CatalogueVisibilityFamily.planet,
      CelestialType.star => CatalogueVisibilityFamily.star,
      CelestialType.galaxy ||
      CelestialType.nebula ||
      CelestialType.cluster =>
        CatalogueVisibilityFamily.deepSky,
      CelestialType.satellite => CatalogueVisibilityFamily.satellite,
      CelestialType.constellation => null,
    };
  }

  /// Whether a row or the detail page draws anything from the result: the Sun and every
  /// satellite keep their own rules, and a constellation has no brightness.
  bool get scored {
    final CatalogueVisibilityFamily? f = family;
    return f != null &&
        f != CatalogueVisibilityFamily.sun &&
        f != CatalogueVisibilityFamily.satellite;
  }

  @override
  List<Object?> get props => <Object?>[
        object.id,
        object.type,
        object.name,
        object.magnitude,
        object.ra,
        object.dec,
        // The family decision reads it: only its presence marks a solar-system body.
        object.ephemerisId,
        id?.value,
      ];
}

/// One ask: the [subject] and whether it is the detail page's, which goes first.
@immutable
final class CatalogueVisibilityRequest extends Equatable {
  const CatalogueVisibilityRequest(this.subject, {this.priority = false});

  final CatalogueVisibilitySubject subject;
  final bool priority;

  @override
  List<Object?> get props => <Object?>[subject, priority];
}

/// The scientific identity of one result. The same key gives the same classified intervals.
@immutable
final class CatalogueVisibilityKey extends Equatable {
  const CatalogueVisibilityKey(
      {required this.observer, required this.subject, required this.sky});

  /// The place, its IANA zone, the effective height and its source, and the civil night.
  final ObserverInputKey observer;
  final CatalogueVisibilitySubject subject;

  /// A SHA-256 digest of the sky's content (see [skyFingerprint]). A digest, not a 32-bit hash, so that
  /// two different skies can never share a cached classified verdict.
  final String sky;

  @override
  List<Object?> get props => <Object?>[observer, subject, sky];
}

/// The unit separator: a character no model string, number or timestamp text contains.
const String _kFieldSeparator = '\u001f';

/// A digest of everything in [set] a classification reads or discloses: the models, the night, the Zone
/// ratio, the Moon, and each hour's time, Sun altitude, limiting magnitude, darkness and cloud with its
/// saved time and omission reason. It is the lowercase hex SHA-256 of one canonical text of those fields in
/// a fixed order, so that two different skies can never share a cached classified verdict, and two sets
/// with the same digest classify every object the same.
///
/// Each timestamp is its microseconds since the epoch in UTC, each number its exact text, a flag 1 or 0 and
/// an absent value a dash.
String skyFingerprint(SkySampleSet set) {
  String time(DateTime? t) => t == null ? '-' : '${t.toUtc().microsecondsSinceEpoch}';
  String number(num? n) => n == null ? '-' : '$n';
  final StringBuffer text = StringBuffer()
    ..writeAll(<String>[
      set.model,
      set.verdictModel,
      time(set.nightStart),
      time(set.nightEnd),
      number(set.zoneRatio),
      number(set.moonIllumination),
      '${set.samples.length}',
    ], _kFieldSeparator);
  for (final SkySample s in set.samples) {
    text
      ..write(_kFieldSeparator)
      ..writeAll(<String>[
        time(s.time),
        number(s.sunAltitude),
        number(s.limitingMagnitude),
        if (s.dark) '1' else '0',
        number(s.cloud.percent),
        time(s.cloud.updatedAt),
        s.cloud.omission?.name ?? '-',
      ], _kFieldSeparator);
  }
  return sha256.convert(utf8.encode(text.toString())).toString();
}

// --- The scientific result ----------------------------------------------------------

/// What one night's classification of one object holds, independent of the display time.
@immutable
final class CatalogueVisibilityScience {
  const CatalogueVisibilityScience._({
    required this.classification,
    required this.cause,
    required this.nightStart,
    required this.nightEnd,
    this.limit,
    this.geometry,
    this.sky = const <CatalogueSkyHour>[],
    this.magnitude,
    this.magnitudeEstimated = false,
    this.cloudSavedAt,
    this.cloudStale = false,
    this.retry = CatalogueGuidanceRetry.none,
  });

  /// A classified night.
  factory CatalogueVisibilityScience.classified({
    required CatalogueVisibilityClassification classification,
    required CatalogueVisibilityGeometry? geometry,
    required List<CatalogueSkyHour> sky,
    required double? magnitude,
    required DateTime nightStart,
    required DateTime nightEnd,
    required DateTime? cloudSavedAt,
    required bool cloudStale,
    CataloguePositionLimit? limit,
    CatalogueGuidanceRetry retry = CatalogueGuidanceRetry.none,
  }) =>
      CatalogueVisibilityScience._(
        classification: classification,
        cause: classification.cause,
        nightStart: nightStart,
        nightEnd: nightEnd,
        limit: limit,
        geometry: geometry,
        sky: sky,
        magnitude: magnitude,
        magnitudeEstimated: classification.magnitudeEstimated,
        cloudSavedAt: cloudSavedAt,
        cloudStale: cloudStale,
        retry: retry,
      );

  /// A night that was not scored, and the typed reason.
  factory CatalogueVisibilityScience.unavailable(
    CatalogueVisibilityCause cause, {
    required DateTime nightStart,
    required DateTime nightEnd,
    double? magnitude,
    CataloguePositionLimit? limit,
    CatalogueGuidanceRetry retry = CatalogueGuidanceRetry.none,
  }) =>
      CatalogueVisibilityScience._(
        classification: null,
        cause: cause,
        nightStart: nightStart,
        nightEnd: nightEnd,
        limit: limit,
        magnitude: magnitude,
        retry: retry,
      );

  /// Null when the evidence stopped before any classification (no geometry was asked, or none came).
  final CatalogueVisibilityClassification? classification;

  /// The reason the object is not scored, when it is not.
  final CatalogueVisibilityCause? cause;

  final DateTime nightStart;
  final DateTime nightEnd;

  /// The position limit behind an unsupported or failed geometry, so its words are the page's own.
  final CataloguePositionLimit? limit;

  final CatalogueVisibilityGeometry? geometry;
  final List<CatalogueSkyHour> sky;
  final double? magnitude;
  final bool magnitudeEstimated;

  /// The oldest time a forecast hour used here was saved, when the weather is a saved copy.
  final DateTime? cloudSavedAt;

  /// The forecast is a saved copy a refresh did not replace.
  final bool cloudStale;

  /// What asking again could change.
  final CatalogueGuidanceRetry retry;

  /// This result with the forecast's saved-copy flag set to [stale]. The flag is applied when a result is
  /// read, never stored in a settled copy: a forecast that ages from fresh to stale changes nothing the
  /// calculation read, so the settled geometry is reused and only the disclosure changes (CR-01).
  CatalogueVisibilityScience withCloudStale({required bool stale}) {
    if (cloudStale == stale || classification == null) return this;
    return CatalogueVisibilityScience._(
      classification: classification,
      cause: cause,
      nightStart: nightStart,
      nightEnd: nightEnd,
      limit: limit,
      geometry: geometry,
      sky: sky,
      magnitude: magnitude,
      magnitudeEstimated: magnitudeEstimated,
      cloudSavedAt: cloudSavedAt,
      cloudStale: stale,
      retry: retry,
    );
  }

  /// Whether a settled copy may be kept: a calculation that failed is asked again, never remembered.
  bool get cacheable => cause != CatalogueVisibilityCause.calculationFailed;

  /// The classified intervals at [reference], or the typed unavailable result.
  CatalogueVisibility at(DateTime reference) =>
      classification?.at(reference) ??
      CatalogueVisibility(
          status: CatalogueVisibilityStatus.unavailable,
          reference: reference.toUtc(),
          cause: cause ?? CatalogueVisibilityCause.calculationFailed,
          magnitudeEstimated: magnitudeEstimated);

  /// The highest altitude in [from, to], read from the samples and the straight lines between them.
  double? peakAltitude(DateTime from, DateTime to) {
    final CatalogueVisibilityGeometry? g = geometry;
    if (g == null || g.samples.length < 2) return null;
    double? best;
    void take(double? v) {
      if (v != null && (best == null || v > best!)) best = v;
    }

    final DateTime a = from.toUtc();
    final DateTime b = to.toUtc();
    take(_altitudeAt(g, a));
    take(_altitudeAt(g, b));
    for (final CatalogueGeometrySample s in g.samples) {
      if (!s.utc.isBefore(a) && !s.utc.isAfter(b)) take(s.altitudeDegrees);
    }
    return best;
  }

  /// The highest altitude over the whole night.
  double? get nightPeak => peakAltitude(nightStart, nightEnd);

  /// The limiting magnitude of the sky hour holding the middle of [from, to], or null.
  double? limitingMagnitudeAt(DateTime from, DateTime to) {
    final DateTime mid = from
        .toUtc()
        .add(Duration(milliseconds: to.difference(from).inMilliseconds ~/ 2));
    for (final CatalogueSkyHour h in sky) {
      final DateTime s = h.start.toUtc();
      if (!mid.isBefore(s) && mid.isBefore(s.add(const Duration(hours: 1)))) {
        return h.limitingMagnitude;
      }
    }
    return null;
  }

  /// The darkest limiting magnitude among the night's dark hours, or null when none is dark.
  double? get nightLimit {
    double? best;
    for (final CatalogueSkyHour h in sky) {
      if (h.dark && (best == null || h.limitingMagnitude > best)) {
        best = h.limitingMagnitude;
      }
    }
    return best;
  }

  static double? _altitudeAt(CatalogueVisibilityGeometry g, DateTime t) {
    final List<CatalogueGeometrySample> s = g.samples;
    for (int i = 1; i < s.length; i++) {
      final DateTime a = s[i - 1].utc;
      final DateTime b = s[i].utc;
      if (!t.isBefore(a) && !t.isAfter(b)) {
        final int span = b.difference(a).inMilliseconds;
        if (span <= 0) return s[i].altitudeDegrees;
        final double f = t.difference(a).inMilliseconds / span;
        return s[i - 1].altitudeDegrees +
            (s[i].altitudeDegrees - s[i - 1].altitudeDegrees) * f;
      }
    }
    return null;
  }
}

// --- Assembling it ----------------------------------------------------------------

/// What Retry can change in a result.
enum CatalogueGuidanceRetry {
  /// Nothing: the limit is not transient.
  none,

  /// The calculation of the object's own geometry runs again.
  calculation,

  /// The shared sky (the Zone, the weather) is read again.
  sky,
}

/// Maps the typed geometry answer onto the scorer's input, or onto the reason it is absent.
({
  CatalogueVisibilityGeometry? geometry,
  CatalogueVisibilityCause? cause,
  CataloguePositionLimit? limit
}) _geometryOf(
  CatalogueObservation<CatalogueTrajectory> answer, {
  required AstronomyObserverSite site,
  required DateTime start,
  required DateTime end,
}) {
  switch (answer) {
    case CatalogueObservationComputed<CatalogueTrajectory>(
        :final CatalogueTrajectory value
      ):
      if (!value.answers(forSite: site, start: start, end: end)) {
        return (
          geometry: null,
          cause: CatalogueVisibilityCause.calculationFailed,
          limit: CataloguePositionLimit.unavailable
        );
      }
      return (
        geometry: CatalogueVisibilityGeometry(
            step: value.step,
            samples: <CatalogueGeometrySample>[
              for (final AstronomyAltitudeSample sample in value.samples)
                CatalogueGeometrySample(sample.utc, sample.altitudeDegrees),
            ]),
        cause: null,
        limit: null,
      );
    case CatalogueObservationUnsupported<CatalogueTrajectory>(
        :final CatalogueUnsupportedCause cause
      ):
      return switch (cause) {
        CatalogueUnsupportedCause.orbitOutsideValidity ||
        CatalogueUnsupportedCause.orbitQualityInsufficient ||
        CatalogueUnsupportedCause.orbitOutsideModel ||
        CatalogueUnsupportedCause.orbitDecayed =>
          (
            geometry: null,
            cause: CatalogueVisibilityCause.staleOrbit,
            limit: null
          ),
        _ => (
            geometry: null,
            cause: CatalogueVisibilityCause.unsupportedPosition,
            limit: null
          ),
      };
    case CatalogueObservationNotComputed<CatalogueTrajectory>(
        :final AstronomyOutcome<CatalogueTrajectory> outcome
      ):
      return switch (outcome) {
        AstronomyDateUnsupported<CatalogueTrajectory>() => (
            geometry: null,
            cause: CatalogueVisibilityCause.unsupportedPosition,
            limit: CataloguePositionLimit.dateNotSupported
          ),
        AstronomyVerifiedHeightRequired<CatalogueTrajectory>() => (
            geometry: null,
            cause: CatalogueVisibilityCause.unsupportedPosition,
            limit: CataloguePositionLimit.needsHeight
          ),
        _ => (
            geometry: null,
            cause: CatalogueVisibilityCause.calculationFailed,
            limit: CataloguePositionLimit.unavailable
          ),
      };
    case CatalogueObservationUnidentified<CatalogueTrajectory>():
      return (
        geometry: null,
        cause: CatalogueVisibilityCause.unsupportedPosition,
        limit: null
      );
  }
}

/// The scorer's hourly sky for [set], hour by hour as the keyed samples give it: the hour's darkness, Sun
/// altitude, limiting magnitude and forecast cloud (null where the forecast does not cover the hour).
/// An Objects row and an event read the same projection, so they cannot disagree about the sky.
List<CatalogueSkyHour> catalogueSkyHoursOf(SkySampleSet set) =>
    <CatalogueSkyHour>[
      for (final SkySample s in set.samples)
        CatalogueSkyHour(
          start: s.time,
          dark: s.dark,
          sunAltitudeDegrees: s.sunAltitude,
          limitingMagnitude: s.limitingMagnitude,
          cloudFraction: s.cloud.fraction,
        ),
    ];

/// Builds the scientific result of [subject] over the night [set] describes. A pure function of its
/// inputs and of the typed trajectory service: it reads no clock and no provider.
Future<CatalogueVisibilityScience> assembleCatalogueVisibility({
  required CatalogueVisibilitySubject subject,
  required CatalogueVisibilityTrajectories trajectories,
  required AstronomyObserverSite site,
  required SkySampleSet set,
  required bool cloudStale,
}) async {
  final DateTime start = set.nightStart.toUtc();
  final DateTime end = set.nightEnd.toUtc();
  final CatalogueVisibilityFamily? family = subject.family;
  final double? value = subject.object.magnitude;
  CatalogueVisibilityScience unavailable(CatalogueVisibilityCause cause,
          {CataloguePositionLimit? limit,
          CatalogueGuidanceRetry retry = CatalogueGuidanceRetry.none}) =>
      CatalogueVisibilityScience.unavailable(cause,
          nightStart: start,
          nightEnd: end,
          magnitude: value,
          limit: limit,
          retry: retry);

  if (family == null ||
      family == CatalogueVisibilityFamily.sun ||
      family == CatalogueVisibilityFamily.satellite) {
    return unavailable(CatalogueVisibilityCause.unsupportedFamily);
  }
  if (set.samples.isEmpty) {
    return unavailable(CatalogueVisibilityCause.noAstronomicalNight);
  }
  if (value == null) {
    return unavailable(CatalogueVisibilityCause.unknownBrightness);
  }
  // An extended source's total brightness is not compared with the point-source limit, so its geometry is
  // not needed either.
  if (family == CatalogueVisibilityFamily.deepSky ||
      family == CatalogueVisibilityFamily.comet) {
    return unavailable(CatalogueVisibilityCause.incompatibleBrightness);
  }

  final ObjectId? id = subject.id;
  if (id == null) {
    return unavailable(CatalogueVisibilityCause.unsupportedPosition);
  }

  CatalogueObservation<CatalogueTrajectory> answer;
  try {
    final CelestialObject object = subject.object;
    if (family == CatalogueVisibilityFamily.star) {
      final FixedSkyInput? record = fixedSkySeedInput(object);
      if (record != null) {
        answer = await trajectories.fixedSkyRecord(
            objectId: id, input: record, site: site, start: start, end: end);
      } else if (object.ra != null && object.dec != null) {
        answer = await trajectories.fixedDirection(
            objectId: id,
            ra: object.ra!,
            dec: object.dec!,
            site: site,
            start: start,
            end: end);
      } else {
        return unavailable(CatalogueVisibilityCause.unsupportedPosition);
      }
    } else {
      answer = await trajectories.bodyOrService(
          objectId: id, site: site, start: start, end: end);
    }
  } on Object {
    return unavailable(CatalogueVisibilityCause.calculationFailed,
        limit: CataloguePositionLimit.unavailable,
        retry: CatalogueGuidanceRetry.calculation);
  }

  final ({
    CatalogueVisibilityGeometry? geometry,
    CatalogueVisibilityCause? cause,
    CataloguePositionLimit? limit
  }) mapped = _geometryOf(answer, site: site, start: start, end: end);
  final CatalogueVisibilityGeometry? geometry = mapped.geometry;
  if (geometry == null) {
    final CatalogueVisibilityCause cause =
        mapped.cause ?? CatalogueVisibilityCause.calculationFailed;
    final bool recoverable = answer
            is CatalogueObservationNotComputed<CatalogueTrajectory> &&
        answer.outcome is AstronomyFailure<CatalogueTrajectory> &&
        (answer.outcome as AstronomyFailure<CatalogueTrajectory>).recoverable;
    return unavailable(cause,
        limit: mapped.limit,
        retry:
            recoverable || cause == CatalogueVisibilityCause.calculationFailed
                ? CatalogueGuidanceRetry.calculation
                : CatalogueGuidanceRetry.none);
  }

  final List<CatalogueSkyHour> hours = catalogueSkyHoursOf(set);
  final CatalogueVisibilityClassification classification =
      CatalogueVisibilityClassification.classify(CatalogueVisibilityInput(
    nightStart: start,
    nightEnd: end,
    family: family,
    magnitude: CatalogueVisibilityMagnitude.visual(value),
    geometry: geometry,
    sky: hours,
  ));
  DateTime? oldest;
  for (final SkySample s in set.samples) {
    final DateTime? saved = s.cloud.updatedAt;
    if (s.cloud.isForecast &&
        saved != null &&
        (oldest == null || saved.isBefore(oldest))) {
      oldest = saved.toUtc();
    }
  }
  return CatalogueVisibilityScience.classified(
    classification: classification,
    geometry: geometry,
    sky: hours,
    magnitude: value,
    nightStart: start,
    nightEnd: end,
    cloudSavedAt: oldest,
    cloudStale: cloudStale,
    retry: classification.cause == CatalogueVisibilityCause.calculationFailed
        ? CatalogueGuidanceRetry.calculation
        : CatalogueGuidanceRetry.none,
  );
}

// --- Bounded work ---------------------------------------------------------------------

final class _Waiter {
  _Waiter(this.wanted) : completer = Completer<CatalogueVisibilityScience?>();
  final bool Function() wanted;
  final Completer<CatalogueVisibilityScience?> completer;
}

final class _Job {
  _Job(this.key, this.compute, {required this.priority});
  final CatalogueVisibilityKey key;
  final Future<CatalogueVisibilityScience> Function() compute;
  bool priority;
  bool started = false;
  final List<_Waiter> waiters = <_Waiter>[];
  bool get wanted => waiters.any((_Waiter w) => w.wanted());
}

/// Runs the scientific calculations of the visible rows and the open detail within fixed limits (D-15,
/// T-18-12): at most [maxActive] at once, a bounded least-recently-used cache of settled results, one
/// shared in-flight calculation per key, detail first, and no calculation for work nobody still wants.
final class CatalogueVisibilityScheduler {
  CatalogueVisibilityScheduler({this.maxActive = 4, this.capacity = 64});

  final int maxActive;
  final int capacity;

  final LinkedHashMap<CatalogueVisibilityKey, CatalogueVisibilityScience>
      _settled =
      LinkedHashMap<CatalogueVisibilityKey, CatalogueVisibilityScience>();
  final Map<CatalogueVisibilityKey, _Job> _jobs =
      <CatalogueVisibilityKey, _Job>{};
  final List<_Job> _queue = <_Job>[];
  int _active = 0;
  int _started = 0;
  int _peak = 0;

  /// Calculations running now.
  int get active => _active;

  /// Calculations waiting for a place.
  int get queued => _queue.length;

  /// How many calculations have started, ever: a shared or cached key does not count twice.
  int get started => _started;

  /// The most calculations that ever ran at once.
  int get peakActive => _peak;

  /// How many settled results are kept.
  int get cached => _settled.length;

  /// Whether a settled result is held for [key].
  bool holds(CatalogueVisibilityKey key) => _settled.containsKey(key);

  /// The result for [key]: a settled copy, the one in flight, or a new calculation queued behind the
  /// others (in front of them when [priority]). Null when [wanted] turned false first: the caller is gone
  /// or its inputs moved on, and nothing is written for it.
  Future<CatalogueVisibilityScience?> run(
    CatalogueVisibilityKey key, {
    required bool priority,
    required Future<CatalogueVisibilityScience> Function() compute,
    required bool Function() wanted,
  }) {
    final CatalogueVisibilityScience? held = _settled.remove(key);
    if (held != null) {
      _settled[key] = held;
      return Future<CatalogueVisibilityScience?>.value(held);
    }
    final _Waiter waiter = _Waiter(wanted);
    _Job? job = _jobs[key];
    if (job == null) {
      job = _Job(key, compute, priority: priority);
      _jobs[key] = job;
      if (priority) {
        _queue.insert(0, job);
      } else {
        _queue.add(job);
      }
    } else if (priority && !job.priority && !job.started) {
      job.priority = true;
      _queue
        ..remove(job)
        ..insert(0, job);
    }
    job.waiters.add(waiter);
    _pump();
    return waiter.completer.future;
  }

  void _pump() {
    while (_active < maxActive && _queue.isNotEmpty) {
      final _Job job = _queue.removeAt(0);
      if (!job.wanted) {
        _jobs.remove(job.key);
        for (final _Waiter w in job.waiters) {
          if (!w.completer.isCompleted) w.completer.complete(null);
        }
        continue;
      }
      job.started = true;
      _started++;
      _active++;
      if (_active > _peak) _peak = _active;
      unawaited(_settle(job));
    }
  }

  Future<void> _settle(_Job job) async {
    CatalogueVisibilityScience? result;
    Object? error;
    StackTrace? trace;
    try {
      result = await job.compute();
    } on Object catch (e, s) {
      error = e;
      trace = s;
    }
    _active--;
    _jobs.remove(job.key);
    if (result != null && result.cacheable) {
      _settled.remove(job.key);
      _settled[job.key] = result;
      while (_settled.length > capacity) {
        _settled.remove(_settled.keys.first);
      }
    }
    for (final _Waiter w in job.waiters) {
      if (w.completer.isCompleted) continue;
      if (error != null) {
        w.completer.completeError(error, trace);
      } else {
        w.completer.complete(w.wanted() ? result : null);
      }
    }
    _pump();
  }
}

/// The one scheduler of the app: rows and detail share it, so they share work and its limits.
final Provider<CatalogueVisibilityScheduler>
    catalogueVisibilitySchedulerProvider =
    Provider<CatalogueVisibilityScheduler>(
        (Ref ref) => CatalogueVisibilityScheduler());

/// The geometry adapter over the device's qualified services.
final Provider<CatalogueVisibilityTrajectories>
    catalogueVisibilityTrajectoriesProvider =
    Provider<CatalogueVisibilityTrajectories>((Ref ref) {
  final IQualifiedObservingEphemeris ephemeris =
      ref.watch(qualifiedObservingEphemerisProvider);
  final CatalogueDeviceObserving device = ref.watch(catalogueObservingProvider);
  return CatalogueVisibilityTrajectories(
    ephemeris: ephemeris,
    observing: device,
    fixedSky: ephemeris is IFixedSkyObservingEphemeris
        ? ephemeris as IFixedSkyObservingEphemeris
        : null,
    resolveOrbit: device.resolveExactProviderOrbit,
  );
});

// --- The sky snapshot ------------------------------------------------------------------

enum _SkyState { pending, ready, withheld }

/// The sky as the producer sees it, comparable by content so a recompute that changes nothing notifies
/// nobody (a minute tick re-runs the shared night inputs but leaves the sky as it was).
@immutable
final class _SkySnapshot extends Equatable {
  const _SkySnapshot(
      this.state, this.key, this.fingerprint, this.availability, this.limits,
      {this.set});

  const _SkySnapshot.pending()
      : state = _SkyState.pending,
        key = null,
        fingerprint = '',
        availability = null,
        limits = const <InputLimit>[],
        set = null;

  factory _SkySnapshot.of(AsyncValue<CurrentInput<SkySampleSet>> async) {
    if (async.hasError && !async.isLoading) {
      return const _SkySnapshot(_SkyState.withheld, null, '', null, <InputLimit>[
        InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed,
            retryable: true),
      ]);
    }
    final CurrentInput<SkySampleSet>? input = async.valueOrNull;
    if (input == null || input.isLoading) return const _SkySnapshot.pending();
    final SkySampleSet? set = input.value;
    if (set == null) {
      return _SkySnapshot(
          _SkyState.withheld, input.key, '', input.availability, input.limits);
    }
    return _SkySnapshot(_SkyState.ready, input.key, skyFingerprint(set),
        input.availability, input.limits,
        set: set);
  }

  final _SkyState state;
  final ObserverInputKey? key;
  final String fingerprint;
  final Availability? availability;
  final List<InputLimit> limits;
  final SkySampleSet? set;

  @override
  List<Object?> get props =>
      <Object?>[state, key, fingerprint, availability, limits];
}

// --- The scientific provider ------------------------------------------------------------

/// The classified night of request's object for the selected observer, or null while an input is still
/// being settled. A new place, height, night, photometry or sky is a new calculation in the same frame; a
/// minute tick is not.
final AutoDisposeFutureProviderFamily<CatalogueVisibilityScience?,
        CatalogueVisibilityRequest> catalogueVisibilityScienceProvider =
    FutureProvider.autoDispose
        .family<CatalogueVisibilityScience?, CatalogueVisibilityRequest>(
            (Ref ref, CatalogueVisibilityRequest request) async {
  final ObserverInputKey? skyKey = ref.watch(skySamplesInputKeyProvider);
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  final _SkySnapshot snapshot =
      ref.watch(skySamplesResultProvider.select(_SkySnapshot.of));
  if (skyKey == null || site == null) return null;
  if (snapshot.state == _SkyState.pending || snapshot.key != skyKey) {
    return null;
  }

  CatalogueVisibilityScience withheld(
          CatalogueVisibilityCause cause, CatalogueGuidanceRetry retry) =>
      CatalogueVisibilityScience.unavailable(cause,
          nightStart: skyKey.instant ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          nightEnd: skyKey.instant ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          magnitude: request.subject.object.magnitude,
          retry: retry);

  if (snapshot.state == _SkyState.withheld) {
    final bool zone = snapshot.limits
        .any((InputLimit l) => l.input == GuidanceInput.lightPollution);
    final bool retryable = snapshot.limits.any((InputLimit l) => l.retryable);
    return withheld(
        zone
            ? CatalogueVisibilityCause.unavailableZone
            : CatalogueVisibilityCause.skyUnavailable,
        retryable ? CatalogueGuidanceRetry.sky : CatalogueGuidanceRetry.none);
  }

  final SkySampleSet set = snapshot.set!;
  // The sample set must stand on the models, place and night the key names.
  const double tolerance = 1e-9;
  if (set.model != skySamplesModel ||
      set.verdictModel != skyVerdictModel ||
      (set.latitude - skyKey.latitude).abs() > tolerance ||
      (set.longitude - skyKey.longitude).abs() > tolerance ||
      (set.latitude - site.latitudeDegrees).abs() > tolerance ||
      (set.longitude - site.longitudeDegrees).abs() > tolerance) {
    return withheld(
        CatalogueVisibilityCause.skyUnavailable, CatalogueGuidanceRetry.none);
  }

  final CatalogueVisibilityKey key = CatalogueVisibilityKey(
    observer: ObserverInputKey(
      latitude: skyKey.latitude,
      longitude: skyKey.longitude,
      model: catalogueVisibilityModel,
      instant: skyKey.instant,
      identity: skyKey.identity,
      astronomyHeight: skyKey.astronomyHeight,
    ),
    subject: request.subject,
    sky: snapshot.fingerprint,
  );
  final CatalogueVisibilityTrajectories trajectories =
      ref.watch(catalogueVisibilityTrajectoriesProvider);
  final CatalogueVisibilityScheduler scheduler =
      ref.watch(catalogueVisibilitySchedulerProvider);
  bool disposed = false;
  ref.onDispose(() => disposed = true);
  final bool stale = snapshot.availability == Availability.stale;
  // Staleness is not part of the key: it changes no calculated value, only a disclosure. The settled copy
  // is always built as not stale and the current flag is applied to what is read from it (CR-01).
  final CatalogueVisibilityScience? settled = await scheduler.run(
    key,
    priority: request.priority,
    wanted: () => !disposed,
    compute: () => assembleCatalogueVisibility(
        subject: request.subject,
        trajectories: trajectories,
        site: site,
        set: set,
        cloudStale: false),
  );
  return settled?.withCloudStale(stale: stale);
});

// --- Words ----------------------------------------------------------------------------

/// The Objects tag: the words of one shared pill, a separate local window, and an optional note.
@immutable
final class CatalogueVisibilityTag extends Equatable {
  const CatalogueVisibilityTag(this.label,
      {this.window, this.note, this.quiet = false});

  final String label;
  final String? window;
  final String? note;

  /// A state with no verdict (pending, unavailable) reads as the quiet info pill.
  final bool quiet;

  /// The pill's tint for a verdict label; null for a state with no verdict. The tint is supplementary:
  /// the words carry the meaning.
  AstrTone? get tone => quiet
      ? null
      : switch (label) {
          'Excellent' => AstrTone.auroraGreen,
          'Good' => AstrTone.deepSpace,
          'Fair' => AstrTone.sodiumAirglow,
          'Poor' || 'Very poor' => AstrTone.oxygenAirglow,
          'Too cloudy' || 'Not visible' || 'Ended' => AstrTone.spaceGrey,
          _ => null,
        };

  @override
  List<Object?> get props => <Object?>[label, window, note, quiet];
}

/// The tag of a night with no opportunity at all, for a consumer that has no science to project (an event
/// whose allowed window never meets the night). The same words and tone the projection gives Not visible.
const CatalogueVisibilityTag kCatalogueNotVisibleTag =
    CatalogueVisibilityTag('Not visible');

/// The guidance card's six states, by the same names the component uses.
enum CatalogueGuidanceKind {
  loading,
  rated,
  noWindow,
  cloudOnly,
  unavailable,
  unknownBrightness
}

/// The mark before a rated verdict.
enum CatalogueGuidanceMark { eye, clock }

/// The detail page's card: the verdict, its reason line, and its one pill.
@immutable
final class CatalogueGuidanceWords extends Equatable {
  const CatalogueGuidanceWords(this.kind,
      {this.verdict,
      this.reason,
      this.note,
      this.mark = CatalogueGuidanceMark.eye,
      this.retry = CatalogueGuidanceRetry.none});

  final CatalogueGuidanceKind kind;
  final String? verdict;
  final String? reason;
  final String? note;
  final CatalogueGuidanceMark mark;
  final CatalogueGuidanceRetry retry;

  @override
  List<Object?> get props =>
      <Object?>[kind, verdict, reason, note, mark, retry];
}

/// What a consumer reads.
enum CatalogueVisibilityPhase {
  /// The identity is shown; the visibility is still being settled.
  pending,

  /// The object has no model here (a satellite, the Sun, a constellation): nothing is drawn.
  unsupported,

  /// A result, positive, negative or unavailable, with its words.
  settled,
}

/// The shared result at the observer's reference instant: the typed [visibility] and the words of both
/// surfaces. Equal reads do not rebuild a widget.
@immutable
final class CatalogueVisibilityRead extends Equatable {
  const CatalogueVisibilityRead._(this.phase,
      {this.visibility, this.tag, this.guidance, this.clock});

  /// A settled result with its words, for the projection and for a fixture that shows one.
  const CatalogueVisibilityRead.settled(
      {CatalogueVisibility? visibility,
      CatalogueVisibilityTag? tag,
      CatalogueGuidanceWords? guidance,
      CatalogueVisibilityClock? clock})
      : this._(CatalogueVisibilityPhase.settled,
            visibility: visibility, tag: tag, guidance: guidance, clock: clock);

  const CatalogueVisibilityRead.pending()
      : this._(CatalogueVisibilityPhase.pending,
            tag: const CatalogueVisibilityTag('Checking visibility',
                quiet: true),
            guidance:
                const CatalogueGuidanceWords(CatalogueGuidanceKind.loading));

  const CatalogueVisibilityRead.unsupported()
      : this._(CatalogueVisibilityPhase.unsupported,
            guidance: const CatalogueGuidanceWords(
                CatalogueGuidanceKind.unavailable,
                note: 'No naked-eye guidance for this object'));

  final CatalogueVisibilityPhase phase;

  /// The typed result, for a settled read.
  final CatalogueVisibility? visibility;

  /// The window's local label, for a rated read.
  final CatalogueVisibilityClock? clock;

  /// The Objects tag; null when [phase] is unsupported.
  final CatalogueVisibilityTag? tag;

  /// The detail card.
  final CatalogueGuidanceWords? guidance;

  @override
  List<Object?> get props => <Object?>[phase, visibility, clock, tag, guidance];
}

const List<String> _weekdays = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun'
];
const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];

/// "03:05", from an hour and a minute.
String _hhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// The words that give how long ago a saved forecast is: `4 min`, `3 h`, `2 days`.
String catalogueAgoWords(Duration age) {
  if (age.isNegative || age < const Duration(minutes: 1)) {
    return 'under a minute';
  }
  if (age < const Duration(hours: 1)) return '${age.inMinutes} min';
  if (age < const Duration(hours: 48)) return '${age.inHours} h';
  return '${age.inDays} days';
}

/// The observer's local calendar for the words: times, dates and offsets from the selected place.
final class _Local {
  _Local(this.observer, this.now);

  final AstrContext observer;
  final DateTime now;

  DateTime at(DateTime utc) => observerTime(observer.location, utc);
  Duration offsetAt(DateTime utc) => at(utc).timeZoneOffset;

  String clock(DateTime utc) {
    final DateTime t = at(utc);
    return _hhmm(t.hour, t.minute);
  }

  String date(DateTime utc) {
    final DateTime t = at(utc);
    return '${_weekdays[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
  }

  bool sameDay(DateTime a, DateTime b) {
    final DateTime x = at(a);
    final DateTime y = at(b);
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  /// Tonight and now belong to the current time of the current date only.
  bool get tonight => observer.isCurrentTime;

  /// A selected time on another day than today names its date.
  bool get otherDay =>
      !observer.isCurrentTime && !sameDay(observer.selectedDate, now);
}

String _tierWords(CatalogueVisibilityTier tier) => switch (tier) {
      CatalogueVisibilityTier.excellent => 'Excellent',
      CatalogueVisibilityTier.good => 'Good',
      CatalogueVisibilityTier.fair => 'Fair',
      CatalogueVisibilityTier.poor => 'Poor',
      CatalogueVisibilityTier.veryPoor => 'Very poor',
    };

String _dayOffsetWords(int dayOffset) => switch (dayOffset) {
      0 => '',
      1 => ' tomorrow',
      -1 => ' yesterday',
      final int n => n > 0 ? ' in $n days' : ' ${-n} days ago',
    };

/// The plain words of an unavailable cause, for a row's quiet pill and the card's one pill.
String catalogueUnavailableWords(CatalogueVisibilityCause cause,
        {CataloguePositionLimit? limit}) =>
    switch (cause) {
      CatalogueVisibilityCause.unsupportedPosition =>
        limit?.pill ?? 'Position not supported',
      CatalogueVisibilityCause.staleOrbit => 'Orbit data too old',
      CatalogueVisibilityCause.calculationFailed =>
        'Guidance calculation unavailable',
      CatalogueVisibilityCause.unknownBrightness => 'Brightness unknown',
      CatalogueVisibilityCause.incompatibleBrightness =>
        "Brightness can't be compared · No naked-eye verdict",
      CatalogueVisibilityCause.unsupportedFamily =>
        'No naked-eye guidance for this object',
      CatalogueVisibilityCause.unavailableZone =>
        'Sky brightness unavailable for this place',
      CatalogueVisibilityCause.skyUnavailable => 'Sky conditions unavailable',
      CatalogueVisibilityCause.noAstronomicalNight =>
        'No astronomical night here on this date',
    };

/// The cloud disclosure that changes what a result means, or null: the forecast is not included, or it is a
/// saved copy.
String? _cloudNote(
    CatalogueVisibilityScience science, CatalogueVisibility v, DateTime now,
    {required bool card}) {
  if (v.cloudIncluded == false) {
    return card
        ? 'Cloud forecast unavailable · Clouds not included'
        : 'Clouds not included';
  }
  final DateTime? saved = science.cloudSavedAt;
  if (science.cloudStale && saved != null && (v.cloudIncluded ?? false)) {
    final String ago = catalogueAgoWords(now.toUtc().difference(saved));
    return card
        ? 'Cloud forecast saved $ago ago · Clouds may have changed'
        : 'Cloud forecast saved $ago ago';
  }
  return null;
}

/// Projects the classified [science] at the observer's reference instant and words it for both surfaces.
CatalogueVisibilityRead projectCatalogueVisibility(
    CatalogueVisibilityScience science, AstrContext observer,
    {required DateTime now}) {
  final _Local local = _Local(observer, now);
  final DateTime reference = observer.selectedDate.toUtc();
  final CatalogueVisibility v = science.at(reference);
  final CatalogueVisibilityClock? clock = v.clock(local.offsetAt);
  final String? magnitude = science.magnitude?.toStringAsFixed(1);
  final String magnitudeWords = v.magnitudeEstimated
      ? 'Estimated magnitude $magnitude'
      : 'Magnitude $magnitude';
  final String night = local.tonight ? "tonight's" : "that night's";
  final String nightName =
      local.tonight ? 'tonight' : 'on ${local.date(reference)}';

  switch (v.status) {
    case CatalogueVisibilityStatus.rated:
      final CatalogueVisibilityWindow window = v.window!;
      final CatalogueVisibilityClock c = clock!;
      final String time = _hhmm(c.hour, c.minute);
      final String windowWords =
          '${c.kind == CatalogueVisibilityClockKind.until ? 'until' : 'from'} $time${_dayOffsetWords(c.dayOffset)}';
      final String? rowNote = _cloudNote(science, v, now, card: false);
      final String? cardNote = _cloudNote(science, v, now, card: true);
      final double? limit =
          science.limitingMagnitudeAt(window.start, window.end);
      final double? peak = science.peakAltitude(window.start, window.end);
      final String verdict;
      CatalogueGuidanceMark mark = CatalogueGuidanceMark.eye;
      if (v.windowOngoing) {
        verdict = local.tonight
            ? 'Visible now'
            : local.otherDay
                ? 'Visible on ${local.date(reference)} at ${local.clock(reference)}'
                : 'Visible at ${local.clock(reference)}';
      } else {
        mark = CatalogueGuidanceMark.clock;
        verdict = local.otherDay
            ? 'Best on ${local.date(window.start)} at $time'
            : 'Best at $time';
      }
      final String reason = <String>[
        if (limit == null)
          '$magnitudeWords.'
        else
          '$magnitudeWords against $night limit of about ${limit.toStringAsFixed(1)} here.',
        if (peak != null) 'Peaks at ${peak.round()}°.',
        if (v.twilightEstimate) 'Estimated for a bright planet in twilight.',
      ].join(' ');
      return CatalogueVisibilityRead._(CatalogueVisibilityPhase.settled,
          visibility: v,
          clock: clock,
          tag: CatalogueVisibilityTag(_tierWords(v.tier!),
              window: windowWords, note: rowNote),
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
              verdict: verdict,
              reason: reason,
              note: cardNote,
              mark: mark,
              retry: v.cloudIncluded == false
                  ? CatalogueGuidanceRetry.sky
                  : CatalogueGuidanceRetry.none));
    case CatalogueVisibilityStatus.tooCloudy:
      return CatalogueVisibilityRead._(CatalogueVisibilityPhase.settled,
          visibility: v,
          tag: const CatalogueVisibilityTag('Too cloudy'),
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.cloudOnly,
              verdict: 'Too cloudy',
              reason:
                  'Forecast cloud covers every hour this object would otherwise be usable $nightName.',
              note: _cloudNote(science, v, now, card: true)));
    case CatalogueVisibilityStatus.ended:
      final DateTime endedAt = v.endedAt!;
      final String endedClock = local.clock(endedAt);
      return CatalogueVisibilityRead._(CatalogueVisibilityPhase.settled,
          visibility: v,
          tag: CatalogueVisibilityTag('Ended', window: 'ended $endedClock'),
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.noWindow,
              verdict: 'Ended at $endedClock',
              reason:
                  'The last suitable window has passed and none is left $nightName.',
              note: _cloudNote(science, v, now, card: true)));
    case CatalogueVisibilityStatus.notVisible:
      final double? peak = science.nightPeak;
      final double? limit = science.nightLimit;
      final String reason;
      if (peak != null && peak <= 0) {
        reason = 'Stays below the horizon from here.';
      } else if (peak != null &&
          peak <= CatalogueVisibilityClassification.usableAltitudeAbove) {
        reason =
            'Stays below ${CatalogueVisibilityClassification.usableAltitudeAbove.round()}° from here.';
      } else if (science.magnitude != null &&
          limit != null &&
          science.magnitude! > limit) {
        reason =
            '$magnitudeWords is fainter than $night limit of about ${limit.toStringAsFixed(1)} here.';
      } else {
        reason =
            'No part of the night is both dark enough and high enough from here.';
      }
      return CatalogueVisibilityRead._(CatalogueVisibilityPhase.settled,
          visibility: v,
          tag: kCatalogueNotVisibleTag,
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.noWindow,
              verdict: 'Not observable $nightName', reason: reason));
    case CatalogueVisibilityStatus.unavailable:
      final CatalogueVisibilityCause cause =
          v.cause ?? CatalogueVisibilityCause.calculationFailed;
      final String words =
          catalogueUnavailableWords(cause, limit: science.limit);
      if (cause == CatalogueVisibilityCause.unsupportedFamily) {
        return const CatalogueVisibilityRead.unsupported();
      }
      final CatalogueGuidanceWords guidance = switch (cause) {
        CatalogueVisibilityCause.unknownBrightness =>
          const CatalogueGuidanceWords(CatalogueGuidanceKind.unknownBrightness),
        CatalogueVisibilityCause.noAstronomicalNight => CatalogueGuidanceWords(
            CatalogueGuidanceKind.noWindow,
            verdict: 'Not observable $nightName',
            reason: 'There is no astronomical night here on this date.'),
        _ => CatalogueGuidanceWords(CatalogueGuidanceKind.unavailable,
            note: words, retry: science.retry),
      };
      return CatalogueVisibilityRead._(CatalogueVisibilityPhase.settled,
          visibility: v,
          tag: CatalogueVisibilityTag(
              switch (cause) {
                CatalogueVisibilityCause.noAstronomicalNight =>
                  'No astronomical night',
                // A row has little room: the card keeps the full sentence.
                CatalogueVisibilityCause.incompatibleBrightness =>
                  kCatalogueBrightnessNotComparable,
                _ => words,
              },
              quiet: true),
          guidance: guidance);
  }
}

// --- The projection provider -------------------------------------------------------------

/// The shared result for the request's object at the observer's reference instant. It is cheap: it words the
/// intervals the scientific provider classified and asks for nothing.
final AutoDisposeProviderFamily<CatalogueVisibilityRead,
        CatalogueVisibilityRequest> catalogueVisibilityProvider =
    Provider.autoDispose
        .family<CatalogueVisibilityRead, CatalogueVisibilityRequest>(
            (Ref ref, CatalogueVisibilityRequest request) {
  if (!request.subject.scored) {
    return const CatalogueVisibilityRead.unsupported();
  }
  final AsyncValue<CatalogueVisibilityScience?> science =
      ref.watch(catalogueVisibilityScienceProvider(request));
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final DateTime now = ref.watch(observerClockProvider)();
  if (observer == null) return const CatalogueVisibilityRead.pending();
  return science.when(
    loading: () => const CatalogueVisibilityRead.pending(),
    error: (Object _, StackTrace __) => const CatalogueVisibilityRead._(
        CatalogueVisibilityPhase.settled,
        tag: CatalogueVisibilityTag('Guidance calculation unavailable',
            quiet: true),
        guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.unavailable,
            note: 'Guidance calculation unavailable',
            retry: CatalogueGuidanceRetry.calculation)),
    data: (CatalogueVisibilityScience? s) => s == null
        ? const CatalogueVisibilityRead.pending()
        : projectCatalogueVisibility(s, observer, now: now),
  );
});

/// Asks again for what [retry] names, and only that: the object's own geometry, or the shared sky.
void retryCatalogueVisibility(WidgetRef ref, CatalogueVisibilityRequest request,
    CatalogueGuidanceRetry retry) {
  switch (retry) {
    case CatalogueGuidanceRetry.none:
      return;
    case CatalogueGuidanceRetry.calculation:
      ref.invalidate(catalogueVisibilityScienceProvider(request));
    case CatalogueGuidanceRetry.sky:
      // The shared sky is the selected night's family member (D-21): refresh it with its reader.
      final DateTime? frame = ref.read(selectedNightFrameProvider);
      ref.invalidate(skySamplesResultProvider);
      if (frame != null) ref.invalidate(skySamplesResultFamily(frame));
  }
}

// --- Rows ----------------------------------------------------------------------------

/// An Objects row's identity: the route key it opens and the family it was listed under.
@immutable
final class CatalogueRowRef extends Equatable {
  const CatalogueRowRef(this.routeKey, this.family);

  final String routeKey;
  final ObjectFamily family;

  @override
  List<Object?> get props => <Object?>[routeKey, family];
}

/// Whether a row of [family] can carry a visibility tag: a star, a deep-sky object or a solar-system body.
/// Small bodies, satellites and constellations keep their identity and the detail page's own limit.
bool catalogueFamilyHasTag(ObjectFamily family) =>
    family == ObjectFamily.star ||
    family == ObjectFamily.deepSky ||
    family == ObjectFamily.solarSystem;

/// The subject of a row, resolved from the repository the detail page reads; null for an identity it holds
/// no object for (an online result not yet opened) or one that is not scored. The row's identity never
/// waits on it.
final AutoDisposeFutureProviderFamily<CatalogueVisibilitySubject?,
        CatalogueRowRef> catalogueRowSubjectProvider =
    FutureProvider.autoDispose
        .family<CatalogueVisibilitySubject?, CatalogueRowRef>(
            (Ref ref, CatalogueRowRef row) async {
  if (!catalogueFamilyHasTag(row.family)) return null;
  final DataEnvelope<CelestialObject> envelope =
      await ref.read(catalogRepositoryProvider).getObjectData(row.routeKey);
  final CelestialObject? object = envelope.payload;
  if (object == null) return null;
  final CatalogueVisitRecorder recorder =
      ref.read(catalogueVisitRecorderProvider);
  final CatalogueVisibilitySubject subject = CatalogueVisibilitySubject(
      object: object,
      id: recorder.canonicalIdFor(object.id) ??
          recorder.canonicalIdFor(row.routeKey));
  return subject.scored ? subject : null;
});

/// A row's pill for an extended source (a galaxy, nebula, cluster or comet), whose total magnitude cannot be
/// held against the point-source limit. The browse list draws nothing for it.
const String kCatalogueBrightnessNotComparable = "Brightness can't be compared";

/// The tag of one displayed row, or null when the row has none to draw. It is asked only for rows the list
/// builds, so work follows what is on screen and the scheduler's limits.
final AutoDisposeProviderFamily<CatalogueVisibilityTag?, CatalogueRowRef>
    catalogueRowTagProvider = Provider.autoDispose
        .family<CatalogueVisibilityTag?, CatalogueRowRef>(
            (Ref ref, CatalogueRowRef row) {
  if (!catalogueFamilyHasTag(row.family)) return null;
  final AsyncValue<CatalogueVisibilitySubject?> subject =
      ref.watch(catalogueRowSubjectProvider(row));
  return subject.when(
    loading: () => const CatalogueVisibilityRead.pending().tag,
    error: (Object _, StackTrace __) => null,
    data: (CatalogueVisibilitySubject? s) => s == null
        ? null
        : ref
            .watch(catalogueVisibilityProvider(CatalogueVisibilityRequest(s)))
            .tag,
  );
});

/// The request the detail page makes for [object]: the same subject a row builds, at priority.
CatalogueVisibilityRequest catalogueDetailVisibilityRequest(
    WidgetRef ref, CelestialObject object) {
  final CatalogueVisitRecorder recorder =
      ref.read(catalogueVisitRecorderProvider);
  return CatalogueVisibilityRequest(
      CatalogueVisibilitySubject(
          object: object, id: recorder.canonicalIdFor(object.id)),
      priority: true);
}

/// Exposed for tests that need to see how a key is formed.
@visibleForTesting
CatalogueVisibilityKey debugCatalogueVisibilityKey(ObserverInputKey observer,
        CatalogueVisibilitySubject subject, SkySampleSet set) =>
    CatalogueVisibilityKey(
        observer: observer, subject: subject, sky: skyFingerprint(set));
