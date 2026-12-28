// How a lunar eclipse is rated on one night (Phase 19 plan 20; owner decision OQ-6 for the validity rule and
// OQ-4C for how an eclipse shows across dates, `19-OWNER-DECISIONS.md`; docs/celestial-events.md, "Lunar
// eclipses").
//
// An eclipse is a bounded, time-critical event: its viewing window is its fixed contact interval (first to
// last contact with the umbra for an umbral eclipse, with the penumbra for a penumbral one), not a margin
// around an instant, and a bad moment cannot be traded for a better one the next night. It is therefore not
// rated by the star scorer's limits. It is rated by how much of its contact interval is observable:
//
//   observable = contact interval  intersect  the night  intersect  the Moon at or above
//                [kEclipseMinAltitudeDegrees]  (and, when a forecast covers it, the usable cloud hours)
//
//   share      = observable time / the whole contact interval
//
// A lunar eclipse needs no dark-sky test (the eclipsed Moon is the target and the eclipse is the point), so
// no sky hour is read. The result is built from the shared CatalogueVisibility type, wrapped in the shared
// science object, so the words, the tones and the cloud notes come from `projectCatalogueVisibility`; no
// word is typed here, and no scorer constant is added (the usable cloud limit is the scorer's own).
//
// Every threshold below is a LABELLED PROPOSAL the owner accepted (OQ-6): the Moon minimum altitude of
// 5 degrees and the shares of 90, 60, 30 and 10 percent of the contact interval for Excellent, Good, Fair and
// Poor. A share above zero but under 10 percent is Very poor. They are design choices, not measurements.
//
// Like the scorer, the rating is of what is left of the observable interval from the reference instant: a
// future eclipse or another night counts all of it, an eclipse under way counts what has not yet passed,
// and one that is over is Ended.
//
// Across dates (OQ-4C, greatest-night): an eclipse is listed under the observing night that contains its
// greatest eclipse only (`eventFramesOf`); this rule rates the part of the contact interval that falls in
// the night it is asked about, against the whole interval, so an eclipse that straddles two nights is
// never rated twice.
//
// A solar eclipse (Phase 19 plan 34) is rated the same way on the window of the SITE, not the global one:
// its viewing window is the local first to last contact (`EventVisibilityInput.localWindow`, from
// `solarEclipseLocal`), and the share is the part of that window with the Sun at or above
// [kEclipseMinAltitudeDegrees], against the whole local window. It is a daytime event, so the night is
// not part of it at all (no night interval is intersected, no dark-sky or sky hour is read), and the
// forecast cloud over the local window decides Too cloudy exactly as for a lunar eclipse. A site the
// Moon's shadow never reaches has no local window and is Not visible; a date past the qualified
// Earth-rotation range arrives as a geometry cause with its limit and is unavailable. This rule states no
// eye-safety advice and adds no word.
import 'dart:math' as math;

import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/services/catalogue_visibility.dart';
import '../../../catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityScience;
import '../entities/celestial_event.dart';
import '../entities/event_target.dart';
import '../entities/event_type.dart';
import '../entities/event_visibility.dart';
import 'event_visibility_rules.dart';

/// The lowest altitude, in degrees, at which the eclipsed body counts as observable. A proposal (OQ-6),
/// stated by the owner for the eclipsed Moon; plan 19-34 applies the same single limit to the Sun for a
/// solar eclipse, since the owner recorded one minimum altitude and no other.
const double kEclipseMinAltitudeDegrees = 5;

/// The share of the contact interval that must be observable for each tier. Proposals (OQ-6). A share above
/// zero but under [kEclipsePoorShare] is the lowest tier.
const double kEclipseExcellentShare = 0.90;
const double kEclipseGoodShare = 0.60;
const double kEclipseFairShare = 0.30;
const double kEclipsePoorShare = 0.10;

/// The tier of an observable [share] of the contact interval, or null when none of it is observable.
CatalogueVisibilityTier? eclipseTierForShare(double share) {
  if (!share.isFinite || share <= 0) return null;
  if (share >= kEclipseExcellentShare) return CatalogueVisibilityTier.excellent;
  if (share >= kEclipseGoodShare) return CatalogueVisibilityTier.good;
  if (share >= kEclipseFairShare) return CatalogueVisibilityTier.fair;
  if (share >= kEclipsePoorShare) return CatalogueVisibilityTier.poor;
  return CatalogueVisibilityTier.veryPoor;
}

const int _hourMs = 3600000;

/// One half-open observable span in epoch milliseconds.
typedef _Span = (int, int);

/// Rates a bounded eclipse event: a lunar eclipse on its fixed contact interval, a solar eclipse on the
/// local window of the site.
final class EclipseVisibilityRule implements EventVisibilityRule {
  const EclipseVisibilityRule();

