# Celestial events

The one document for the event engine (`lib/features/events/`). Each event plan extends it with its own types,
conventions and references. It starts with how events are found on device (the source, its coverage, and the types
found so far), then the section every event shares, how an event is rated for a night.

## Finding events

Events are computed on device on the JPL DE442s chain, not with Swiss Ephemeris and not from a feed (D-01).
`JplEventSource` (`lib/features/events/data/jpl_event_source.dart`) implements `ICelestialEventSource` over a list
of `EventFinder`s, and `defaultEventFinders()` returns the registered ones; a later event plan adds its finder
there and the declared coverage grows with it.

### Supported types so far

| Type | Events | Finder | Kind |
| --- | --- | --- | --- |
| `moonPhase` | New Moon, First Quarter, Full Moon, Last Quarter | `MoonPhaseFinder` | informational |
| `equinox` | March Equinox, September Equinox | `SeasonFinder` | informational |
| `solstice` | June Solstice, December Solstice | `SeasonFinder` | informational |
| `opposition` | Mars, Jupiter, Saturn, Uranus, Neptune and Pluto at opposition | `OppositionFinder` | instantWindow |
| `greatestElongation` | Mercury and Venus at greatest eastern or western elongation | `GreatestElongationFinder` | instantWindow |
| `conjunction` | The Moon with Mercury to Neptune, and each planet with each later planet | `ConjunctionFinder` | instantWindow |
| `lunarEclipse` | Total, Partial and Penumbral Lunar Eclipse | `LunarEclipseFinder` | bounded |
| `solarEclipse` | Total, Annular, Hybrid and Partial Solar Eclipse | `SolarEclipseFinder` | bounded |

Moon phases are informational by owner decision OQ-4A (2026-12-28, in `19-OWNER-DECISIONS.md`): a phase is a moment,
so an event of this type shows its time only, with no viewing window and no rating. Equinoxes and solstices are
informational as well. The visibility registry below still holds a composite-object entry for `moonPhase`; it is not
reached, because the evaluation returns the informational result for any event that is not rateable before it asks
the type's rule.

