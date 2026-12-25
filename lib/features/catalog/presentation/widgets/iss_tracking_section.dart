// The ISS tracking content of the Objects detail route (Phase 17, ISS-01 to
// ISS-04; .planning 17-UI-SPEC.md): the next likely visible pass, the
// position, the upcoming passes and the orbit's own provenance, all read from
// one owned [IssTracking] projection and drawn with the shared Astr list row,
// disclosure row, readout, pill and button. Nothing here is a second clock, a
// second orbit lookup or a second style: a screen that cannot be computed shows
// `--:--` with one plain statement of why.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/services/iss_pass_visibility.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart' show GeometricPass;
import '../providers/iss_tracking_provider.dart';
import '../providers/rise_set_provider.dart' show formatUtcOffset;

// --- Words and numbers -----------------------------------------------------

/// The 16 points of the compass, in order from north, as drawn and as spoken.
const List<String> _kCompass = <String>[
  'N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW', //
];
const List<String> _kCompassSpoken = <String>[
  'north', 'north-north-east', 'north-east', 'east-north-east', //
  'east', 'east-south-east', 'south-east', 'south-south-east', //
  'south', 'south-south-west', 'south-west', 'west-south-west', //
  'west', 'west-north-west', 'north-west', 'north-north-west', //
];
const List<String> _kWeekdays = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _kWeekdaysSpoken = <String>[
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', //
];
const List<String> _kMonths = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];
const List<String> _kMonthsSpoken = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December', //
];

/// What a measurement that is not there reads as.
const String kIssPlaceholder = '--:--';

/// The ISS words of the UI contract, with the numbers and directions they hold.
abstract final class IssWords {
  /// The compass point nearest [azimuthDegrees], such as `SW`.
  static String compass(double azimuthDegrees) => _kCompass[_point(azimuthDegrees)];

  /// The same point in full, such as `south-west`.
  static String compassSpoken(double azimuthDegrees) => _kCompassSpoken[_point(azimuthDegrees)];

  static int _point(double azimuthDegrees) => ((azimuthDegrees % 360 + 360) % 360 / 22.5).round() % 16;

  /// `48°`; a negative altitude uses a true minus sign.
  static String degrees(double value) => '${_signed(value.round())}°';

  static String degreesSpoken(double value) {
    final int whole = value.round();
    return '${whole < 0 ? 'minus ' : ''}${whole.abs()} degrees';
  }

  static String _signed(int whole) => whole < 0 ? '\u2212${whole.abs()}' : '$whole';

  /// `1,234 km`.
  static String kilometres(double value) => '${_grouped(value.round())} km';

  static String kilometresSpoken(double value) => '${_grouped(value.round())} kilometres';