  @override
  EventVisibility evaluate(EventVisibilityInput input) {
    final DateTime reference = input.reference.toUtc();
    final CelestialEvent event = input.event;
    if (!event.isRateable) {
      return EventVisibility.informational(reference: reference);
    }
    if (event.type == EventType.solarEclipse) return _evaluateSolar(input);
    final DateTime? allowedStart = event.allowedStartUtc?.toUtc();
    final DateTime? allowedEnd = event.allowedEndUtc?.toUtc();
    if (allowedStart == null || allowedEnd == null) {
      return EventVisibility.informational(reference: reference);
    }

    // The interval rated: the contact interval inside the night. A frame with no night (the Sun stays up)
    // has no night interval to intersect, so the contact interval stands alone and altitude decides; the
    // evaluation then needs the Moon's altitude, and without it there is no verdict.
    final NightInterval? night = input.night;
    final DateTime start;
    final DateTime end;
    if (night == null) {
      if (!input.noNight || (input.geometries.isEmpty && input.geometryCause == null)) {
        return EventVisibility.noNight(reference: reference);
      }
      start = allowedStart;
      end = allowedEnd;
    } else {
      final EventClip? clip = clipToAllowedWindow(event, night);
      if (clip == null) return EventVisibility.noOpportunity(reference: reference);
      start = clip.start;
      end = clip.end;
    }

    EventVisibility unavailable(CatalogueVisibilityCause cause, {CataloguePositionLimit? limit}) =>
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(cause, nightStart: start, nightEnd: end, limit: limit),
            reference);

    final List<EventTarget> targets = event.targets;
    if (targets.length != 1 ||
        targets.single is! BodyEventTarget ||
        (targets.single as BodyEventTarget).body != CelestialBody.moon) {
      return unavailable(CatalogueVisibilityCause.unsupportedPosition);
    }
    if (input.geometryCause != null) {
      return unavailable(input.geometryCause!, limit: input.geometryLimit);
    }
    if (input.geometries.length != 1) {
      return unavailable(CatalogueVisibilityCause.calculationFailed);
    }
    return _rate(input, reference, input.geometries.single, start, end, allowedEnd.difference(allowedStart));
  }

  /// A solar eclipse on the window of the site (plan 19-34): no night, the Sun's altitude, the local
  /// first-to-last contact interval as the denominator.
  EventVisibility _evaluateSolar(EventVisibilityInput input) {
    final DateTime reference = input.reference.toUtc();
    final CelestialEvent event = input.event;
    final DateTime? globalStart = event.allowedStartUtc?.toUtc();
    final DateTime? globalEnd = event.allowedEndUtc?.toUtc();
    if (globalStart == null || globalEnd == null) {
      return EventVisibility.informational(reference: reference);
    }
    final EventLocalWindow? local = input.localWindow;
    if (local == null) {
      // No local window: either the Moon's shadow never touches this place (complete evidence, Not visible)
      // or the localizer could not say (a typed cause and its limit, never a guessed time).
      final CatalogueVisibilityCause? cause = input.geometryCause;
      if (cause == null) return EventVisibility.noOpportunity(reference: reference);
      return EventVisibility.projected(
          CatalogueVisibilityScience.unavailable(cause,
              nightStart: globalStart, nightEnd: globalEnd, limit: input.geometryLimit),
          reference);
    }
    final DateTime start = local.start.toUtc();
    final DateTime end = local.end.toUtc();

    EventVisibility unavailable(CatalogueVisibilityCause cause, {CataloguePositionLimit? limit}) =>
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(cause, nightStart: start, nightEnd: end, limit: limit),
            reference);

    if (!end.isAfter(start)) return unavailable(CatalogueVisibilityCause.calculationFailed);
    final List<EventTarget> targets = event.targets;
    if (targets.length != 1 ||
        targets.single is! BodyEventTarget ||
        (targets.single as BodyEventTarget).body != CelestialBody.sun) {
      return unavailable(CatalogueVisibilityCause.unsupportedPosition);
    }
    if (input.geometryCause != null) {
      return unavailable(input.geometryCause!, limit: input.geometryLimit);
    }
    if (input.geometries.length != 1) {
      return unavailable(CatalogueVisibilityCause.calculationFailed);
    }
    return _rate(input, reference, input.geometries.single, start, end, end.difference(start));
  }

  /// The rating of the observable part of `[start, end)` against [whole], the interval a share is of.
  EventVisibility _rate(EventVisibilityInput input, DateTime reference, CatalogueVisibilityGeometry geometry,
      DateTime start, DateTime end, Duration whole) {
    EventVisibility unavailable(CatalogueVisibilityCause cause, {CataloguePositionLimit? limit}) =>
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(cause, nightStart: start, nightEnd: end, limit: limit),
            reference);

    final List<_Span>? observable = _observableSpans(geometry, start, end);
    if (observable == null) return unavailable(CatalogueVisibilityCause.calculationFailed);
    // The body never reaches the minimum altitude while the eclipse is on: no opportunity at all.
    if (observable.isEmpty) return EventVisibility.noOpportunity(reference: reference);

    final _CloudSplit cloud = _splitByCloud(observable, input.cloudHours);
    final _Projection projection = _Projection(
      contactMs: whole.inMilliseconds,
      startMs: start.millisecondsSinceEpoch,
      endMs: end.millisecondsSinceEpoch,
      clear: observable,
      forecast: cloud.usable,
      cloudMissing: cloud.missing,
    );
    return EventVisibility.projected(
        CatalogueVisibilityScience.classified(
          classification: CatalogueVisibilityClassification.projected(
              nightStart: start, nightEnd: end, projection: projection.at),
          geometry: geometry,
          sky: const <CatalogueSkyHour>[],
          magnitude: null,
          nightStart: start,
          nightEnd: end,
          cloudSavedAt: input.cloudSavedAt,
          cloudStale: input.cloudStale,
        ),
        reference);
  }
}