An opposition or greatest elongation is an instant with a viewing window of its occurrence plus or minus 12 hours,
looking at the planet (never the Sun), and is rateable. Its name is the planet's display name followed by `at
opposition`, `at greatest eastern elongation` or `at greatest western elongation`, and its id carries the planet and
the instant (`opposition-mars-20270219T153851Z`).

A conjunction is an instant with a viewing window of its occurrence plus or minus 12 hours, looking at both bodies
(the first named first, never the Sun), and is rateable. Its name is the two display names joined by `and`
followed by `conjunction` (`Moon and Jupiter conjunction`, `Mars and Jupiter conjunction`), with the Moon first and
the planets from Mercury outwards, and its id carries both bodies and the instant
(`conjunction-moon-jupiter-20260103T225425Z`).

A lunar or solar eclipse is a bounded event: its viewing window is its contact interval, not a margin around an
instant (see "Lunar eclipses" and "Solar eclipses" below). A solar eclipse is registered only together with its local
contacts and the rule that rates it, so none is listed unrated. Meteor showers are built but not offered: no cleared
table ships, so the type is not in the declared coverage (see "Meteor showers" below).

### Status at the end of Phase 19 (2026-12-29)

What is built, what each type was qualified against, and what the owner decided. The detail and the numbers are in
the reference sections below. Every comparison is model comparison against another program's computation of the same
quantity, not observation of the sky, and none is an accuracy claim.

| Type | Built | Qualified against | Coverage | Owner conventions and decisions |
| --- | --- | --- | --- | --- |
| Moon phases | yes, informational (time only, no rating) | USNO Astronomical Applications API, 74 phases compared, largest 41.3 s of 90 s | 2000-01-01 to 2027-07-01 | OQ-4A: informational |
| Equinoxes, solstices | yes, informational | USNO, 3 and 3 compared, largest 18.8 s and 30.4 s of 90 s | same | OQ-4A: informational |
| Oppositions, greatest elongations | yes, rateable | CSPICE on the same DE442s (7 and 11 compared; 15.6 s of 60 s and 0.2 s of 120 s); Horizons spot check of two each | same | none beyond the shared 12 hour window |
| Conjunctions | yes, rateable | CSPICE (85 Moon pairs, 23 planet pairs; 2.1 s of 60 s and 53.0 s of 600 s); Horizons spot check of two | same | OQ-5: equal ecliptic longitude, geocentric; 5 degrees (Moon with a planet), 3 degrees (two planets); Mercury to Neptune and the Moon (proposals the owner accepted) |
| Lunar eclipses | yes, rateable, bounded window | CSPICE (8 eclipses, 0.07 s of 10 s) and the NASA catalogue (2.6 s of 120 s on greatest eclipse) | same | OQ-6: NASA convention, Moon minimum altitude 5 degrees, shares 90, 60, 30, 10 percent; OQ-4C: greatest night only |
| Solar eclipses | yes, global event plus the place's local contacts, rateable | CSPICE and the NASA catalogue globally (20 eclipses); 13 local cases against CSPICE (0.045 s of 10 s); USNO list by date and type | same (a local window past 2027-05-20 is Date not supported; no solar eclipse falls there) | OQ-6 constants reused; OQ-4C applied by plan 19-34 as written. **Unconfirmed:** the Sun's minimum altitude is the same 5 degrees (`kEclipseMinAltitudeDegrees`), because the owner recorded one value for the Moon only |
| Meteor showers | engine built, **not offered** | the engine is tested on a synthetic table only; no real value was compared with anything | none: `meteorShower` is not in the declared coverage | D-03-SOURCE: Arlt and Rendtel (2006) not cleared, no table ships; OQ-4B (peak night only, 20 degrees, magnitude 5.0, 75/50/25/10 percent) is recorded for the day a source is cleared |

Rating is by the shared composite object rule for oppositions, elongations and conjunctions, the eclipse rule for
eclipses and the meteor rule for showers; equinoxes, solstices and Moon phases are informational and carry no rating.
Topocentric visibility ends at the Earth-rotation limit of `JplOperationCoverage` (2027-05-20, a stated bound, not a
comparison); event times in the declared coverage end at `LeapSeconds.verifiedUntil` (2027-07-01). Both reopen: IERS
Bulletin C 73 is expected about January 2027.

**Event types that are open (D-18, owner answer report-only on 2026-12-29).** These are not built and are not in the
declared coverage; the owner kept them out of Phase 19: Algol minima, Moon apogee and perigee, Moon greatest
declination, planet retrograde starts, and Earth at perihelion and aphelion. Adding any of them changes the event
set, its glyph (`eventGlyph`), its kind and its map rule, so it needs its own plan, finder, reference and decision.

**Open findings about the event rows (not decided by the owner).** Moon phase, equinox and solstice rows carry a map
button (plan 19-18) because their events carry a Moon or Sun target; if that is not wanted, the rule is
`eventMapTarget`, not the finders. The day-offset words on Upcoming events rows repeat the date column. The Sun
minimum altitude above is unconfirmed. The cost of a local solar eclipse calculation and of event scans on a phone is
unmeasured (Phase 20).

### Coverage and the three non-answers

The coverage is declared in code, never inferred from results: the union of the registered finders' types, from
2000-01-01 UTC to `LeapSeconds.verifiedUntil` (2027-07-01, exclusive). Topocentric visibility is limited
separately, by the Earth-rotation limit of `JplOperationCoverage`.

| Answer | When |
| --- | --- |
| `EventsDateUnsupported(utcTai)` | the span ends after `LeapSeconds.verifiedUntil`: the UTC-TAI offset is unverified there |
| `EventsDateUnsupported(earthRotation)` | the span starts before 2000-01-01, where Earth rotation is qualified from |
| `EventsDateUnsupported(kernel)` | `JplOperationCoverage.kernelInstantLimit` reports the kernel segments do not reach the instant |
| `EventsComputed` with no events | a covered period with nothing in it: an answer, never a failure |
| `EventsFailure` | the kernel did not load (recoverable unless the kernel is malformed) or a scan did not converge (typed `CalculationFailure`) |

A finder only reports events whose occurrence lies inside the covered range. An event just outside the range, whose
window would reach in, is therefore not listed. Moon phases and seasons are informational, so this cannot arise for
them; for an opposition or a greatest elongation it can, within 12 hours of either end of the coverage.

### The overlap rule and identity

A span is half-open. The source asks each finder for the span widened by that finder's `windowMargin` (12 hours for
an instant with a viewing window, zero for an informational instant) and keeps an informational event when its own
instant is in the span, any other kind when its allowed window overlaps it. Results are sorted by occurrence.

The scan grid is anchored to the Unix epoch, not to the requested start, so a given crossing is always bracketed the
same way and refined to the same instant whatever span asked for it. An event's time and its id
(`moon-phase-full-20260729T143543Z`) are therefore the same on every request.

### How a crossing is found

`findCrossings` (`event_finder.dart`) scans the quantity at a coarse step, brackets each sign change of the wrapped
difference to a target with `findRoots` and bisects it with `refineRoot` to 0.5 seconds (`scan_refine.dart`). The scan
runs on the main isolate in slices of 120 steps and awaits a zero-length delay between slices, so the event loop runs
between them. A measured frame-budget gate for the whole app is Phase 20 work, not claimed here.

### Conventions

- **Moon phase.** The Moon's apparent ecliptic longitude of date minus the Sun's reaches 0, 90, 180 or 270 degrees.
  Apparent means geocentric, light-time corrected and with annual aberration (`SolarSystemGeometry`, `aberrated:
  true`). Scan step 6 hours: the elongation moves 3 to 4 degrees a step and never reverses, so no crossing is missed
  or doubled.
- **Equinox and solstice.** The apparent true equinox of date, as USNO defines the seasons: the Sun's apparent
  ecliptic longitude of date (true equator and equinox, true obliquity) reaches 0 and 180 degrees (equinoxes) or 90
  and 270 degrees (solstices). Scan step 1 day.
- **Why aberration is in.** `JplAstroEngine.getMoonPhaseInfo` keeps its geometric elongation, which is right for how
  much of the Moon is lit. A phase's time has to use the apparent longitudes: without annual aberration the Sun's
  position is the geometric one, 20.5 arcsec forward, which is about 8 minutes of time at an equinox, and the Moon
  and Sun are displaced in opposite senses at Full Moon, 80 to 130 seconds. The first run of the validator, before
  aberration was added, missed 9 of 74 phases, all Full Moons, and all six seasons by 477 to 517 seconds against the
  declared 90 seconds. The tolerance was not changed; the geometry was corrected.

- **Opposition.** The planet's geocentric ecliptic longitude of date minus the Sun's reaches 180 degrees. Both
  directions are light-time corrected and read from `SolarSystemGeometry` without annual aberration (the difference
  of two longitudes does not depend on the equinox, and the reference uses the same convention). Scan step 1 day:
  an outer planet's longitude relative to the Sun moves about -0.9 to -1.4 degrees a day and never reverses, so each
  synodic period has one crossing. Mars to Pluto resolve to their system barycentres (NAIF 4 to 9), the only targets
  in DE442s; the centre is offset from the barycentre by under 0.12 arcsec for every one of them
  (`docs/data/barycentre-offset-bound.json`, against a declared target of 60 arcsec), at most about 3 seconds of time at
  an opposition (0.12 arcsec at about 0.04 arcsec a second), which is inside the 60 second limit, so event timing
  ignores it.
- **Greatest elongation.** A local maximum of the geocentric angle between Mercury or Venus (planet centres, NAIF 199
  and 299) and the Sun, with the same light-time-only convention. Eastern when the planet's longitude minus the Sun's
  is positive (an evening object), western when it is negative. Scan step 1 day on the epoch-anchored grid: a sample
  larger than both neighbours brackets a maximum, which `refineExtremum` takes to 0.5 seconds. A maximum is flat, so
  its time is as sharp as the quantity allows, not as the refinement; this is why its limit is wider than an
  opposition's.
- **Conjunction.** Owner decision OQ-5 (2026-12-28, in `19-OWNER-DECISIONS.md`): the instant two bodies have the
  same ecliptic longitude, geocentric, light-time corrected and read from `SolarSystemGeometry` without annual
  aberration. A difference of two longitudes does not depend on the equinox, and the reference uses the same
  convention. The owner chose equal ecliptic longitude from three offered conventions (equal right ascension and
  minimum angular separation were the others) and wrote no limits or body list, so the labelled proposals stand as
  the owner's accepted proposals: a conjunction is listed only when the angular separation at that instant is at
  most **5 degrees** for the Moon with a planet and at most **3 degrees** for two planets, and the bodies are the
  Moon and Mercury to Neptune (Pluto is not in the list; Mars to Neptune resolve to their system barycentres, NAIF 4
  to 8). Two bodies can share a longitude and still be several degrees apart in latitude, which is what the limit
  is for. A pair that includes the Moon is scanned every 3 hours (the Moon gains about 0.6 arcsec a second on a
  planet) and a pair of planets every day (the fastest, Mercury against Venus, is below 4 degrees a day), on the
  epoch-anchored grid, and each crossing is refined to 0.5 seconds. A longitude conjunction is not a minimum
  separation: they differ by hours for the Moon.
- **Geocentric, not topocentric.** The convention is the view from the Earth's centre, the only one that can be
  computed once for every place. The Moon's parallax is up to about 1 degree, so what a site sees can differ from
  the geocentric instant by hours, and the instant listed is not a promise that the pair looks closest at that
  moment from where someone stands. The listed instant is the geocentric one; the viewing window is evaluated per
  site (see "Visibility evaluation"), through the common-window rule below, so a pair is only rated on the part of the
  night in which both bodies are above the horizon together.

### Reference and tolerance: Moon phases and seasons

The reference is the U.S. Naval Observatory Astronomical Applications API (`/api/moon/phases/year` and
`/api/seasons`), for 2026, 2027 and 2028. It is an independent computation of the same quantity, not an observation.
USNO publishes minute-resolution times in UT1; they are compared as UTC (|UT1 - UTC| is under 0.9 s), so a reference
carries up to 30 seconds of rounding.

The tolerance is **90 seconds** for every type and was declared in the fetch script and written into the fixture
before any comparison was run. Fixture: `docs/data/events-usno-moon-seasons.json`, written by
`scripts/ephemeris/fetch_usno_event_reference.py` (Python standard library only; sends a year and nothing else; exits
non-zero on any network or parse error, so no reference time is typed by hand; `--check` re-verifies the stored
bodies, hashes, byte counts, parsed rows and tolerances offline). Each response, with its raw body kept in the file:

| URL | Retrieved (UTC) | Bytes | SHA-256 |
| --- | --- | --- | --- |
| https://aa.usno.navy.mil/api/moon/phases/year?year=2026 | 2026-12-28T05:54:43Z | 6308 | `8e063694ffbf6cb49a650875f4bf1df6c361f955c63886c9fccfbe8aec084fa8` |
| https://aa.usno.navy.mil/api/moon/phases/year?year=2027 | 2026-12-28T05:54:43Z | 6183 | `cd7746fc328f88e6279d0869dfb8b16d50bf87a7cd457ac67b0732f50007c560` |
| https://aa.usno.navy.mil/api/moon/phases/year?year=2028 | 2026-12-28T05:54:43Z | 6309 | `24fd09c1a74a7c0df1557d43fc02c87a1c18ad581c8e4450d3f6cdffd48fa3cb` |
| https://aa.usno.navy.mil/api/seasons?year=2026 | 2026-12-28T05:54:43Z | 827 | `6d62dcd6de55cc5b9cf94df813844bda6750a2438098256e6826e56bcf5c22c4` |
| https://aa.usno.navy.mil/api/seasons?year=2027 | 2026-12-28T05:54:43Z | 827 | `1a0c001621026c30979abb78c5036f43b9234b1000640db588a12cffbc0f6310` |
| https://aa.usno.navy.mil/api/seasons?year=2028 | 2026-12-28T05:54:43Z | 827 | `5b021f3139ac79fca8e26e571faee646d6597bfa6093d188ebc580326a20d68f` |

**Result** (`dart run scripts/ephemeris/validate_events_astronomical.dart assets/ephemeris/de442s.bsp
docs/data/events-usno-moon-seasons.json`, kernel `54d97562...323c`): only references inside the declared coverage are
compared, so the 2027-07-01 limit leaves the later half of 2027 and all of 2028 uncompared (they are kept to show the
source reports them unsupported).

| Type | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Moon phases | 74 | 41.3 s (First Quarter 2026-10-18) | 90 s |
| Equinoxes | 3 | 18.8 s (March Equinox 2027-03-20) | 90 s |
| Solstices | 3 | 30.4 s (June Solstice 2026-06-21) | 90 s |

These numbers show agreement with another program's computation of the same definition, within the reference's own
minute resolution. They are not an accuracy claim against the sky, and the validator makes no comparison before 2026.
Events from 2000 to 2025 are produced by the same code but have no reference in the fixture.

### Rights

The reference times are recorded as U.S. Government data: the API is published by an official U.S. Navy website, the
API documentation page (https://aa.usno.navy.mil/data/api) states no licence or attribution text (read on the fetch
date, 2026-12-28), and works of the U.S. Government are not subject to copyright (17 U.S.C. 105). Attribution given:
Astronomical Applications Department, U.S. Naval Observatory. This is a reading of the page on the fetch date, not
legal advice, and is repeated in the fixture's `source.rights`.

### Reference and tolerance: oppositions and greatest elongations

The reference is CSPICE (spiceypy 8.2.0, toolkit CSPICE_N0067, Python 3.14.6, numpy 2.5.4) on the same unmodified
DE442s the app reads (`54d97562...323c`), Earth-centred, with a light-time-only correction and ECLIPJ2000 longitudes.
Oppositions are the sign changes of the wrapped planet-minus-Sun longitude minus 180 degrees, sampled hourly and
bisected to 0.1 s; greatest elongations are the local maxima found by `gfsep` (relation `LOCMAX`, one-day step), each
checked against the separation an hour either side. Both cover 2026-01-01 to 2028-12-31: 16 oppositions (six bodies)
and 23 elongations (Mercury and Venus, eastern and western).

The limits were declared in the generator and written into the fixture (`limits`, first key) before any comparison:

| Comparison | Limit | Why |
| --- | --- | --- |
| Opposition, like for like | 60 s | the same model on the same kernel; what is left is the frame of the longitude and the finder's refinement |
| Greatest elongation, like for like | 120 s | the maximum is flat, so its time is the least sharp quantity compared |
| Published convention (Horizons) | 1800 s | a different aberration convention, below |

Fixture: `docs/data/events-geometry-reference.json`, written by `scripts/ephemeris/generate_event_geometry_reference.py`
(records the toolkit and library versions, the three kernels with their bytes and SHA-256, the limits and every event
with its time, and for each elongation its side and separation). Validator:
`scripts/ephemeris/validate_events_geometry.dart`, which prints the largest difference per type and exits non-zero on a
difference above its limit, a missing event or an extra event.

**Result** (`dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp
docs/data/events-geometry-reference.json`): only references inside the source's coverage (to 2027-07-01) are compared;
the rest are kept and counted.

| Type | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Oppositions | 7 | 15.6 s (Mars 2027-02-19) | 60 s |
| Greatest elongations | 11 | 0.2 s (Mercury western 2026-11-20) | 120 s |

The opposition difference is the frame, not the finder: the app takes longitudes in the ecliptic of date, the
reference in ECLIPJ2000. A longitude difference does not depend on the equinox, but a planet off the ecliptic (Mars is
4.5 degrees north at that opposition) moves by the ecliptic's own change since 2000, about 1 arcsec, which at the
planet's 0.05 arcsec a second relative motion is a quarter of a minute. A one-off recomputation in the reference
environment with the of-date precession-nutation matrices gave 15.5 s for that Mars opposition (not kept in the
repository). Elongations agree to a fraction of a second because both programs maximise the same geometric angle.

**Spot check against JPL Horizons** (retrieved 2026-12-28, https://ssd.jpl.nasa.gov/api/horizons.api, geocentre
`500@399`, apparent ecliptic longitude and latitude, quantity 31, 10 minute steps; planet and Sun requested separately,
two events of each type). Horizons applies annual aberration, which the reference and the app leave out, so this is a
different convention measured against the declared 1800 s, not a second run of the same model. Each request's URL,
retrieval time, byte count and SHA-256 are in the fixture, with the SHA-256 of the data block (the response header
carries the request time, so the whole-response hash is not repeatable). The event time is taken from a quadratic fit
to the Horizons rows; the same fit applied to CSPICE rows at the same instants is subtracted, so the estimator's own
bias (up to 190 s for a flat Mercury maximum) is not counted as a convention difference.

| Event | Reference time | Horizons minus CSPICE | Estimator bias |
| --- | --- | --- | --- |
| Mars opposition | 2027-02-19T15:38:51.600Z | +723.5 s | +0.0 s |
| Jupiter opposition | 2026-01-10T08:27:42.643Z | +867.0 s | +0.0 s |
| Mercury greatest elongation | 2026-02-19T17:41:08.629Z | +0.0 s | -190.5 s |
| Venus greatest elongation | 2026-08-15T06:31:47.029Z | -13.4 s | -75.3 s |

Annual aberration moves an opposition by minutes (the two measured here are 12 and 14 minutes, the size to expect
from the Sun and the planet being displaced by about 20 arcsec in opposite senses at opposition; Horizons' apparent
place also includes other small terms, so the whole difference is not attributed to aberration alone); it hardly moves
a greatest elongation, where both bodies are displaced together. That is why the viewing window of an instant event is plus or minus 12 hours: the window is
wider than the largest convention difference in the checked events. Both are inside the 1800 s limit.

The agreement is model comparison on one kernel and the same JPL ephemeris, not an observation of the sky, and not
an accuracy claim. The spot check is two events of each type; it is not a sweep. If Horizons cannot be reached when
the fixture is regenerated, the spot check is written as `not run` with the reason and the CSPICE reference stands
alone; the validator prints which case it is.

**Reproduce.** The inputs outside git are the three pinned NAIF kernels (the generator rejects any file whose SHA-256
differs) and the Phase 11 reference environment (`/tmp/astr-spice-validation`, wheels verified in
`scripts/ephemeris/README.md`):

```sh
curl --fail --location https://naif.jpl.nasa.gov/pub/naif/generic_kernels/lsk/naif0012.tls -o /tmp/astr-naif0012.tls
curl --fail --location https://naif.jpl.nasa.gov/pub/naif/generic_kernels/pck/pck00011.tpc -o /tmp/astr-pck00011.tpc
/tmp/astr-spice-validation/bin/python scripts/ephemeris/generate_event_geometry_reference.py assets/ephemeris/de442s.bsp /tmp/astr-naif0012.tls /tmp/astr-pck00011.tpc /tmp/astr-geometry-ref.json
dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp docs/data/events-geometry-reference.json
flutter test --no-pub test/features/events/data
```

Add `--no-spot-check` to generate offline. The CSPICE sections (`oppositions`, `elongations`, `conjunctions`)
reproduce exactly; only `horizonsSpotCheck` varies with the retrieval time, so compare the two files with that key
removed. The generator imports a sibling script, so run it by path without Python's `-I` flag.

### Reference and tolerance: conjunctions

The reference is the same CSPICE setup as for oppositions (`generate_event_geometry_reference.py`, section
`conjunctions`): the unmodified DE442s, Earth-centred, light-time-only correction, ECLIPJ2000 longitudes. For each pair
of the convention's bodies the wrapped longitude difference is sampled every 3 hours, each sign change is bisected to
0.1 s, and the event is kept when the angular separation there (`vsep` of the J2000 directions, which does not depend
on the frame) is within the qualifying limit. The fixture records the convention name, the decision (`OQ-5`), the
two qualifying limits and the body list (`conjunctionConvention`), and 196 conjunctions from 2026-01-01 to
2028-12-31: 153 Moon pairs and 43 planet pairs. The reference scans every pair at 3 hours, finer than the app's one
day step for planet pairs, so two crossings inside a day would show up as a missing or extra event.

The limits were declared in the generator and written into the fixture (`limits`) before any comparison:

| Comparison | Limit | Why |
| --- | --- | --- |
| Moon pair, like for like | 60 s | the Moon's longitude gains about 0.6 arcsec a second on a planet, so an arcsecond of frame difference is under 2 s |
| Planet pair, like for like | 600 s | a planet pair's relative motion is slow (Saturn against Neptune changes by 12 arcsec an hour, 0.003 arcsec a second), so one arcsecond of frame difference is about 300 s |
| Published convention (Horizons) | 1800 s | a different aberration convention |

**Result** (`dart run scripts/ephemeris/validate_events_geometry.dart assets/ephemeris/de442s.bsp
docs/data/events-geometry-reference.json`): only references inside the source's coverage (to 2027-07-01) are
compared; the rest are kept and counted. No event is missing or extra.

| Pair class | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Moon with a planet | 85 | 2.1 s (Moon and Neptune 2027-02-10) | 60 s |
| Planet with a planet | 23 | 53.0 s (Saturn and Neptune 2026-02-20) | 600 s |

The largest planet pair difference is 53 s, a tenth of the limit. Its cause was not separated by a recomputation here;
the same ecliptic-of-date against ECLIPJ2000 frame effect described for oppositions acts on it, and slow relative
motion makes any such effect large in time. The finder's separation at the event agrees with the reference's to
0.005 degrees for every seventh Moon pair (the ones the test checks).

**Horizons spot check** (JPL Horizons, geocentric apparent ecliptic longitude, quantity 31; two events, one of each
class, the same quadratic-fit estimator applied to Horizons and CSPICE rows at the same instants):

| Event | Reference time | Horizons minus CSPICE | Limit |
| --- | --- | --- | --- |
| Moon and Jupiter conjunction | 2026-01-03T22:54:25.233Z | -0.7 s | 1800 s |
| Venus and Mars conjunction | 2026-01-08T02:43:16.687Z | +0.6 s | 1800 s |

Both differences are under a second, as expected when annual aberration displaces two bodies at nearly the same
longitude by nearly the same amount; this is the expectation, not something separately measured. The agreement is
model comparison on one kernel and the same JPL ephemeris, not an observation of the sky, and not an accuracy claim.
The spot check is two events, not a sweep, and is written as `not run` with the reason when Horizons cannot be
reached.

**The common window, proved from independent instants.** A conjunction looks at two bodies, so it is rated only on the
part of the night in which both are usable: `conjunction_visibility_test.dart` reads the first Moon pair and the first
planet pair from the reference, builds each event through `ConjunctionFinder.eventFor` (the finder's own factory), and
scripts both targets' altitudes on a scripted night that starts six hours after the instant, so the event's 12 hour
window covers only its first hours. Targets above the horizon together are rated on the overlap only; targets up at
different times give Not visible; a target below the horizon throughout gives Not visible however high the other is;
and with both up all night the rating ends where the allowed window ends. The altitudes and the sky are made up and
only the instants are independent, so this proves the rule on real event instants, not what a person would see.

### Lunar eclipses

Owner decisions OQ-6 and OQ-4C (2026-12-28, in `19-OWNER-DECISIONS.md`). Code:
`lib/features/events/data/finders/lunar_eclipse_finder.dart`; rating:
`lib/features/events/domain/logic/eclipse_visibility_rule.dart`.

**The convention is the NASA GSFC Five Millennium Catalog of Lunar Eclipses (Espenak and Meeus), which enlarges
Earth's shadows by Danjon's method.** Read from `https://eclipse.gsfc.nasa.gov/LEcat5/shadow.html` and the
catalogue publication NASA/TP-2009-214173 (section 1.3, 1.5):

    penumbral radius  Rp = 1.01 * Pm + Ss + Ps
    umbral radius     Ru = 1.01 * Pm - Ss + Ps