  static String _grouped(int whole) {
    final String digits = whole.abs().toString();
    final StringBuffer out = StringBuffer(whole < 0 ? '\u2212' : '');
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  /// `SW to NE`, or the part of it that is known: a pass cut off at its start
  /// reads `Ends NE`, one cut off at its end reads `Starts SW`, as the pass
  /// examples on the List row page do. Null when neither end is known.
  static String? direction({double? start, required double peak, double? end}) {
    if (start != null && end != null) return '${compass(start)} to ${compass(end)}';
    if (end != null) return 'Ends ${compass(end)}';
    if (start != null) return 'Starts ${compass(start)}';
    return null;
  }

  static String? directionSpoken({double? start, required double peak, double? end}) {
    if (start != null && end != null) return '${compassSpoken(start)} to ${compassSpoken(end)}';
    if (end != null) return 'ends ${compassSpoken(end)}';
    if (start != null) return 'starts ${compassSpoken(start)}';
    return null;
  }

  /// A UTC date and time, as the orbit's own provenance is stated: `19 Dec 2026, 00:00 UTC`.
  static String utc(DateTime instant) {
    final DateTime t = instant.toUtc();
    return '${t.day} ${_kMonths[t.month - 1]} ${t.year}, ${_hm(t.hour, t.minute)} UTC';
  }

  static String _hm(int hour, int minute) => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Times in the observed place's own zone, with the offset only where it is
/// needed: a clock time that two different instants share (when the clocks go
/// back) or a time whose offset is not the one the window starts in.
final class IssLocalTime {
  IssLocalTime(this.location, {required DateTime reference}) : baseOffset = observerTime(location, reference).timeZoneOffset;

  final GeoLocation location;

  /// The offset the first instant of the window is in.
  final Duration baseOffset;

  tz.TZDateTime _wall(DateTime utc) => observerTime(location, utc);

  /// `UTC+0`, the place's offset at the start of the window.
  String get baseLabel => formatUtcOffset(baseOffset);

  /// Whether another instant, one offset change away, shows the same clock.
  bool isAmbiguous(DateTime utc) {
    final Duration before = _wall(utc.subtract(const Duration(hours: 3))).timeZoneOffset;
    final Duration after = _wall(utc.add(const Duration(hours: 3))).timeZoneOffset;
    if (before == after) return false;
    final Duration gap = (before - after).abs();
    final tz.TZDateTime wall = _wall(utc);
    bool same(tz.TZDateTime other) =>
        other.year == wall.year && other.month == wall.month && other.day == wall.day && other.hour == wall.hour && other.minute == wall.minute;
    return same(_wall(utc.add(gap))) || same(_wall(utc.subtract(gap)));
  }

  String _suffix(DateTime utc) {
    final Duration offset = _wall(utc).timeZoneOffset;
    return offset != baseOffset || isAmbiguous(utc) ? ' ${formatUtcOffset(offset)}' : '';
  }

  /// `Tue 22 Dec`.
  String day(DateTime utc) {
    final tz.TZDateTime t = _wall(utc);
    return '${_kWeekdays[t.weekday - 1]} ${t.day} ${_kMonths[t.month - 1]}';
  }

  /// `19:41`, with the offset when it matters.
  String clock(DateTime utc) {
    final tz.TZDateTime t = _wall(utc);
    return '${IssWords._hm(t.hour, t.minute)}${_suffix(utc)}';
  }

  /// Local time with seconds for a position along a pass.
  String preciseClock(DateTime utc) {
    final tz.TZDateTime t = _wall(utc);
    return '${IssWords._hm(t.hour, t.minute)}:${t.second.toString().padLeft(2, '0')}${_suffix(utc)}';
  }

  /// `Tue 22 Dec, 19:41`.
  String dayClock(DateTime utc) => '${day(utc)}, ${clock(utc)}';

  /// The clock alone when [utc] is on [relativeTo]'s local date, else the date
  /// and clock, so a time past local midnight shows its new date.
  String event(DateTime utc, {required DateTime relativeTo}) {
    final tz.TZDateTime a = _wall(utc);
    final tz.TZDateTime b = _wall(relativeTo);
    return a.year == b.year && a.month == b.month && a.day == b.day ? clock(utc) : dayClock(utc);
  }

  /// `Tuesday 22 December at 19:41`, for assistive technology.
  String dayClockSpoken(DateTime utc) {
    final tz.TZDateTime t = _wall(utc);
    return '${_kWeekdaysSpoken[t.weekday - 1]} ${t.day} ${_kMonthsSpoken[t.month - 1]} at ${IssWords._hm(t.hour, t.minute)}${_suffix(utc)}';
  }

  String eventSpoken(DateTime utc, {required DateTime relativeTo}) {
    final tz.TZDateTime a = _wall(utc);
    final tz.TZDateTime b = _wall(relativeTo);
    return a.year == b.year && a.month == b.month && a.day == b.day
        ? '${IssWords._hm(a.hour, a.minute)}${_suffix(utc)}'
        : dayClockSpoken(utc);
  }
}

/// The words of a part that cannot be shown: one plain pill, and what is heard.
({String text, String? spoken}) issRefusalWords(IssRefusal refusal) => switch (refusal) {
      IssRefusal.notTheStation => (text: 'ISS calculation unavailable', spoken: null),
      IssRefusal.elevationNeeded => (
          text: 'Verified elevation needed',
          spoken: 'ISS position and passes need verified ground elevation for this place',
        ),
      IssRefusal.dateUnsupported => (
          text: 'Date not supported',
          spoken: 'Choose a supported date to calculate ISS position and passes',
        ),
      IssRefusal.orbitUnavailable => (text: 'Orbit data unavailable', spoken: null),
      IssRefusal.orbitInvalid => (text: 'Orbit data invalid', spoken: null),
      IssRefusal.orbitUnqualified => (text: 'Orbit accuracy not yet verified', spoken: null),
      IssRefusal.orbitTooOld => (text: 'Orbit data too old', spoken: null),
      IssRefusal.offlineNoOrbit => (text: 'Offline \u00b7 No saved orbit', spoken: 'Offline. No saved orbit. Connect to get orbit data'),
      IssRefusal.providerPaused => (text: 'Orbit updates paused', spoken: null),
      IssRefusal.calculationUnavailable => (text: 'ISS calculation unavailable', spoken: null),
    };

/// The reasons of a pass that is not likely to be seen, as they are worded.
String issReasonWords(IssPassReason reason) => switch (reason) {
      IssPassReason.veryLow => 'Very low',
      IssPassReason.inEarthShadow => 'ISS in Earth\u2019s shadow',
      IssPassReason.skyTooBright => 'Sky too bright',
      IssPassReason.noOverlap => 'Sunlight and darkness do not overlap',
    };

// --- Which pass leads ------------------------------------------------------

/// The answer the next-pass summary gives.
sealed class IssNextPass {
  const IssNextPass();
}

/// The earliest remaining likely visible interval, and whether it is on now.
final class IssNextPassFound extends IssNextPass {
  const IssNextPassFound(this.pass, this.interval, {required this.active});

  final IssTrackedPass pass;
  final IssViewingInterval interval;
  final bool active;
}

/// No likely visible pass remains in the window: [remaining] passes do.
final class IssNextPassNone extends IssNextPass {
  const IssNextPassNone({required this.remaining});

  final int remaining;
}

/// A pass whose visibility could not be checked comes before any likely visible
/// one, so which pass is next cannot be said.
final class IssNextPassUnchecked extends IssNextPass {
  const IssNextPassUnchecked();
}

/// Whether [pass] has not finished at [instant].
bool issPassRemains(IssTrackedPass pass, DateTime instant) {
  final DateTime? end = pass.pass.geometric.setUtc;
  return end == null || end.isAfter(instant);
}

/// The first viewing interval of [pass] that has not ended at [instant].
IssViewingInterval? issRelevantInterval(IssPass pass, DateTime instant) {
  final IssVisibility visibility = pass.visibility;
  if (visibility is! IssLikelyVisible) return null;
  for (final IssViewingInterval interval in visibility.intervals) {
    final DateTime? end = interval.endUtc;
    if (end == null || end.isAfter(instant)) return interval;
  }
  return null;
}

/// The earliest remaining eligible viewing interval of [passes] at [instant].
/// A pass is read in time order; one that cannot be classified and has not
/// ended stops the search, because it could be the earlier one.
IssNextPass issNextPass(List<IssTrackedPass> passes, DateTime instant) {
  int remaining = 0;
  for (final IssTrackedPass pass in passes) {
    if (!issPassRemains(pass, instant)) continue;
    remaining++;
    final IssVisibility visibility = pass.pass.visibility;
    if (visibility is IssVisibilityUnknown) return const IssNextPassUnchecked();
    final IssViewingInterval? interval = issRelevantInterval(pass.pass, instant);
    if (interval != null) {
      final DateTime? start = interval.startUtc;
      final bool active = start == null || !start.isAfter(instant);
      return IssNextPassFound(pass, interval, active: active);
    }
  }
  return IssNextPassNone(remaining: remaining);
}

// --- The section -----------------------------------------------------------

/// The ISS tracking sections of the details route.
///
/// [active] is false until the route's visit is recorded: the projection is not
/// created before then, so its ownership is the visit's, and the sections read
/// as loading in the meantime.
class IssTrackingSection extends ConsumerStatefulWidget {
  const IssTrackingSection({super.key, required this.objectId, required this.active});

  final ObjectId objectId;
  final bool active;

  @override
  ConsumerState<IssTrackingSection> createState() => _IssTrackingSectionState();
}

class _IssTrackingSectionState extends ConsumerState<IssTrackingSection> {
  /// The passes whose details are open, by stable pass identity.
  final Set<int> _open = <int>{};
  bool _showAll = false;

  static const ValueKey<String> _scopeKey = ValueKey<String>('iss-scope-control');

  @override
  Widget build(BuildContext context) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final IssTracking tracking =
        widget.active ? ref.watch(issTrackingProvider(widget.objectId)) : const IssTracking.pending();
    final IssResult<IssPredictionWindow>? predictions = tracking.predictions;
    if (predictions is IssUnavailable<IssPredictionWindow> && predictions.refusal == IssRefusal.notTheStation) {
      return const SizedBox.shrink();
    }
    final _Build build = _Build(tracking: tracking, observer: observer);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AstrSpace.f21,
      children: <Widget>[
        _nextPass(build),
        _position(build),
        if (tracking.position is IssAvailable<IssPositionReading>)
          AstrGlassButton(
            icon: TablerIcons.mapStar,
            label: 'Track on Sky Map',
            wrapLabel: true,
            onPressed: () => context.push<void>('/sky-map?iss=1'),
          ),
        _passes(build),
        if (tracking.orbit != null) _orbit(build),
      ],
    );
  }

