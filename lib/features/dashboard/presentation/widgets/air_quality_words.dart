import 'package:flutter/foundation.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/astr_sky_model.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../data/repositories/cached_air_quality_repository.dart';
import '../providers/air_quality_provider.dart';

/// The one statement under the Atmospherics readouts: its [text], in order
/// and joined with a middle dot, and whether a Retry can help ([canRetry]).
@immutable
class AirQualityStatement {
  const AirQualityStatement(this.text, {required this.canRetry});

  final String text;
  final bool canRetry;
}

/// The words Home's conditions card and the Atmospherics sheet share for air
/// quality (AIR-04, AIR-05; D-02 to D-05). Pure and tested, so the two screens
/// say the same thing for the same key.
///
/// Times are the observed place's own zone through [observerTime], never the
/// phone's, and a half-hour zone keeps its minutes. The AQI standard name
/// and its categories belong to [AstrAqiCategory]; the clear-air reference and
/// the haze thresholds belong to [AstrSkyModel]. Nothing here repeats them as
/// literals.
abstract final class AirQualityWords {
  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];

  /// The hour and minute of [instant] in the place, with a day and month in
  /// front ("5 Dec, 09:00") when its local date is not that of [reference].
  /// Null when the place's zone cannot be resolved: a UTC or device time is
  /// never shown as the place's local time.
  static String? _local(GeoLocation location, DateTime instant, DateTime reference) {
    try {
      final DateTime t = observerTime(location, instant);
      final DateTime r = observerTime(location, reference);
      final String clock = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      final bool sameDay = t.year == r.year && t.month == r.month && t.day == r.day;
      return sameDay ? clock : '${t.day} ${_months[t.month - 1]}, $clock';
    } on Object {
      return null;
    }
  }

  /// When the data was last fetched, in the observed place's zone: `09:00`, or
  /// `4 Jan, 23:00` when the fetch was not on the place's current local date
  /// at [now].
  static String? updatedLabel(GeoLocation location, DateTime fetchedAt, DateTime now) =>
      _local(location, fetchedAt, now);

  /// The hour the reading is valid for, in the observed place's zone: `21:00`,
  /// or with a date when the hour is not on the local date of [selectedDate].
  static String? validLabel(GeoLocation location, DateTime hourStart, DateTime selectedDate) =>
      _local(location, hourStart, selectedDate);

  /// Whether [aod] is a value the sky model can use: finite and at least zero,
  /// the rule the verdict applies to a dark hour. Anything else is missing.
  static bool aodUsable(double? aod) => aod != null && aod.isFinite && aod >= 0;

  /// What the haze does to the stars, from the model: `Above tested range`
  /// beyond [AstrSkyModel.aodTestedMax] (never clamped, never a number that
  /// looks tested), `No dimming` when the loss would read 0.0 mag at one
  /// decimal, else `Stars dimmed X mag` with the loss to one decimal.
  static String hazeDetail(double aod) {
    if (aod > AstrSkyModel.aodTestedMax) return 'Above tested range';
    final String loss = AstrSkyModel.aerosolLossMag(aod).toStringAsFixed(1);
    // A loss that rounds to zero at the printed precision is not a dimming.
    return loss == '0.0' ? 'No dimming' : 'Stars dimmed $loss mag';
  }

  /// The haze part of the statement: the model's reference stands in for the
  /// missing hour and is named, so a missing value is never read as clean air.
  static String get _hazeMissing =>
      'Haze unavailable, assuming clear air (AOD ${AstrSkyModel.aodReference.toStringAsFixed(2)}) for the selected hour';

  static const String _aqiMissing = 'Air quality unavailable';

  /// The one short disclosure that the solar flux behind the natural sky was estimated (D-36). It
  /// claims nothing beyond that.
  static const String _airglowEstimated = 'Solar activity estimated';

  /// The words for a stale reading, with its fetch time when there is one.
  static String staleNote(GeoLocation location, DateTime? fetchedAt, DateTime now) {
    final String? when = fetchedAt == null ? null : updatedLabel(location, fetchedAt, now);
    return when == null ? 'Air quality is out of date' : 'Air quality updated $when';
  }

  /// The cloud bar's AQI foot for [input]. It is independent of the cloud:
  /// pending is loading; a covered hour with an AQI is data (stale, with the
  /// time it was updated, when the reading is old); a missing AQI or a
  /// recoverable failure is unavailable with its note and [onRetry]; an
  /// unsupported date is unavailable with its own note and no Retry. While a
  /// Retry runs ([retryBusy]) an unavailable foot is exactly the loading foot.
  static AstrCloudAqi foot(
    CurrentInput<AirQualityReading> input, {
    required GeoLocation location,
    required DateTime now,
    VoidCallback? onRetry,
    bool retryBusy = false,
  }) {
    if (input.isLoading) return const AstrCloudAqi(state: AstrDataState.loading);
    final AirQualityReading? reading = input.value;
    final int? aqi = reading?.usAqi;
    if (reading != null && aqi != null) {
      return reading.stale
          ? AstrCloudAqi(state: AstrDataState.stale, value: aqi, note: staleNote(location, reading.fetchedAt, now))
          : AstrCloudAqi(state: AstrDataState.data, value: aqi);
    }
    final Object? error = input.error;
    if (error is AirQualityUnavailableFailure && error.unsupported) {
      return const AstrCloudAqi(state: AstrDataState.unavailable, note: 'Air quality not supported for this date');
    }
    final bool recoverable = reading != null || airQualityCanRetry(input);
    return AstrCloudAqi(
      state: AstrDataState.unavailable,
      note: _aqiMissing,
      onRetry: recoverable ? onRetry : null,
      retryBusy: recoverable && retryBusy,
    );
  }

  /// The one statement under the readouts, or null when there is nothing to
  /// say (a fresh covered hour, or loading). The parts come in this order,
  /// joined with a middle dot: when a stale reading was updated; the AQI is
  /// unavailable; the date is not supported; the haze is unavailable for the
  /// selected hour (assuming the model's clear-air reference); some other dark
  /// hours had no haze value ([defaultedDarkHours], from the verdict). A Retry
  /// is offered only when a new attempt can help: never for an unsupported
  /// date, not for a stale reading that is otherwise complete, and not for
  /// defaulted dark hours whose first one ([firstDefaulted], from the verdict)
  /// is at or after [requestableEnd], the instant no request reaches (see
  /// `AirQualityEligibility.requestableEnd`): the sentence is the same, only
  /// the Retry goes. Without those two the Retry is offered as before.
  static AirQualityStatement? statement(
    CurrentInput<AirQualityReading> input, {
    required GeoLocation location,
    required DateTime now,
    int defaultedDarkHours = 0,
    bool airglowEstimated = false,
    DateTime? firstDefaulted,
    DateTime? requestableEnd,
  }) {
    if (input.isLoading) return null;
    final List<String> parts = <String>[];
    bool retry = false;
    final AirQualityReading? reading = input.value;
    if (reading != null) {
      // A refresh inside the repository's fresh window makes no request, so Retry would do
      // nothing visible (review WR-02): it is offered for a hole only once a request can run.
      final DateTime? fetched = reading.fetchedAt;
      final Duration? age = fetched == null ? null : now.difference(fetched);
      final bool refreshable = age == null || age.isNegative || age >= CachedAirQualityRepository.refreshInterval;
      if (reading.stale) parts.add(staleNote(location, reading.fetchedAt, now));
      if (reading.usAqi == null) {
        parts.add(_aqiMissing);
        retry = refreshable;
      }
      if (!aodUsable(reading.aod550)) {
        parts.add(_hazeMissing);
        retry = retry || refreshable;
      } else if (defaultedDarkHours > 0) {
        parts.add('Haze unavailable for some hours, assuming clear air');
        // The hours past the request's end are the last of the night, so the first one decides.
        final bool fillable =
            firstDefaulted == null || requestableEnd == null || firstDefaulted.toUtc().isBefore(requestableEnd);
        retry = retry || (refreshable && fillable);
      }
    } else if (input.hasError) {
      final Object? error = input.error;
      if (error is AirQualityUnavailableFailure && error.unsupported) {
        parts.add('Air quality not supported for this date');
      } else {
        parts
          ..add(_aqiMissing)
          ..add(_hazeMissing);
        retry = airQualityCanRetry(input);
      }
    }
    if (airglowEstimated) parts.add(_airglowEstimated);
    return parts.isEmpty ? null : AirQualityStatement(parts.join(' · '), canRetry: retry);
  }
}
