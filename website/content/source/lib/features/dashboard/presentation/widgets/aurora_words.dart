import 'package:flutter/foundation.dart';

import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/astr_aurora_model.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/space_weather.dart' show KpStatus;
import '../providers/space_weather_provider.dart';

/// The one statement under the Atmospherics readouts about aurora: its [text] and whether a Retry can help
/// ([canRetry]).
@immutable
class AuroraStatement {
  const AuroraStatement(this.text, {required this.canRetry});

  final String text;
  final bool canRetry;
}

/// The words the AURORA cell, its statement pill and its info dialog use (D-24, D-25, D-31, D-32, D-33). Pure and
/// tested.
///
/// The cell says one of four level words and the integer Kp, never a percent and never the word probability. The
/// level, the Kp, the bin's status and every threshold belong to [AstrAuroraModel]; nothing here repeats them as
/// literals. Times are the observed place's own zone through [observerTime], never the phone's.
///
/// This file imports no sky model and no verdict file (D-34).
abstract final class AuroraWords {
  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];

  /// The fixed NOAA credit shown in the info dialog (D-25). It names the source and states that the chance is
  /// Astr's own estimate and that NOAA does not endorse it.
  static const String creditText =
      "Space weather data: NOAA Space Weather Prediction Center (spaceweather.gov). The aurora chance is Astr's own "
      'estimate based on NOAA SWPC data. It is not a NOAA product and NOAA does not endorse it.';

  /// The level word: one of the four, nothing else.
  static String value(AuroraReading reading) => switch (reading.level) {
        AuroraLevel.likely => 'Likely',
        AuroraLevel.possible => 'Possible',
        AuroraLevel.unlikely => 'Unlikely',
        AuroraLevel.veryUnlikely => 'Very unlikely',
      };

  /// The bin's planetary Kp as an integer, rounded half up from the thirds: `Kp 5`.
  static String detail(AuroraReading reading) => 'Kp ${AstrAuroraModel.kpDisplay(reading.kp)}';

  /// The one pill words for a viewing note on a reading.
  static String _blockerText(AuroraBlocker blocker) => switch (blocker) {
        AuroraBlocker.none => '',
        AuroraBlocker.daylight => 'Daylight hides it',
        AuroraBlocker.cloud => 'Cloud covers it',
        AuroraBlocker.moon => 'Bright Moon dims it',
        AuroraBlocker.zone => 'City lights dim it',
      };

  static const String _unavailable = 'Space weather not available';
  static const String _tooFarAhead = 'No space weather that far ahead';

  /// The one statement under the grid, or null when there is nothing to say (a reading with no note, or loading).
  ///
  /// A reading gives its first viewing note, if any, and never offers Retry. No reading gives the unavailable
  /// words: "No space weather that far ahead" for an hour past the forecast's last bin, "Space weather not
  /// available" otherwise, with Retry only when a new attempt can help. Never both a note and an unavailable text.
  static AuroraStatement? statement(CurrentInput<AuroraReading> input) {
    if (input.isLoading) return null;
    final AuroraReading? reading = input.value;
    if (reading != null) {
      return reading.blocker == AuroraBlocker.none ? null : AuroraStatement(_blockerText(reading.blocker), canRetry: false);
    }
    if (!input.hasError) return null;
    final Object? error = input.error;
    if (error is AuroraUnavailableFailure && error.unsupported && error.beyondCoverage) {
      return const AuroraStatement(_tooFarAhead, canRetry: false);
    }
    return AuroraStatement(_unavailable, canRetry: auroraCanRetry(input));
  }

  /// The hour and minute of [instant] in the place; null when its zone cannot be resolved (a UTC or device time
  /// is never shown as the place's local time).
  static ({String clock, DateTime local})? _local(GeoLocation place, DateTime instant) {
    try {
      final DateTime t = observerTime(place, instant);
      return (clock: '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}', local: t);
    } on Object {
      return null;
    }
  }

  /// The Kp bin's valid time in the place's zone: `19:00 to 22:00`, with a day and month in front when the bin
  /// starts on another local date than [selectedDate] (always, when it is null). Null when the zone is unknown.
  static String? _validLabel(GeoLocation place, DateTime binStart, DateTime? selectedDate) {
    final ({String clock, DateTime local})? start = _local(place, binStart);
    final ({String clock, DateTime local})? end = _local(place, binStart.add(const Duration(hours: 3)));
    if (start == null || end == null) return null;
    final ({String clock, DateTime local})? reference = selectedDate == null ? null : _local(place, selectedDate);
    final DateTime s = start.local;
    final bool sameDay =
        reference != null && s.year == reference.local.year && s.month == reference.local.month && s.day == reference.local.day;
    final String prefix = sameDay ? '' : '${s.day} ${_months[s.month - 1]}, ';
    return '$prefix${start.clock} to ${end.clock}';
  }

  static String _statusWord(KpStatus status) => switch (status) {
        KpStatus.observed => 'observed',
        KpStatus.estimated => 'estimated',
        KpStatus.predicted => 'forecast',
      };

  /// The info dialog's words for a reading: what the cell is, whether the bin is observed, estimated or forecast,
  /// the bin's valid time in the place's zone, and the honest limits in two short sentences. It never names the
  /// chance as a promise.
  static String aboutText(AuroraReading reading, GeoLocation place, {DateTime? selectedDate}) {
    final String? valid = _validLabel(place, reading.binStart, selectedDate);
    final String kp = 'Kp ${AstrAuroraModel.kpDisplay(reading.kp)} is ${_statusWord(reading.status)}'
        '${valid == null ? '' : ' for $valid here'}.';
    const String what =
        'The aurora chance is how likely the lights are at this place, from the planetary Kp index and the '
        "place's geomagnetic latitude.";
    const String limits =
        'Space weather can change fast and the forecast can be wrong. The warning is short, and the latitude of '
        'the place is approximate.';
    return <String>[what, kp, limits].join(' ');
  }

  /// The info dialog's words when there is no reading. [beyondCoverage] is the hour past the forecast's last bin.
  static String unavailableAboutText({required bool beyondCoverage}) => beyondCoverage
      ? 'The space weather forecast reaches about three days ahead, so there is nothing for this hour yet.'
      : 'The aurora chance needs the latest space weather, which is not available right now.';
}