  // --- Shared pieces -------------------------------------------------------

  /// One plain statement. Each cause is told once in a build: a second region
  /// with the same cause shows its placeholders and no second pill.
  Widget? _pill(_Build b, String cause, String text, {String? spoken, bool force = false}) {
    if (!force && !b.told.add(cause)) return null;
    return Semantics(
      liveRegion: true,
      container: true,
      child: AstrPill(text, quiet: true, info: true, spoken: spoken),
    );
  }

  Widget? _refusalPill(_Build b, IssRefusal refusal) {
    final ({String text, String? spoken}) words = issRefusalWords(refusal);
    return _pill(b, 'refusal:${refusal.name}', words.text, spoken: words.spoken);
  }

  /// The pill, centred, as a list so that no pill leaves no gap.
  List<Widget> _said(Widget? pill) => pill == null ? const <Widget>[] : <Widget>[Center(child: pill)];

  /// The one statement that the orbit limit behind these values is provisional
  /// (the owner's decision of 2026-12-25), not a measured one. It follows the
  /// kind of limit, not the date, and is told once per build: under the next
  /// pass, or under the position when no pass can be drawn. The words are those
  /// of the Readout and List row pages. Nothing is said while loading, or when
  /// nothing could be computed.
  Widget? _provisionalPill(_Build b) {
    final IssTracking t = b.tracking;
    if (t.isLoading || t.orbit?.provisionalLimit != true) return null;
    final bool anyValue =
        t.position is IssAvailable<IssPositionReading> || t.predictions is IssAvailable<IssPredictionWindow>;
    if (!anyValue) return null;
    return _pill(b, 'provisional', 'Provisional orbit accuracy \u00b7 Times are approximate',
        spoken: 'Provisional orbit accuracy. Pass times are approximate. The orbit date is under Orbit details.');
  }