`Pm` is the Moon's equatorial horizontal parallax, `Ss` the Sun's geocentric semi-diameter and `Ps` the Sun's
equatorial horizontal parallax, all geocentric angles; the Moon's radius is `k = 0.2724880` Earth equatorial radii (the
catalogue's mean over the lunar topography). The factor 1.01 is `1 + 1/85 - 1/594`: Danjon's 75 km occulting layer and
a correction for Earth's flattening at latitude 45 degrees. The catalogue does not publish a numeric Sun radius or
Earth radius, so the finder takes them from the NAIF `pck00011.tpc` the reference already pins (Sun 695700 km, Earth
equatorial 6378.1366 km; the generator reads them back from the furnished kernel and stops if they differ). Plan 19-21
reuses these values for solar eclipses.

**Contacts** are the tangencies of the Moon's limb with the shadow: P1 and P4 externally with the penumbra, U1 and U4
externally with the umbra, U2 and U3 internally with the umbra (the catalogue's figure page). **Greatest eclipse** is the
instant the Moon's centre is closest to the axis of the shadow (the catalogue's key page). An eclipse is **total** when
the Moon's limb is internally tangent to the umbra at some instant, **partial** when it enters the umbra without that,
and **penumbral** when it only enters the penumbra; a full moon whose Moon never reaches the penumbra is no eclipse.

