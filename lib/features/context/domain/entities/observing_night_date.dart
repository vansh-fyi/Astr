/// The one definition of "the night for a civil date".
///
/// The night for civil date D is the one that begins on the evening of D, in
/// the place's own zone. Every explicit selection of a night (the top-bar
/// stepper, the night picker, a Forecast row) is therefore anchored at
/// [kObservingNightHour] on D, and every reader of the selection maps it back
/// to D with [observingFrameOf]. Keeping both halves here means the label, the
/// verdict, the highlights and the Forecast cannot disagree about which night
/// is selected.
library;

/// The local hour a selected night is anchored at: the evening of its civil
/// date. This is also the hour the Forecast samples.
const int kObservingNightHour = 22;

/// The half-width, in civil days, of the selectable and predicted range of
/// nights: today minus this through today plus this, in the observing place's
/// own civil date. The top-bar stepper, the night picker, the Sky Map picker
/// and the shared selected night all read it through [observingNightBounds].
const int kObservingNightRangeDays = 10;

/// The first and last selectable civil dates, both inclusive, around
/// [placeToday].
///
/// Only the year, month and day of [placeToday] are read, so pass the
/// observing place's own date. Each bound is built from calendar fields, never
/// by adding a [Duration], so a daylight-saving change cannot move it.
({DateTime first, DateTime last}) observingNightBounds(DateTime placeToday) => (
      first: DateTime(placeToday.year, placeToday.month,
          placeToday.day - kObservingNightRangeDays),
      last: DateTime(placeToday.year, placeToday.month,
          placeToday.day + kObservingNightRangeDays),
    );

/// [selected] moved to the nearest bound of [observingNightBounds] when its
/// civil date is outside them; otherwise [selected] unchanged.
///
/// A moved result keeps the hour, minute and second of [selected] and carries
/// the nearest bound's civil date as a zone-less wall-clock value, so the
/// caller copies its fields into the place's zone.
DateTime clampObservingNight(DateTime selected, DateTime placeToday) {
  final ({DateTime first, DateTime last}) bounds =
      observingNightBounds(placeToday);
  final DateTime civil = DateTime(selected.year, selected.month, selected.day);
  final DateTime? bound = civil.isBefore(bounds.first)
      ? bounds.first
      : civil.isAfter(bounds.last)
          ? bounds.last
          : null;
  if (bound == null) return selected;
  return DateTime(bound.year, bound.month, bound.day, selected.hour,
      selected.minute, selected.second);
}

/// The wall-clock evening of [civilDate], at [kObservingNightHour].
///
/// Only the year, month and day of [civilDate] are read, whatever hour or zone
/// it carries, so a midnight input and a noon input give the same night. The
/// result is a zone-less wall-clock value built from calendar fields, never a
/// 24-hour addition, so a daylight-saving change cannot move it; the observer
/// copies its fields into the place's zone.
DateTime observingNightInstant(DateTime civilDate) =>
    DateTime(civilDate.year, civilDate.month, civilDate.day, kObservingNightHour);

/// The civil date of the noon-to-noon frame that holds [local], as the UTC
/// midnight of that date.
///
/// A frame starts at local noon: from midnight to 11:59 [local] belongs to the
/// frame that began the previous evening (the night in progress), and from
/// 12:00 it belongs to the frame of its own date. [local] must already be the
/// place's wall-clock time. Month and year boundaries roll over through
/// [DateTime.utc].
DateTime observingFrameOf(DateTime local) =>
    DateTime.utc(local.year, local.month, local.hour < 12 ? local.day - 1 : local.day);
