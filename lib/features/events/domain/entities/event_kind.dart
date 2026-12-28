/// How an event behaves in time, which decides its viewing window, whether it
/// is rated, and which frames list it.
enum EventKind {
  /// An instant with no viewing window and no rating, for example an equinox.
  informational,

  /// An instant with a viewing window of the occurrence plus or minus 12 hours,
  /// clipped by any narrower supplied bounds, for example a Moon phase.
  instantWindow,

  /// A contact interval only, for example an eclipse.
  bounded,

  /// An activity period over several nights, for example a meteor shower.
  multiNight;

  /// Whether the visibility evaluation rates this kind of event.
  bool get isRateable => this != informational;
}