**Geometry on the chain.** Everything is geocentric and in J2000 (the angles do not depend on the frame). The shadow axis
points away from the Sun's apparent direction, light time and annual aberration (`lightTimeCorrectedPosition` and
`stellarAberration`); the Moon is where it is at the instant. The 20.5 arcsec of aberration is the displacement of the
shadow caused by Earth's motion during the light's travel to the Moon (about 38 km); the catalogue's apparent Sun
carries it, and leaving it out moves every contact by about 38 seconds. A full moon is found by the Moon-phase scan
every 6 hours; greatest eclipse by golden-section search on the Moon's angular distance from the axis within 4 hours of
it; each contact by bisection on the margin between that distance and the radii (all refined to 0.1 s).

**The window and the rating.** The event is bounded: occurrence at greatest eclipse, window U1 to U4 for an umbral
eclipse and P1 to P4 for a penumbral one (a penumbral contact is not observable by eye, so the umbral ones are the
window when there are any), the Moon the one target, and the same instants for everyone on Earth. Whether the Moon is up
is the local rating's business:

- The observable interval is the contact interval, inside the night, with the Moon at least
  `kEclipseMinAltitudeDegrees` (5 degrees) up, by the straight line between altitude samples.
- The share is the observable time over the **whole** contact interval. It is compared with 90, 60, 30 and 10 percent for
  Excellent, Good, Fair and Poor; any positive share under 10 percent is Very poor; none is Not visible.
