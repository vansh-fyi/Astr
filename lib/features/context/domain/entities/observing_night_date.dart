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