  AstrReadout _cell(String label,
      {String? value, String? detail, String? spokenValue, String? spokenDetail, required AstrDataState state}) {
    return AstrReadout(
      label: label,
      value: value,
      detail: detail,
      state: state,
      placeholder: kIssPlaceholder,
      wrap: true,
      spokenValue: spokenValue,
      spokenDetail: spokenDetail,
    );
  }

  /// The placeholder cells of a region that is loading or cannot be had.
  List<Widget> _blank(List<String> labels, {required bool loading}) => <Widget>[
        for (final String label in labels)
          _cell(label, state: loading ? AstrDataState.loading : AstrDataState.unavailable),
      ];

  Widget _region(List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: children,
      );

  // --- Next likely visible pass --------------------------------------------

  Widget _nextPass(_Build b) {
    const List<String> labels = <String>['Viewing starts', 'Maximum altitude', 'Direction'];
    const Widget header = AstrSectionHeader('Next likely visible pass', wrap: true);
    final IssTracking t = b.tracking;
    if (t.isLoading || t.predictions == null) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: true)),
        ..._said(_pill(b, 'loading', 'Loading ISS data')),
      ]);
    }
    final IssResult<IssPredictionWindow> result = t.predictions!;
    if (result is IssUnavailable<IssPredictionWindow>) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: false)),
        ..._said(_refusalPill(b, result.refusal)),
      ]);
    }
    final IssPredictionWindow window = (result as IssAvailable<IssPredictionWindow>).value;
    final DateTime instant = t.instantUtc ?? window.fromUtc;
    final IssNextPass next = issNextPass(window.passes, instant);
    final IssLocalTime? time = b.time(window.fromUtc);

    switch (next) {
      case IssNextPassNone(:final int remaining):
        return _region(<Widget>[
          header,
          ..._said(_pill(b, 'none', remaining == 0 ? 'No passes in this prediction window' : 'No likely visible pass in this prediction window')),
          ..._said(_provisionalPill(b)),
        ]);
      case IssNextPassUnchecked():
        return _region(<Widget>[
          header,
          AstrReadoutGrid(children: _blank(labels, loading: false)),
          ..._said(_pill(b, 'unchecked', 'Visibility could not be checked')),
          ..._said(_provisionalPill(b)),
        ]);
      case IssNextPassFound(:final IssTrackedPass pass, :final IssViewingInterval interval, :final bool active):
        final DateTime? start = interval.startUtc;
        final double peakAltitude = pass.pass.geometric.peakAltitudeDegrees;
        final IssResult<IssPositionReading>? position = t.position;
        final List<Widget> cells = <Widget>[
          if (start != null && time != null)
            _cell('Viewing starts',
                value: time.clock(start),
                detail: time.day(start),
                spokenValue: time.eventSpoken(start, relativeTo: start),
                spokenDetail: time.dayClockSpoken(start),
                state: AstrDataState.data)
          else
            _cell('Viewing starts', state: AstrDataState.unavailable),
          _cell('Maximum altitude',
              value: IssWords.degrees(peakAltitude),
              spokenValue: IssWords.degreesSpoken(peakAltitude),
              state: AstrDataState.data),
          if (interval.startAzimuthDegrees != null)
            _cell('Direction',
                value: IssWords.compass(interval.startAzimuthDegrees!),
                detail: 'at viewing start',
                spokenValue: IssWords.compassSpoken(interval.startAzimuthDegrees!),
                state: AstrDataState.data),
          if (active)
            if (position is IssAvailable<IssPositionReading>)
              _cell(t.isLive ? 'Viewing now' : 'Viewing at selected time',
                  value: IssWords.compass(position.value.azimuthDegrees),
                  detail: 'Direction',
                  spokenValue: IssWords.compassSpoken(position.value.azimuthDegrees),
                  state: AstrDataState.data)
            else
              _cell(t.isLive ? 'Viewing now' : 'Viewing at selected time', state: AstrDataState.unavailable),
        ];
        return _region(<Widget>[
          header,
          AstrReadoutGrid(children: cells),
          if (start == null) ..._said(_pill(b, 'clip-start', 'Viewing already in progress at window start')),
          ..._said(_provisionalPill(b)),
        ]);
    }
  }

  // --- Position ------------------------------------------------------------

  Widget _position(_Build b) {
    final IssTracking t = b.tracking;
    const List<String> labels = <String>['Altitude', 'Azimuth', 'Range'];
    final String title = t.isLive ? 'Live position' : 'Position at selected time';
    final IssResult<IssPositionReading>? result = t.position;
    final DateTime? instant = t.instantUtc;
    final IssLocalTime? time = b.time(instant);
    final AstrSectionHeader header = AstrSectionHeader(title, wrap: true);
    if (t.isLoading || result == null) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: true)),
        ..._said(_pill(b, 'loading', 'Loading ISS data')),
      ]);
    }
    if (result is IssUnavailable<IssPositionReading>) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: false)),
        ..._said(_refusalPill(b, result.refusal)),
      ]);
    }
    final IssPositionReading p = (result as IssAvailable<IssPositionReading>).value;
    return _region(<Widget>[
      header,
      if (!t.isLive && time != null)
        Semantics(
          label: time.dayClockSpoken(p.instantUtc),
          excludeSemantics: true,
          child: Text(time.dayClock(p.instantUtc), style: AstrText.labelMd),
        ),
      // The values change every second and are not announced: no live region.
      AstrReadoutGrid(children: <Widget>[
        _cell('Altitude',
            value: IssWords.degrees(p.altitudeDegrees),
            spokenValue: IssWords.degreesSpoken(p.altitudeDegrees),
            state: AstrDataState.data),
        _cell('Azimuth',
            value: IssWords.degrees(p.azimuthDegrees),
            detail: IssWords.compass(p.azimuthDegrees),
            spokenValue: IssWords.degreesSpoken(p.azimuthDegrees),
            spokenDetail: IssWords.compassSpoken(p.azimuthDegrees),
            state: AstrDataState.data),
        _cell('Range',
            value: IssWords.kilometres(p.rangeKm),
            spokenValue: IssWords.kilometresSpoken(p.rangeKm),
            state: AstrDataState.data),
      ]),
      // Already told under the next pass when passes can be drawn.
      ..._said(_provisionalPill(b)),
    ]);
  }

  // --- Upcoming passes -----------------------------------------------------

  Widget _passes(_Build b) {
    final IssTracking t = b.tracking;
    const Widget header = AstrSectionHeader('Upcoming passes', wrap: true);
    final IssResult<IssPredictionWindow>? result = t.predictions;
    if (t.isLoading || result == null) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(<String>['Predictions through'], loading: true)),
      ]);
    }
    if (result is IssUnavailable<IssPredictionWindow>) {
      return _region(<Widget>[
        header,
        AstrReadoutGrid(children: _blank(<String>['Predictions through'], loading: false)),
        ..._said(_refusalPill(b, result.refusal)),
      ]);
    }
    final IssPredictionWindow window = (result as IssAvailable<IssPredictionWindow>).value;
    final DateTime instant = t.instantUtc ?? window.fromUtc;
    final IssLocalTime? time = b.time(window.fromUtc);
    final List<IssTrackedPass> remaining = <IssTrackedPass>[
      for (final IssTrackedPass pass in window.passes)
        if (issPassRemains(pass, instant)) pass,
    ];
    final List<IssTrackedPass> likely = <IssTrackedPass>[
      for (final IssTrackedPass pass in remaining)
        if (pass.pass.visibility is IssLikelyVisible) pass,
    ];
    final List<IssTrackedPass> other = <IssTrackedPass>[
      for (final IssTrackedPass pass in remaining)
        if (pass.pass.visibility is! IssLikelyVisible) pass,
    ];
    final bool others = _showAll && other.isNotEmpty;
    final Set<int> shown = <int>{
      for (final IssTrackedPass pass in likely) pass.id,
      if (others) for (final IssTrackedPass pass in other) pass.id,
    };

    return _region(<Widget>[
      header,
      if (time != null)
        Semantics(
          label: 'Predictions through ${time.dayClockSpoken(window.untilUtc)}, times in ${time.baseLabel}',
          excludeSemantics: true,
          child: Text('Predictions through ${time.dayClock(window.untilUtc)}', style: AstrText.labelMd),
        ),
      if (time != null && remaining.isNotEmpty)
        Align(alignment: Alignment.centerLeft, child: AstrPill('Times in ${time.baseLabel}', quiet: true)),
      for (final IssTrackedPass pass in likely) _row(pass, time, shown),
      if (other.isNotEmpty)
        AstrHitTarget(
          key: _scopeKey,
          onPressed: _toggleScope,
          child: AstrGlassButton(
            label: _showAll ? 'Show likely visible passes' : 'Show all passes',
            variant: AstrButtonVariant.outline,
            compact: true,
            wrapLabel: true,
            onPressed: _toggleScope,
          ),
        ),
      if (others) ...<Widget>[
        const AstrSectionHeader('Other passes', wrap: true),
        for (final IssTrackedPass pass in other) _row(pass, time, shown),
      ],
      if (shown.isNotEmpty) ..._said(_pill(b, 'brightness', 'Brightness unknown')),
    ]);
  }

  void _toggleScope() => setState(() {
        _showAll = !_showAll;
        // Details of a row that is no longer listed are not kept.
        if (!_showAll) _open.clear();
      });

  Widget _row(IssTrackedPass tracked, IssLocalTime? time, Set<int> shown) {
    final IssPass pass = tracked.pass;
    final GeometricPass g = pass.geometric;
    final DateTime? start = g.riseUtc;
    final bool open = _open.contains(tracked.id);
    final String title = start != null && time != null ? time.dayClock(start) : kIssPlaceholder;
    final DateTime named = start ?? g.peakUtc;
    final String named1 = time == null ? kIssPlaceholder : time.dayClock(named);
    final String? direction = IssWords.direction(start: g.riseAzimuthDegrees, peak: g.peakAzimuthDegrees, end: g.setAzimuthDegrees);
    final String? directionSpoken =
        IssWords.directionSpoken(start: g.riseAzimuthDegrees, peak: g.peakAzimuthDegrees, end: g.setAzimuthDegrees);
    final String altitude = 'Maximum altitude ${IssWords.degrees(g.peakAltitudeDegrees)}';
    final String altitudeSpoken = 'Maximum altitude ${IssWords.degreesSpoken(g.peakAltitudeDegrees)}';

    // The words of the List row page's pass examples: altitude, direction,
    // weather, then the reason a pass is not likely to be seen. A clipped end is
    // said by the note under the row, not repeated here.
    final String cloud = switch (tracked.cloud) {
      IssCloudKnown(:final double percent) => 'Forecast cloud cover ${percent.round()}%',
      IssCloudUnknown() => 'Weather unknown',
    };
    final IssVisibility visibility = pass.visibility;
    final String? reason = switch (visibility) {
      IssNotLikelyVisible(:final List<IssPassReason> reasons) => reasons.map(issReasonWords).join(', '),
      IssVisibilityUnknown() => 'Visibility unknown',
      IssLikelyVisible() => null,
    };
    final List<String> facts = <String>[altitude, if (direction != null) direction, cloud, if (reason != null) reason];
    final List<String> heard = <String>[
      altitudeSpoken,
      if (directionSpoken != null) directionSpoken,
      cloud.replaceAll('%', ' percent').toLowerCase(),
      if (reason != null) reason.toLowerCase(),
    ];

    final List<Widget> notes = <Widget>[
      if (start == null) const AstrPill('In progress at window start', quiet: true, info: true),
      if (g.setUtc == null) const AstrPill('Continues beyond predictions', quiet: true, info: true),
    ];

    return AstrDisclosureRow(
      key: ValueKey<String>('iss-pass-${tracked.id}'),
      title: title,
      subtitle: facts.join(' \u00b7 '),
      spokenSubtitle: heard.join(', '),
      detailsName: 'pass details for $named1',
      expanded: open,
      onExpandedChanged: (bool value) => setState(() => value ? _open.add(tracked.id) : _open.remove(tracked.id)),
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f13,
        children: <Widget>[
          _details(tracked, time),
          AstrGlassButton(
            label: 'Preview on Sky Map',
            wrapLabel: true,
            variant: AstrButtonVariant.outline,
            onPressed: () => context.push<void>('/sky-map?iss=1&pass=${tracked.id}'),
          ),
        ],
      ),
      note: notes.isEmpty
          ? null
          : Semantics(
              liveRegion: false,
              container: true,
              child: Wrap(alignment: WrapAlignment.center, spacing: AstrSpace.f8, runSpacing: AstrSpace.f8, children: notes),
            ),
    );
  }

  Widget _details(IssTrackedPass tracked, IssLocalTime? time) {
    final IssPass pass = tracked.pass;
    final GeometricPass g = pass.geometric;
    final DateTime reference = g.riseUtc ?? g.peakUtc;

    AstrReadout event(String label, DateTime? at, double? azimuth) {
      if (at == null || time == null) return _cell(label, state: AstrDataState.unavailable);
      return _cell(label,
          value: time.event(at, relativeTo: reference),
          detail: azimuth == null ? null : 'Direction ${IssWords.compass(azimuth)}',
          spokenValue: time.eventSpoken(at, relativeTo: reference),
          spokenDetail: azimuth == null ? null : 'Direction ${IssWords.compassSpoken(azimuth)}',
          state: AstrDataState.data);
    }

    final IssVisibility visibility = pass.visibility;
    final List<Widget> cells = <Widget>[
      event('Pass starts', g.riseUtc, g.riseAzimuthDegrees),
      event('Peak', g.peakUtc, g.peakAzimuthDegrees),
      event('Pass ends', g.setUtc, g.setAzimuthDegrees),
      _cell('Maximum altitude',
          value: IssWords.degrees(g.peakAltitudeDegrees),
          spokenValue: IssWords.degreesSpoken(g.peakAltitudeDegrees),
          state: AstrDataState.data),
      if (visibility is IssLikelyVisible)
        for (final IssViewingInterval interval in visibility.intervals) ...<Widget>[
          event('Viewing starts', interval.startUtc, interval.startAzimuthDegrees),
          event('Viewing ends', interval.endUtc, interval.endAzimuthDegrees),
        ],
    ];
    return AstrReadoutGrid(children: cells);
  }

  // --- Orbit ---------------------------------------------------------------

  Widget _orbit(_Build b) {
    final IssOrbitDetails orbit = b.tracking.orbit!;
    final bool anyValue = b.tracking.position is IssAvailable<IssPositionReading> ||
        b.tracking.predictions is IssAvailable<IssPredictionWindow>;
    final Widget? notice = !anyValue
        ? null
        : switch (orbit.notice) {
            IssOrbitNotice.none => null,
            IssOrbitNotice.offline =>
              _pill(b, 'notice:offline', 'Offline \u00b7 Saved orbit', spoken: 'Offline. Using the saved orbit'),
            IssOrbitNotice.paused => _pill(b, 'refusal:${IssRefusal.providerPaused.name}', 'Orbit updates paused'),
          };
    return _region(<Widget>[
      const AstrSectionHeader('Orbit details', wrap: true),
      AstrReadoutGrid(children: <Widget>[
        _cell('Orbit epoch', value: IssWords.utc(orbit.epochUtc), state: AstrDataState.data),
        _cell('Fetched', value: IssWords.utc(orbit.fetchedAt), state: AstrDataState.data),
      ]),
      ..._said(notice),
      const Center(child: AstrPill(IssTracking.manoeuvreNote, quiet: true, info: true)),
    ]);
  }
}

/// What one build of the section knows: the projection, the place, the causes
/// already told, and the zone its times are read in.
final class _Build {
  _Build({required this.tracking, required this.observer});

  final IssTracking tracking;
  final AstrContext? observer;
  final Set<String> told = <String>{};

  IssLocalTime? _time;

  /// The zone of the observed place, with [reference] as the window's start.
  IssLocalTime? time(DateTime? reference) {
    final AstrContext? place = observer;
    if (place == null || reference == null) return null;
    return _time ??= IssLocalTime(place.location, reference: reference);
  }
}