- When a forecast covers every observable hour, only the hours within the scorer's own usable cloud limit
  (`CatalogueVisibilityClassification.usableCloudAtMost`) count; observable time with every hour clouded is Too cloudy.
  When any observable hour has no forecast, the clear-sky share stands and the result says the clouds are not included
  (never Too cloudy). No new scorer constant exists.
- No dark-sky test is applied: the eclipse is the point, not a faint object.
- As for every event, the rating is of what is left from the reference: an eclipse in the future, or on another night,
  counts all of it; one under way counts what has not passed; one over is Ended.
- The words, tones and cloud notes come from the shared `CatalogueVisibility` and `projectCatalogueVisibility`; the
  eclipse code types none.

**All of these thresholds are proposals** the owner accepted (OQ-6): design choices, not measurements. The page does
not claim an eclipse is "good" in any sense other than this rule.

**Across dates (OQ-4C, greatest-night).** An eclipse that straddles two observing nights is listed under the night that
contains its greatest eclipse only (`kOccurrenceNightOnlyTypes` in `event_ownership.dart`). Its window stays the whole
contact interval, so the night it is listed under rates the part that falls inside it against the whole interval; the
other night does not list it. The planned alternative (listing under every overlapped night) was not chosen. The polar
day case is decided before the rule is reached: a frame with no night has no verdict.

**Reference and tolerance.** `scripts/ephemeris/generate_event_eclipse_reference.py` writes
`docs/data/events-eclipse-reference.json`: CSPICE (`spkezr`, observer EARTH, J2000, the Sun with `LT+S`, the Moon
`NONE`) on the same unmodified DE442s, with numpy. It is a different code path from the app's: full moons from 6 hour
samples of the ecliptic longitude difference, greatest eclipse as the sign change of a 30 second central difference of
the axis distance, contacts by walking outward in 5 minute steps and bisecting. The limits were declared in the generator
and written into the fixture (`limits`) before any comparison:

| Comparison | Limit |
| --- | --- |
| Finder against the CSPICE reference, every contact and greatest eclipse | 10 s |
| Finder against the catalogue's implied contacts | 180 s |
| Finder against the catalogue's greatest eclipse | 120 s |
| Finder against the catalogue's magnitudes | 0.01 |

**Result** (`dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp
docs/data/events-eclipse-reference.json`, exit 0): the fixture holds 8 eclipses from 2026-01-01 to 2028-12-31 (2 total,
3 partial, 3 penumbral); 3 of them are inside the source's coverage (to 2027-07-01) and the other 5 are compared as a
check of the algorithm only. None is missing or extra and every type agrees.

| Comparison | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Like for like, greatest eclipse | 8 | 0.04 s | 10 s |
| Like for like, any contact | 8 | 0.07 s (P4, 2028-12-31) | 10 s |
| Catalogue, greatest eclipse | 8 | 2.6 s (2027-08-17) | 120 s |
| Catalogue, implied contacts | 8 | 62.8 s (2027-07-18), about 6.4 s for every other | 180 s |
| Catalogue, magnitudes | 8 | 0.0004 | 0.01 |

