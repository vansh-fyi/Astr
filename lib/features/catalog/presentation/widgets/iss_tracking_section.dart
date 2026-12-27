import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart' show AstrDataState;
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/services/satellite_observing.dart';
import '../../data/repositories/catalog_repository_impl.dart' show kIssNoradNumber;
import '../../data/repositories/celestrak_orbit_client.dart' show CelestrakSolution;
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart' show SatelliteMeanElements;
import '../providers/iss_tracking_provider.dart';
import '../providers/satellite_detail_position_provider.dart';
import 'satellite_day_section.dart';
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

  /// The point in full with its letters after it, such as `South-West (SW)` or `South-South-West (SSW)`.
  static String compassFull(double azimuthDegrees) {
    final int point = _point(azimuthDegrees);
    final String words = _kCompassSpoken[point]
        .split('-')
        .map((String w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join('-');
    return '$words (${_kCompass[point]})';
  }

  /// How high [altitudeDegrees] is, in a few words, for the line under an altitude.
  static String heightWords(double altitudeDegrees) {
    if (altitudeDegrees < 0) return 'Below the horizon';
    if (altitudeDegrees < 20) return 'Low in the sky';
    if (altitudeDegrees < 60) return 'Mid-sky';
    if (altitudeDegrees < 85) return 'High in the sky';
    return 'Almost overhead';
  }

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

  /// `22 Dec`, the date without its weekday.
  String date(DateTime utc) {
    final tz.TZDateTime t = _wall(utc);
    return '${t.day} ${_kMonths[t.month - 1]}';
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
      IssRefusal.orbitTooOld => (text: 'Tracking temporarily unavailable', spoken: null),
      IssRefusal.offlineNoOrbit => (text: 'Offline \u00b7 No saved orbit', spoken: 'Offline. No saved orbit. Connect to get orbit data'),
      IssRefusal.providerPaused => (text: 'Orbit updates paused', spoken: null),
      IssRefusal.calculationUnavailable => (text: 'ISS calculation unavailable', spoken: null),
    };

/// The ISS uses the same detail layout as other satellites. Its owned orbit
/// remains available to the map's independent pass-preview route.
class IssTrackingSection extends ConsumerWidget {
  const IssTrackingSection({super.key, required this.objectId, required this.active});

  final ObjectId objectId;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final DateTime? selected = observer?.isCurrentTime == false ? observer!.selectedDate.toUtc() : null;
    final IssTracking tracking =
        active ? ref.watch(issTrackingProvider(objectId)) : const IssTracking.pending();
    final IssOrbitDetails? tracked = tracking.orbit;
    SatelliteElements? orbit = switch (tracked?.elements) {
      final SatelliteMeanElements elements => (epoch: tracked!.epochUtc, elements: elements),
      null => null,
    };
    final IssResult<IssPositionReading>? position = tracking.position;
    SatelliteLook? look;
    if (position case IssAvailable<IssPositionReading>(:final IssPositionReading value)) {
      look = (altitude: value.altitudeDegrees, azimuth: value.azimuthDegrees, rangeKm: value.rangeKm);
    } else if (active && !tracking.isLoading) {
      final CelestrakSolution? saved =
          ref.watch(satelliteDetailOrbitProvider((norad: kIssNoradNumber, savedOnly: true))).valueOrNull?.orbit;
      if (saved != null && (orbit == null || saved.epochUtc.isAfter(orbit.epoch))) {
        orbit = (epoch: saved.epochUtc, elements: saved.elements);
      }
      if (orbit != null) {
        if (selected == null) ref.watch(satelliteDetailTickProvider);
        final DateTime instant = selected ?? ref.watch(observerClockProvider)().toUtc();
        look = ref.watch(satelliteDetailSamplerProvider(orbit))?.call(instant);
      }
    }
    return SatelliteDaySection(orbit: orbit, selected: selected, position:
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
      AstrSectionHeader(selected == null ? 'Position now' : 'Position at selected time', wrap: true, prominent: true),
      if (look != null) satellitePositionReadouts(look)
      else const Column(mainAxisSize: MainAxisSize.min, spacing: AstrSpace.f8, children: <Widget>[
        AstrReadoutGrid(children: <Widget>[
          AstrReadout(label: 'Altitude', state: AstrDataState.unavailable, placeholder: '--:--', largeLabel: true, centered: true),
          AstrReadout(label: 'Azimuth', state: AstrDataState.unavailable, placeholder: '--:--', largeLabel: true, centered: true),
        ]),
        // Distance spans the full width, as its own one-cell grid.
        AstrReadoutGrid(children: <Widget>[
          AstrReadout(label: 'Distance from you', state: AstrDataState.unavailable, placeholder: '--:--', largeLabel: true, centered: true, wrap: true),
        ]),
      ]),
    ]));
  }
}

Widget satellitePositionReadouts(SatelliteLook look) => Column(mainAxisSize: MainAxisSize.min, spacing: AstrSpace.f8, children: <Widget>[
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(label: 'Altitude', value: IssWords.degrees(look.altitude),
            detail: IssWords.heightWords(look.altitude), spokenValue: IssWords.degreesSpoken(look.altitude),
            largeLabel: true, centered: true, wrap: true),
        AstrReadout(label: 'Azimuth', value: IssWords.degrees(look.azimuth),
            detail: IssWords.compassFull(look.azimuth), spokenValue: IssWords.degreesSpoken(look.azimuth),
            spokenDetail: IssWords.compassSpoken(look.azimuth), largeLabel: true, centered: true, wrap: true),
      ]),
      // Distance spans the full width, as its own one-cell grid.
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(label: 'Distance from you', value: IssWords.kilometres(look.rangeKm),
            spokenValue: IssWords.kilometresSpoken(look.rangeKm), largeLabel: true, centered: true, wrap: true),
      ]),
    ]);