/// The spans of `[start, end)` in which the Moon is at or above [kEclipseMinAltitudeDegrees], by the straight
/// line between consecutive samples; null when the geometry is not a usable curve over the interval (fewer
/// than two samples, not finite, a gap longer than the step, or not covering the interval).
List<_Span>? _observableSpans(CatalogueVisibilityGeometry geometry, DateTime start, DateTime end) {
  final int lo = start.millisecondsSinceEpoch;
  final int hi = end.millisecondsSinceEpoch;
  final int stepMs = geometry.step.inMilliseconds;
  final List<(int, double)> samples = <(int, double)>[
    for (final CatalogueGeometrySample s in geometry.samples) (s.utc.toUtc().millisecondsSinceEpoch, s.altitudeDegrees),
  ];
  if (stepMs <= 0 ||
      hi <= lo ||
      samples.length < 2 ||
      !samples.every(((int, double) s) => s.$2.isFinite)) {
    return null;
  }
  for (int i = 1; i < samples.length; i++) {
    final int gap = samples[i].$1 - samples[i - 1].$1;
    if (gap <= 0 || gap > stepMs) return null;
  }
  if (samples.first.$1 > lo || samples.last.$1 < hi) return null;

  final List<_Span> spans = <_Span>[];
  for (int i = 0; i + 1 < samples.length; i++) {
    final (int t0, double a0) = samples[i];
    final (int t1, double a1) = samples[i + 1];
    final int a = math.max(t0, lo);
    final int b = math.min(t1, hi);
    if (b <= a) continue;
    final double altA = a0 + (a1 - a0) * ((a - t0) / (t1 - t0));
    final double altB = a0 + (a1 - a0) * ((b - t0) / (t1 - t0));
    final _Span? piece = _atOrAbove(a, b, altA, altB, kEclipseMinAltitudeDegrees);
    if (piece != null) _add(spans, piece);
  }
  return spans;
}

/// The part of `[a, b]` where a linearly changing altitude is at least [level]; the crossing is rounded to
/// the nearest millisecond.
_Span? _atOrAbove(int a, int b, double altA, double altB, double level) {
  final bool okA = altA >= level;
  final bool okB = altB >= level;
  if (okA && okB) return (a, b);
  if (!okA && !okB) return null;
  final double f = (level - altA) / (altB - altA);
  final int t = math.min(math.max((a + f * (b - a) + 0.5).floor(), a), b);
  return okA ? (a, t) : (t, b);
}

void _add(List<_Span> spans, _Span piece) {
  if (piece.$2 <= piece.$1) return;
  if (spans.isNotEmpty && spans.last.$2 == piece.$1) {
    spans[spans.length - 1] = (spans.last.$1, piece.$2);
  } else {
    spans.add(piece);
  }
}

typedef _CloudSplit = ({List<_Span> usable, bool missing});

