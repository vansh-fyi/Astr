/// The kinds of celestial event Astr lists (D-02).
///
/// The list is closed on purpose: no Algol minimum, Moon apogee or perigee,
/// Moon greatest declination, planet retrograde start, perihelion or aphelion
/// type exists (D-18), and a test pins [EventType.values] to exactly these
/// nine names.
enum EventType {
  /// New Moon, first quarter, Full Moon and last quarter.
  moonPhase,

  /// Two bodies share the same ecliptic longitude or right ascension.
  conjunction,

  /// A meteor shower at its peak and over its activity period.
  meteorShower,

  /// A solar eclipse.
  solarEclipse,

  /// A lunar eclipse.
  lunarEclipse,

  /// A planet opposite the Sun in the sky.
  opposition,

  /// Mercury or Venus at its largest angle from the Sun.
  greatestElongation,

  /// The March or September equinox.
  equinox,

  /// The June or December solstice.
  solstice;
}
