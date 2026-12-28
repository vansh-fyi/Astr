// How a meteor shower is rated on its peak night (Phase 19 plan 22; owner decisions OQ-4B and D-03-SOURCE in
// `19-OWNER-DECISIONS.md`; docs/celestial-events.md, "Meteor showers").
//
// A shower has no point-source magnitude, so the star scorer's limiting-magnitude comparison cannot rate it.
// It is rated on how much of the dark time of its viewing window has the radiant well up under a sky dark
// enough to see meteors:
//
//   qualifying time = the dark hours of the window (the peak instant plus or minus 12 hours, inside the night),
//                     in the hours whose limiting magnitude reaches [kMeteorMinLimitingMagnitude],
//                     with the radiant at or above [kMeteorMinRadiantAltitudeDegrees]
//                     (and, when a forecast covers it, the usable cloud hours)
//
//   share           = qualifying time / the dark time of the window
//
// The rating reads the shared `CatalogueVisibility` type, wrapped in the shared science object, so the words,
// the tones and the cloud notes come from `projectCatalogueVisibility`; no word is typed here.
//
// Every threshold below is a LABELLED PROPOSAL the owner accepted (OQ-4B): a radiant at least 20 degrees up, a
// limiting magnitude of at least 5.0 and shares of 75, 50, 25 and 10 percent of the dark time for Excellent,
// Good, Fair and Poor; a share above zero but under 10 percent is Very poor. They are design choices, not
// measurements. The hourly rate of a shower falls as its radiant sinks; the size of that effect is an
// UNVERIFIED factor (it is not applied here), which is why the radiant altitude is a threshold and not a
// weight.
//
// Like the scorer, the rating is of what is left of the qualifying time from the reference instant: a future
// peak or another night counts all of it, a peak under way counts what has not yet passed, and one that is
// over is Ended. A missing forecast is the clear-sky tier with the clouds not included, never a verdict of
// cloud; usable forecast cloud over every qualifying hour is Too cloudy.
import 'dart:math' as math;

import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/services/catalogue_visibility.dart';
import '../../../catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityScience;
import '../entities/celestial_event.dart';
import '../entities/event_target.dart';
import '../entities/event_visibility.dart';
import 'event_visibility_rules.dart';

/// The lowest altitude, in degrees, at which the radiant counts as up. A proposal (OQ-4B). The effect of the
/// radiant's altitude on the hourly rate is an unverified factor.
const double kMeteorMinRadiantAltitudeDegrees = 20;

/// The faintest limiting magnitude, at least, the sky must reach for an hour to count. A proposal (OQ-4B).
const double kMeteorMinLimitingMagnitude = 5;

/// The share of the window's dark time that must qualify for each tier. Proposals (OQ-4B). A share above zero
/// but under [kMeteorPoorShare] is the lowest tier.
const double kMeteorExcellentShare = 0.75;
const double kMeteorGoodShare = 0.50;
const double kMeteorFairShare = 0.25;
const double kMeteorPoorShare = 0.10;

/// The tier of a qualifying [share] of the dark time, or null when none of it qualifies.
CatalogueVisibilityTier? meteorTierForShare(double share) {
  if (!share.isFinite || share <= 0) return null;
  if (share >= kMeteorExcellentShare) return CatalogueVisibilityTier.excellent;
  if (share >= kMeteorGoodShare) return CatalogueVisibilityTier.good;
  if (share >= kMeteorFairShare) return CatalogueVisibilityTier.fair;
  if (share >= kMeteorPoorShare) return CatalogueVisibilityTier.poor;
  return CatalogueVisibilityTier.veryPoor;
}

const int _hourMs = 3600000;

/// One half-open span in epoch milliseconds.
typedef _Span = (int, int);

/// Rates a meteor shower on its peak night by the radiant's altitude and the dark, clear sky.
final class MeteorShowerRule implements EventVisibilityRule {
  const MeteorShowerRule();

  @override
  EventVisibility evaluate(EventVisibilityInput input) {
    final DateTime reference = input.reference.toUtc();
    final CelestialEvent event = input.event;
    if (!event.isRateable) return EventVisibility.informational(reference: reference);
    final NightInterval? night = input.night;
    if (input.noNight || night == null) return EventVisibility.noNight(reference: reference);
    final EventClip? clip = clipToAllowedWindow(event, night);
    if (clip == null) return EventVisibility.noOpportunity(reference: reference);

    EventVisibility unavailable(CatalogueVisibilityCause cause, {CataloguePositionLimit? limit}) =>
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(cause, nightStart: clip.start, nightEnd: clip.end, limit: limit),
            reference);

    final List<EventTarget> targets = event.targets;
    if (targets.length != 1 || targets.single is! FixedEventTarget) {
      return unavailable(CatalogueVisibilityCause.unsupportedPosition);
    }
    if (input.geometryCause != null) return unavailable(input.geometryCause!, limit: input.geometryLimit);
    if (input.geometries.length != 1) return unavailable(CatalogueVisibilityCause.calculationFailed);
    final List<CatalogueSkyHour>? hours = input.skyHours;
    if (hours == null) return unavailable(input.skyCause ?? CatalogueVisibilityCause.skyUnavailable);

    final List<(int, double)>? curve = _curveOver(input.geometries.single, clip.start, clip.end);
    if (curve == null) return unavailable(CatalogueVisibilityCause.calculationFailed);