/// Splits [observable] by the forecast hours: the pieces in an hour whose cloud is within the scorer's usable
/// limit are usable, and `missing` is set when any observable piece lies in an hour the forecast does not
/// cover (the forecast is then not included at all, as the scorer treats it).
_CloudSplit _splitByCloud(List<_Span> observable, List<EventCloudHour> cloudHours) {
  final List<(int, double?)> hours = <(int, double?)>[
    for (final EventCloudHour h in cloudHours) (h.start.toUtc().millisecondsSinceEpoch, h.cloudFraction),
  ]..sort(((int, double?) a, (int, double?) b) => a.$1.compareTo(b.$1));
  final List<_Span> usable = <_Span>[];
  bool missing = false;
  for (final _Span span in observable) {
    int cursor = span.$1;
    while (cursor < span.$2) {
      (int, double?)? hour;
      for (final (int, double?) h in hours) {
        if (h.$1 <= cursor && cursor < h.$1 + _hourMs) {
          hour = h;
          break;
        }
      }
      if (hour == null) {
        missing = true;
        int next = span.$2;
        for (final (int, double?) h in hours) {
          if (h.$1 > cursor && h.$1 < next) next = h.$1;
        }
        cursor = next;
        continue;
      }
      final int pieceEnd = math.min(span.$2, hour.$1 + _hourMs);
      final double? fraction = hour.$2;
      if (fraction == null || !fraction.isFinite || fraction < 0 || fraction > 1) {
        missing = true;
      } else if (fraction <= CatalogueVisibilityClassification.usableCloudAtMost) {
        _add(usable, (cursor, pieceEnd));
      }
      cursor = pieceEnd;
    }
  }
  return (usable: usable, missing: missing);
}

/// The rating of one eclipse night at a reference instant, in the shared [CatalogueVisibility] words.
final class _Projection {
  _Projection({
    required this.contactMs,
    required this.startMs,
    required this.endMs,
    required this.clear,
    required this.forecast,
    required this.cloudMissing,
  });

  /// The whole contact interval, the denominator of every share.
  final int contactMs;
  final int startMs;
  final int endMs;
  final List<_Span> clear;
  final List<_Span> forecast;
  final bool cloudMissing;

  CatalogueVisibility at(DateTime reference) {
    final DateTime ref = reference.toUtc();
    final int refMs = ref.millisecondsSinceEpoch;
    final List<_Span> layer = cloudMissing ? clear : forecast;
    final int lo = math.max(refMs, startMs);
    final bool left = lo < endMs;
    final List<_Span> usableR = left ? _clip(layer, lo, endMs) : const <_Span>[];
    final List<_Span> clearR = left ? _clip(clear, lo, endMs) : const <_Span>[];
    final List<_Span> past =
        refMs > startMs ? _clip(layer, startMs, math.min(refMs, endMs)) : const <_Span>[];

    if (usableR.isNotEmpty) {
      final List<_Span> ongoing = usableR.where((_Span s) => s.$1 <= refMs).toList();
      final _Span chosen = ongoing.isNotEmpty
          ? ongoing.first
          : (List<_Span>.of(usableR)
                ..sort((_Span x, _Span y) {
                  final int byLength = (y.$2 - y.$1).compareTo(x.$2 - x.$1);
                  return byLength != 0 ? byLength : x.$1.compareTo(y.$1);
                }))
              .first;
      final int total = usableR.fold<int>(0, (int sum, _Span s) => sum + (s.$2 - s.$1));
      return CatalogueVisibility(
        status: CatalogueVisibilityStatus.rated,
        reference: ref,
        tier: eclipseTierForShare(contactMs <= 0 ? 0 : total / contactMs),
        usableDuration: Duration(milliseconds: total),
        usableWindows: <CatalogueVisibilityWindow>[for (final _Span s in usableR) _window(s)],
        window: _window(chosen),
        windowOngoing: ongoing.isNotEmpty,
        cloudIncluded: !cloudMissing,
      );
    }
    if (!cloudMissing && clearR.isNotEmpty) {
      return CatalogueVisibility(
          status: CatalogueVisibilityStatus.tooCloudy, reference: ref, cloudIncluded: true);
    }
    if (past.isNotEmpty) {
      return CatalogueVisibility(
        status: CatalogueVisibilityStatus.ended,
        reference: ref,
        cloudIncluded: !cloudMissing,
        endedAt: DateTime.fromMillisecondsSinceEpoch(past.last.$2, isUtc: true),
      );
    }
    return CatalogueVisibility(status: CatalogueVisibilityStatus.notVisible, reference: ref);
  }

  static List<_Span> _clip(List<_Span> spans, int lo, int hi) => <_Span>[
        for (final _Span s in spans)
          if (math.min(s.$2, hi) > math.max(s.$1, lo)) (math.max(s.$1, lo), math.min(s.$2, hi)),
      ];

  static CatalogueVisibilityWindow _window(_Span s) => CatalogueVisibilityWindow(
        start: DateTime.fromMillisecondsSinceEpoch(s.$1, isUtc: true),
        end: DateTime.fromMillisecondsSinceEpoch(s.$2, isUtc: true),
        strength: CatalogueVisibilityStrength.usable,
      );
}