The like-for-like difference is small because two implementations of one convention on one kernel agree; it is not an
accuracy claim. The catalogue lists durations, not contact clock times, so its implied contacts are the greatest eclipse
minus and plus half the penumbral, partial and total duration, which assumes the contacts are symmetric about greatest
eclipse (the reference's own asymmetry is 0.3 to 8.2 s per eclipse, recorded in the fixture). The 62.8 s is the
2027-07-18 penumbral eclipse of magnitude 0.002, 14 minutes long, where the contacts are ill-conditioned and the
catalogue's minute-resolution duration decides. The catalogue's Terrestrial Dynamical Time of greatest eclipse is
compared on that uniform scale (UTC plus TAI-UTC plus 32.184 s, the app's own offset), not on its extrapolated delta T
(75 s for 2026 against about 69 s in use), which would add 6 s that are not geometry.

**Agreement is model comparison, not observation, and published conventions move contact times by minutes.** The
catalogue uses Danjon's enlargement; the Astronomical Almanac uses Chauvenet's 1/50 (`Rp = 1.02 * (0.998340 * Pm + Ss +
Ps)`), and the catalogue's own page says the choice changes eclipse magnitudes by about 0.006 (umbral) and 0.026
(penumbral). The fixture recomputes every contact under the alternatives (`conventionSensitivity`): under Chauvenet's
convention contacts move by 94 to 171 s on each of the 7 ordinary eclipses (the largest umbral shift is 70 s) and
by 21 minutes on the grazing 2027-07-18 eclipse; under the Sun radius 696000 km the contacts of the 7 ordinary eclipses
move by at most 2.7 s (the grazing one by 32.6 s). A site's own horizon, the Moon's limb profile and the edge of the umbra
(which is not sharp: the catalogue's own note) leave an observer's real contact times uncertain by about as much, so the
page states the convention rather than claiming a single true time.

**Published source and credit.** NASA GSFC Five Millennium Catalog of Lunar Eclipses, 2001 to 2100 page
(`https://eclipse.gsfc.nasa.gov/LEcat5/LE2001-2100.html`, 78017 bytes, SHA-256
`0f640913669a640418f05c173cea0bdeca194fcac6b5b196b6b9ab1b08122792`), read on 2026-12-28 together with its shadow
(`shadow.html`), contact (`figure.html`) and key (`LEcatkey.html`) pages and the catalogue publication PDF (14477450
bytes, SHA-256 `c21e3d13662669ef7609a9624061fcbd9e16d666c97733b5013762019d1fee60`, which states `k=0.2724880`); each
page's digest is pinned in the generator, and a page that no longer matches its pin or its stated convention turns the
published section into `not run` with the reason. The credit line is read from the live copyright page
(`https://eclipse.gsfc.nasa.gov/SEpubs/copyright.html`, which says NASA material may be reproduced without further
permission and asks for this credit, and is recorded in the fixture with its digest): "Eclipse
map/figure/table/predictions courtesy of Fred Espenak, NASA/Goddard Space Flight Center, from eclipse.gsfc.nasa.gov."
The key page still carries an older acknowledgment ("Eclipse Predictions by Fred Espenak and Jean Meeus (NASA's GSFC)").
The fixture stores the values as facts with the credit, not a copy of any page. The site says it will not be updated.

Regenerate (the generator imports a sibling script, so run it by path without `-I`; the two NAIF text kernels must match
their pinned digests, and `--catalogue-pdf` checks the publication's pin and the `k` statement):

    /tmp/astr-spice-validation/bin/python scripts/ephemeris/generate_event_eclipse_reference.py assets/ephemeris/de442s.bsp /tmp/astr-naif0012.tls /tmp/astr-pck00011.tpc docs/data/events-eclipse-reference.json
    dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp docs/data/events-eclipse-reference.json

**Not covered.** No comparison with an observation or a second ephemeris; no local circumstances for a lunar eclipse (a
site's contact times, Moon altitude per contact) beyond the rating's altitude test; no Danjon-versus-Chauvenet
choice per user; no eclipse after 2027-07-01 in the app (the source's declared coverage). Solar eclipses follow below.

### Solar eclipses

Constants from owner decision OQ-6 and the date rule OQ-4C (2026-12-28, in `19-OWNER-DECISIONS.md`), reused from the
lunar eclipses; nothing new was chosen. Code: `lib/features/events/data/finders/solar_eclipse_finder.dart` (the global
event, plan 19-21), `lib/features/events/data/solar_eclipse_local.dart` (the site's contacts, plan 19-34) and
`lib/features/events/domain/logic/eclipse_visibility_rule.dart` (the rating).

**The owner's convention.** The Moon's radius is `k = 0.2724880` Earth equatorial radii (the NASA catalogue's), Earth's
equatorial radius 6378.1366 km and the Sun's radius 695700 km (the pinned NAIF `pck00011.tpc`; the NASA solar catalogue
pages publish no numeric Sun radius either). The shadow axis is the line through the Moon's centre (where it is at the
instant) and the Sun's apparent centre (light time and annual aberration), the same two places as the lunar eclipses.

**Global definitions** (`SolarEclipseFinder`; the same for everyone on Earth). With `d` the distance between the Moon
and the Sun, `sin f1 = (Rs + Rm) / d` and `sin f2 = (Rs - Rm) / d` are the half-angles of the penumbral and umbral cones,
and with `zeta` the Moon's height above the fundamental plane (the plane through Earth's centre perpendicular to the
axis) toward the Sun, the radii at that plane in Earth radii are

    penumbral radius  l1 = (zeta * tan f1 + Rm / cos f1) / Re
    umbral radius     l2 = (Rm / cos f2 - zeta * tan f2) / Re      (negative: an antumbra, an annular eclipse)

**Gamma** is the distance of the axis from Earth's centre in Earth radii, positive when the axis crosses the plane north
of Earth's centre (north is the projection of the pole of date). **Greatest eclipse** is the instant gamma is least (the
NASA catalogue's definition). A new moon is an eclipse when gamma is under `1 + l1`; it is partial when gamma is not
under `1 + |l2|`, total when `l2` is not negative, and otherwise annular or, if `l2` turns positive within the height of
the central line, hybrid. The global event's window is the first to last instant the penumbra touches Earth (gamma equal
to `1 + l1`), up to about 6.5 hours, with the Sun its one target. Earth is a sphere of one equatorial radius there.

**Local definitions** (`solarEclipseLocal`; the place's own). The Sun and the Moon are the qualified topocentric
directions of the app (reception light time, stellar plus diurnal aberration, a WGS84 site at the effective height, the
IAU 2006/2000B Earth orientation with UT1 taken as UTC and no polar motion, no refraction). The angular radii are the
asin of the recorded Sun radius and the Moon's `k * Re` over each topocentric distance.

- **C1 and C4**, the first and last contact, are the instants the angular separation of the centres equals the sum of the
  radii. **C2 and C3** are where it equals their difference; they exist only inside the umbra or antumbra.
- The **maximum** is the instant the separation is least. The **magnitude** is the fraction of the Sun's diameter the
  Moon covers then, `(rs + rm - separation) / (2 rs)`; one or more is total. The **obscuration** is the fraction of the
  Sun's disc covered (the lens of the two discs).
- The separation has one minimum in the span (the Moon moves about 0.55 degrees an hour past the Sun, always faster than
  the site's parallax motion, at most about 0.25), found from a 2 minute scan then a golden-section search, and each
  contact is bisected to 0.01 s. An eclipse whose separation never falls below the sum is **not visible at the
  site** (`SolarEclipseLocalAbsent`), complete evidence and not a failure.
- **Not computed beyond the qualified range.** Every time the search reads is checked against
  `JplOperationCoverage` (the Earth-rotation end `rotationEndUtc`, 2027-05-20, and the verified leap-second limit,
  2027-07-01). An eclipse whose padded span reaches either gives `SolarEclipseLocalUnsupported` with the limit and no
  time; the screens read it as Date not supported, never a guessed time. The global event is still listed (the source's
  coverage runs to 2027-07-01); only its local circumstances are withheld. No solar eclipse falls between the two limits.

**The rating** (`EclipseVisibilityRule`, the shape the lunar eclipses use, on the place's window).

- The viewing window is the local C1 to C4. A solar eclipse is a daytime event, so no night is intersected, no dark-sky
  test is applied and no sky hour is read; a polar-day frame and a Zone or sky failure cannot hide it.
- The observable interval is the local window with the Sun at least `kEclipseMinAltitudeDegrees` (5 degrees) up. The owner
  recorded one minimum altitude (OQ-6, stated for the eclipsed Moon); the Sun uses that single value, and it is the one
  reading of "the owner's minimum altitude" to confirm.
- The share is the observable time over the **whole local window**, compared with 90, 60, 30 and 10 percent for Excellent,
  Good, Fair and Poor, as for the lunar eclipses; none observable is Not visible.
- Cloud is the forecast hours over the local window. With a forecast covering every observable hour, hours within the
  scorer's usable cloud limit count, and observable time with every hour clouded is Too cloudy. When any observable hour has
  no forecast the clear-sky share stands with the note that clouds are not included (never Too cloudy).
- A place with no local eclipse is Not visible; an unsupported date is unavailable (Date not supported); an altitude that
  cannot be computed is unavailable. No word is typed in the rule and no eye-safety statement is made or implied.
- **Across dates (OQ-4C, greatest-night).** A solar eclipse is listed under the observing night that contains its global
  greatest eclipse only (`kOccurrenceNightOnlyTypes`): a morning eclipse belongs to the frame that began the previous
  noon. Its window can cross a place's noon, where a frame begins, which is why overlap frames are not used. The plan took
  OQ-4C to apply to solar eclipses; the owner decided it for lunar eclipses.

**Reference and tolerance.** `scripts/ephemeris/generate_event_eclipse_reference.py` writes `solarEclipses` in
`docs/data/events-eclipse-reference.json`. The global elements are CSPICE (`spkezr`, `pxform`) with numpy (see the plan
19-21 results). The local circumstances (`solarEclipses.localCircumstances`) are a second implementation: CSPICE `spkezr`
barycentric states with an iterated light time and `stelab` for the observer's aberration, and ERFA (`nut00b`, `pfw06`,
`fw2m`, `gst06`, `gd2gc`) with UT1 taken as UTC, none of the app's reader, time-scale or aberration code. The sites are
three fixed public places, never a user or device coordinate: Reykjavik 64.1466 N 21.9426 W (20 m), Madrid 40.4168 N
3.7038 W (650 m) and Sydney 33.8688 S 151.2093 E (25 m); the heights are declared model inputs (rounded city
elevations), not survey values, and both implementations use the same. The case list covers every eclipse before the
Earth-rotation end (9, from 2023-04-20 to 2027-02-06) at each site, and records the sites with no local eclipse. The limits
were declared in the generator and written into the fixture before any comparison:

| Comparison | Limit |
| --- | --- |
| Local C1, C2, C3 and C4 against the reference | 10 s |
| Local maximum against the reference | 10 s |
| Local magnitude, local obscuration | 0.001 each |

The 10 s contact limit is the plan's; the maximum, magnitude and obscuration limits were added by plan 19-34 for
quantities the plan names but gives no number for.

**Result** (`dart run scripts/ephemeris/validate_events_eclipse.dart assets/ephemeris/de442s.bsp
docs/data/events-eclipse-reference.json`, exit 0): 27 cases, of which 13 are visible (only one, Reykjavik on 2026-08-12,
is inside the total phase, so C2 and C3 are checked on that case alone; the other 12 are partial) and 14 sites have no
local eclipse (all agree on the absence; the nearest miss, Madrid on 2027-02-06, is 58 arcsec short of first contact).

| Comparison | Compared | Largest difference | Limit |
| --- | --- | --- | --- |
| Local first, second, third or last contact | 13 visible cases | 0.045 s | 10 s |
| Local maximum | 13 | 0.040 s | 10 s |
| Local magnitude | 13 | 0.000005 | 0.001 |
| Local obscuration | 13 | 0.000005 | 0.001 |

Global results (plan 19-21), for the record: 20 eclipses from 2023 to 2031, the finder within 0.06 s of the CSPICE
reference (greatest eclipse), under 0.000005 in signed gamma and within 0.07 s on the penumbral contacts; within 1.9 s and
0.00005 of the NASA catalogue and equal in type; equal to the USNO list in date and type for 2026 to 2028.

**Published sources and credit.** NASA GSFC Five Millennium Catalog of Solar Eclipses, 2001 to 2100 page
(`https://eclipse.gsfc.nasa.gov/SEcat5/SE2001-2100.html`, 127736 bytes, SHA-256
`a9c08f5b4b51d5c85ccfa18d8bfccd98ec8a7d93f06e2d40691943b4105acf9e`) with its key page (`SEcatkey.html`, 14821 bytes,
`714d4d35e9eebf335a5c9c651fd994911a8d1d5f82ebb7a9e7c4e1c59a8b9113`), each pinned in the generator; the credit line, read
from the live copyright page, is "Eclipse map/figure/table/predictions courtesy of Fred Espenak, NASA/Goddard Space Flight
Center, from eclipse.gsfc.nasa.gov." The USNO list is `https://aa.usno.navy.mil/api/eclipses/solar/year?year=` for 2026,
2027 and 2028 (a date and a type, no time, and no coordinate sent). Both cross-checks were run by plan 19-21.

**Published local circumstances were not available and were not used.** The USNO eclipse service ends in 2024, so
there is no published local contact time for 2026 to 2028 to compare; the local contacts are compared with an independent
implementation only, and the fixture says so (`localCircumstances.published`).

**Limits, stated.** The agreement is model comparison on one kernel and one convention, not an observation of the sky.
The local model is geometric: no refraction (the Sun's altitude is the geometric one), no limb profile or lunar
topography, no polar motion, UT1 taken as UTC (the stated bound of the Earth-rotation range, 13.54 arcsec at its end), and
the Earth is a WGS84 ellipsoid locally but a sphere in the global span. A site's real contact times differ by seconds
from any model for these reasons. The local contact limit of 10 s says two implementations agree, not that a
contact will be seen at that second. Global first contact on a sphere differs from a place's by up to a few seconds, which
is why the local search pads the span by 5 minutes. A grazing site (separation within tens of arcseconds of the sum)
could be classified differently by another model. This plan adds **no eye-safety statement**: the app states none here
and the rating never says an eclipse is safe or unsafe to look at.

Regenerate the local block alone (no network; the two NAIF text kernels must match their pinned digests):

    /tmp/astr-spice-validation/bin/python scripts/ephemeris/generate_event_eclipse_reference.py assets/ephemeris/de442s.bsp <naif0012.tls> <pck00011.tpc> docs/data/events-eclipse-reference.json --local-only

and the whole solar section (global elements, the NASA and USNO cross-checks and the local block) with `--solar-only`.

### Meteor showers

**Status: built, not offered.** Meteor showers are not supported by the app. A shower cannot be derived from the
ephemeris, so it needs a fixed table with recorded provenance and redistribution terms (D-03), and no source is cleared.
The owner named the IMO Working List (Arlt and Rendtel, "A new Working List of meteor showers", WGN 34 no. 3, 2006, pp.
77-84) and on 2026-12-28 recorded it **not cleared**: no terms, no written permission, no attribution wording and no
file were supplied (`D-03-SOURCE` in `19-OWNER-DECISIONS.md`, and "D-03 meteor shower source" in
`docs/catalogue-owner-gates.md`, which also lists the sources examined and what clearing needs). No shower value was
typed from memory or taken from another app. `kMeteorShowersShipped` (`meteor_shower_finder.dart`) is therefore false:
`defaultEventFinders()` leaves the finder out, the declared coverage does not list `meteorShower`, and no shower row
reaches Home or Forecast. Plan 19-35 confirmed this outcome: no asset ships, `assets/events/meteor_showers.json` is
absent, `NOTICE` carries no shower credit, and `test/features/events/data/meteor_shower_table_test.dart` ties the flag,
the asset, `pubspec.yaml`, `NOTICE` and this section together so they cannot drift apart.

**The engine is ready for the day a source is cleared.** It is tested only on a synthetic table
(`test/fixtures/events/meteor_showers_test_table.json`: invented names, codes and numbers, marked synthetic, never
bundled, and not listed in `pubspec.yaml`).

**How the table is read and validated** (`meteor_shower_table.dart`). The file is JSON with no executable content, read
once from `assets/events/meteor_showers.json` and shared (a failed load is not cached). `MeteorShowerTable.parse`
validates the whole document and throws a `FormatException` on the first violation, so one bad value rejects the file
and no shower is offered: the schema version, no unknown field, a provenance block with every field present and
non-empty (source, URL, terms identifier, retrieval date as a real calendar date, the SHA-256 of the original as 64
lower-case hex digits, the equinox convention), a size of at most 64 KiB (checked before decoding) and at most 200
showers, unique codes, finite coordinates (solar longitude 0 to under 360, right ascension 0 to under 360, declination
-90 to 90), a rate and a population index within bounds, and valid month-and-day activity dates whose end differs from the
start (an end earlier in the calendar wraps the new year). A finder that cannot load the table offers no shower and does
not fail the other events.

**Year independence.** Each shower's peak is stored as the Sun's ecliptic longitude, not a date. The finder
(`MeteorShowerFinder`) finds the instant the Sun's apparent longitude of the date reaches it in each year of the span,
with the same root as `SeasonFinder` (a daily scan refined to 0.5 seconds). The table must state its equinox convention in
its provenance. Only `apparent-of-date` (the true equinox of date, the convention of the seasons) is converted; a source
whose longitudes are on another equinox (for example J2000.0, which differs by about 0.36 degrees, about 8.6 hours,
at today's epoch) is **rejected on load** until a conversion is written and tested, rather than converted wrongly. The
conversion is checked against the USNO equinox and solstice times for the longitudes 0, 90, 180 and 270 degrees, and
every other longitude by reading the Sun's longitude back at the peak. Activity start and end are month and day windows
and are kept in the table; they do not widen the window (below).

**How a shower shows across nights (owner decision OQ-4B: peak night only).** A shower is one row under the night
that holds its peak. Its viewing window is the peak instant plus or minus 12 hours (`windowMargin` 12 hours), like any
instant event, and it is not listed on its other active nights. The event is `EventKind.multiNight`, looks at its radiant
as a `FixedEventTarget`, and carries the zenithal hourly rate as `detail` when the table gives one. The id is
`meteor-<code>-<instant>`.

**How a shower is rated** (`MeteorShowerRule`, registered for `EventType.meteorShower`). A shower has no point-source
magnitude, so the star scorer cannot rate it. The rule counts, inside the window and the night, the dark hours of the
sky whose limiting magnitude reaches the minimum, with the radiant (the altitude from `fixedTrajectory`, straight lines
between samples) at or above the minimum altitude, and divides that qualifying time by the dark time of the window. The
share gives the tier; no word is typed in the rule, the result is the shared `CatalogueVisibility`. Usable forecast cloud
over every qualifying hour is Too cloudy; cloud over some of them lowers the share; a missing forecast is the clear tier with
the clouds not included, never a verdict of cloud. No qualifying hour is Not visible; a rating is of what is left from the
reference instant and Ended once it has passed. A gap in the radiant's altitude is never bridged.

**Proposals.** Every threshold is a labelled proposal the owner accepted (OQ-4B), a design choice and not a measurement:

| Constant | Value |
| --- | --- |
| `kMeteorMinRadiantAltitudeDegrees` | 20 degrees |
| `kMeteorMinLimitingMagnitude` | 5.0 |
| Excellent, Good, Fair, Poor (share of the dark time) | 75, 50, 25, 10 percent; a share above zero but under 10 percent is Very poor |

The hourly rate of a shower falls as its radiant sinks, but the size of that effect is an **unverified factor**: it is not
applied, which is why the altitude is a threshold and not a weight.

**Map control.** A meteor radiant is not an object the Sky Map can hold, so a shower has no map control (owner decision
OPEN-4b, plan 19-18).

## Visibility evaluation

An event is rated on its real opportunity, with the same ladder, words and tones as an Objects row. Nothing in
the event code defines a threshold, a tier or a word: it builds the inputs of the Phase 18 object-visibility
scorer (`CatalogueVisibilityClassification`, documented in `planets-sky.mdx`, "Object visibility") and maps its
result.

Code: `lib/features/events/domain/logic/event_visibility_rules.dart` (the rules),
`lib/features/events/domain/entities/event_visibility.dart` (the result) and
`lib/features/events/presentation/providers/event_visibility_provider.dart` (the keyed, bounded evaluation).

### The intersection rule

The event's allowed window, the night's eligible interval and the observing windows of every required target are
intersected, and only the resulting opportunity is rated.

- The allowed window is `[allowedStartUtc, allowedEndUtc)` of the event: its occurrence plus or minus 12 hours,
  narrowed by any supplied bound, or its contact interval, or its activity period.
- The night is the shared observing night of the frame (sunset to the next sunrise, `NightInterval`).
- The clip is the intersection of those two, `clipToAllowedWindow`. When it is empty (a window that lies
  entirely in daylight, or entirely outside the night) the event has no opportunity and reads Not visible; no sky
  or trajectory is asked for.
- Each target's altitude is then taken over exactly the clip, and the sky hours that overlap the clip are handed
  to the scorer.

### Composite geometry

An event with several targets uses one geometry (`compositeGeometry`): on the instants every target has a sample
for, the pointwise minimum of the altitudes, and the faintest target's magnitude (`faintestMagnitude`). The
scorer's usual altitude, margin and cloud limits then give the weakest band at each instant, so two targets that
are up at different times have no common window and read Not visible.

- A gap between shared instants longer than the coarsest step is never bridged, and a target with no sample is
  never padded: the evaluation is then unavailable (a calculation that failed), not a guess.
- An unknown or non-visual brightness wins over a number, so the scorer names it (unknown brightness) instead of
  a wrong comparison being made.
- The family is the Moon when every target is the Moon, a star (dark-sky rule only, no bright-planet twilight
  estimate) when any target is a fixed direction, and a planet otherwise. An event that looks at the Sun, and an
  event with no target, are not scored.
- The minimum of two straight lines between samples is not itself straight; the composite is the minimum at the
  sample instants joined by straight lines, the interpolation the scorer applies to any one object. Between two
  samples where the targets cross it is an approximation of the true minimum; that has not been measured.

### The clip is applied outside the scorer

The scorer evaluates `[nightStart, nightEnd)` and its Python reference, Dart implementation and website port,
with their shared vectors, must agree interval for interval. An optional clip inside `classify` would change all
three. The evaluation therefore leaves the scorer untouched and gives it the intersected interval as its night,
a geometry that covers exactly that interval and the sky hours that overlap it, so the result is the scorer's
own for a shorter night. `catalogue_visibility_test.dart` and the shared vectors pass unchanged.

### The reference instant

`CatalogueVisibility.at(reference)` rates what is left of the opportunity from the reference. The reference is
stated once (`eventReferenceFor`): the selected night is rated from the observer's selected instant, every other
night from its start. A passed occurrence with window remaining is therefore rated from the reference forward,
and a window that is over reads Ended. Home and Forecast read the same family member for the selected night, so
the same event reads the same on both. The settled evaluation does not depend on the reference: a clock tick
re-projects it (`EventVisibility.at`) and asks for nothing.

### Outcomes

The seven outcomes (`EventVisibilityStatus`) are distinct, because each is a different thing to say.

| Status | Meaning |
|--------|---------|
| informational | An instant only (an equinox or a solstice): its occurrence time is kept, it is never rated. |
| rated | At least one suitable interval is left; the tier, windows and cloud disclosure are the scorer's. |
| notVisible | Complete evidence and no clear-sky opportunity: the geometry, the sky or the allowed window rule it out. |
| tooCloudy | A clear-sky opportunity exists and usable forecast cloud covers all of it. |
| ended | A suitable window has passed and none is left. |
| unavailable | Not scored, with a typed cause (position, orbit, brightness, zone, sky), never merged into another outcome. |
| noNight | The frame has no night (polar day): a rateable event has no verdict; an informational event is unaffected. |

A missing forecast is never read as cloud. An hour the forecast does not cover keeps its clear-sky baseline and
the result is the clear-sky tier with the note that clouds are not included (`cloudIncluded` false).

### Limits of weather coverage

Cloud is judged hour by hour with the same eligibility as Home (`WeatherGuidanceEligibility`) against the
retained weather window (today plus or minus 10 days). An hour outside it, or not in the retained forecast, has no
cloud value. Open-Meteo documents that hourly values beyond its high-resolution models are interpolated from
coarser models; the app states coverage, not skill, so a rated or Too cloudy outcome far from today says what the
forecast says and nothing more. The forecast over an event's own window (`cloudHours`, restricted to the frame)
is carried to the rules for the types that must read daytime cloud (an eclipse); the object rule reads the
night's hours only.

### Which frames list an event

An event belongs to the frame that contains its occurrence. A rateable event whose allowed window overlaps
another frame may be listed there as a secondary occurrence, and only when the clipped opportunity in that frame
is rated or Too cloudy. A Not visible secondary is dropped. A lunar or solar eclipse is the exception (OQ-4C): it is listed
under its greatest-eclipse night only (`kOccurrenceNightOnlyTypes`), never as a secondary occurrence. The evaluation supplies the status per frame; the
lists (Events of today, Upcoming events) apply this rule using `eventsOwnedBy(includeOverlap: true)`.

### Registry

`kEventVisibilityRules` maps an `EventType` to its `EventVisibilityRule`. Equinoxes and solstices are
informational; conjunctions, oppositions and greatest elongations use the composite object rule (the `moonPhase`
entry is not reached: Moon phases are informational, see "Supported types so far"); a lunar eclipse uses
`EclipseVisibilityRule` (the bounded contact interval, see "Lunar eclipses") and a solar eclipse the same rule on the
place's local contact window (see "Solar eclipses"; its provider path localizes the contacts inside the gate and needs
neither a night nor a sky). A
type with no registered rule would be not scored (`UnmodelledEventRule`, cause: no model for the family) rather than
rated with a star's rule; every type now has its own rule. A meteor shower uses `MeteorShowerRule`, the radiant's altitude
and the dark sky (see "Meteor showers"); the rules above were not edited. `EclipseVisibilityRule` builds its result through
`CatalogueVisibilityClassification.projected`, an additive factory that lets a rule supply its own answer at a
reference instant in the shared `CatalogueVisibility` words; the scorer's `classify` and thresholds are untouched.

### Work and staleness

`eventVisibilityFamily` is keyed by the observing night of the frame date (place, zone, effective height, frame)
under the model `event-visibility-1` with the event id as identity, and is read through `settledForKey`
(`eventVisibilityStateFamily`): a new place, date or event is pending in the same frame, and a reply for a
superseded key is dropped. `EventVisibilityGate` bounds the work: at most four evaluations at once, one shared
in-flight evaluation per key, and a least-recently-used cache of settled results (a calculation that failed is
asked again, never remembered).