    final int lo = clip.start.millisecondsSinceEpoch;
    final int hi = clip.end.millisecondsSinceEpoch;
    int darkMs = 0;
    final List<_Span> qualifying = <_Span>[];
    for (final CatalogueSkyHour hour in hours) {
      if (!hour.dark) continue;
      final int hourStart = hour.start.toUtc().millisecondsSinceEpoch;
      final int a = math.max(hourStart, lo);
      final int b = math.min(hourStart + _hourMs, hi);
      if (b <= a) continue;
      darkMs += b - a;
      final double limit = hour.limitingMagnitude;
      if (!limit.isFinite || limit < kMeteorMinLimitingMagnitude) continue;
      for (final _Span piece in _radiantUp(curve, a, b)) {
        _add(qualifying, piece);
      }
    }
    // No dark time, or the radiant never up under a dark enough sky: complete evidence, nothing to rate.
    if (darkMs == 0 || qualifying.isEmpty) return EventVisibility.noOpportunity(reference: reference);

    final _CloudSplit cloud = _splitByCloud(qualifying, input.cloudHours);
    final _Projection projection = _Projection(
      darkMs: darkMs,
      startMs: lo,
      endMs: hi,
      clear: qualifying,
      forecast: cloud.usable,
      cloudMissing: cloud.missing,
    );
    return EventVisibility.projected(
        CatalogueVisibilityScience.classified(
          classification: CatalogueVisibilityClassification.projected(
              nightStart: clip.start, nightEnd: clip.end, projection: projection.at),
          geometry: input.geometries.single,
          sky: hours,
          magnitude: null,
          nightStart: clip.start,
          nightEnd: clip.end,
          cloudSavedAt: input.cloudSavedAt,
          cloudStale: input.cloudStale,
        ),
        reference);
  }
}

/// The samples of [geometry] as (epoch ms, altitude), when they form a usable curve over `[start, end)`:
/// at least two, finite, in order, no gap longer than the step, and covering the interval. Null otherwise: a
/// gap is never bridged.
List<(int, double)>? _curveOver(CatalogueVisibilityGeometry geometry, DateTime start, DateTime end) {
  final int lo = start.millisecondsSinceEpoch;
  final int hi = end.millisecondsSinceEpoch;
  final int stepMs = geometry.step.inMilliseconds;
  final List<(int, double)> samples = <(int, double)>[
    for (final CatalogueGeometrySample s in geometry.samples) (s.utc.toUtc().millisecondsSinceEpoch, s.altitudeDegrees),
  ];
  if (stepMs <= 0 || hi <= lo || samples.length < 2 || !samples.every(((int, double) s) => s.$2.isFinite)) return null;
  for (int i = 1; i < samples.length; i++) {
    final int gap = samples[i].$1 - samples[i - 1].$1;
    if (gap <= 0 || gap > stepMs) return null;
  }
  if (samples.first.$1 > lo || samples.last.$1 < hi) return null;
  return samples;
}

/// The spans of `[a, b)` in which the radiant is at or above [kMeteorMinRadiantAltitudeDegrees], by the straight
/// line between consecutive samples.
List<_Span> _radiantUp(List<(int, double)> samples, int a, int b) {
  final List<_Span> spans = <_Span>[];
  for (int i = 0; i + 1 < samples.length; i++) {
    final (int t0, double a0) = samples[i];
    final (int t1, double a1) = samples[i + 1];
    final int from = math.max(t0, a);
    final int to = math.min(t1, b);
    if (to <= from) continue;
    final double altFrom = a0 + (a1 - a0) * ((from - t0) / (t1 - t0));
    final double altTo = a0 + (a1 - a0) * ((to - t0) / (t1 - t0));
    final _Span? piece = _atOrAbove(from, to, altFrom, altTo, kMeteorMinRadiantAltitudeDegrees);
    if (piece != null) _add(spans, piece);
  }
  return spans;
}

/// The part of `[a, b]` where a linearly changing altitude is at least [level]; the crossing is rounded to the
/// nearest millisecond.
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

/// Splits [qualifying] by the forecast hours: the pieces in an hour whose cloud is within the scorer's usable
/// limit are usable, and `missing` is set when any piece lies in an hour the forecast does not cover (the
/// forecast is then not included at all, as the scorer treats it).
_CloudSplit _splitByCloud(List<_Span> qualifying, List<EventCloudHour> cloudHours) {
  final List<(int, double?)> hours = <(int, double?)>[
    for (final EventCloudHour h in cloudHours) (h.start.toUtc().millisecondsSinceEpoch, h.cloudFraction),
  ]..sort(((int, double?) a, (int, double?) b) => a.$1.compareTo(b.$1));
  final List<_Span> usable = <_Span>[];
  bool missing = false;
  for (final _Span span in qualifying) {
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

/// The rating of one shower night at a reference instant, in the shared [CatalogueVisibility] words.
final class _Projection {
  _Projection({
    required this.darkMs,
    required this.startMs,
    required this.endMs,
    required this.clear,
    required this.forecast,
    required this.cloudMissing,
  });

  /// The dark time of the window, the denominator of every share.
  final int darkMs;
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
    final List<_Span> past = refMs > startMs ? _clip(layer, startMs, math.min(refMs, endMs)) : const <_Span>[];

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
        tier: meteorTierForShare(darkMs <= 0 ? 0 : total / darkMs),
        usableDuration: Duration(milliseconds: total),
        usableWindows: <CatalogueVisibilityWindow>[for (final _Span s in usableR) _window(s)],
        window: _window(chosen),
        windowOngoing: ongoing.isNotEmpty,
        cloudIncluded: !cloudMissing,
      );
    }
    if (!cloudMissing && clearR.isNotEmpty) {
      return CatalogueVisibility(status: CatalogueVisibilityStatus.tooCloudy, reference: ref, cloudIncluded: true);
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
