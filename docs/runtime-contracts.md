# Runtime contracts for implementation

**Current baseline — 2026-12-02:** JPL DE442s is active, the fourteen design-system migration plans are built, and Phase 10 is closed. The owner confirmed the simulator checklist. See [the reconciliation ledger](phase-10-reconciliation.md) for the closeout evidence and [the handoff](session-handoff.md) for the next phase.

**Phase 10 runtime integration:** the scientific input guard (`ObserverInputKey`, `CurrentInput<T>`); typed location causes with local recovery; the shared toast and dialog; the five-minute return reset with interruption leases; the durable GPS-off reminder; the shared spinner and startup composition; startup that follows real work; weather and zone eligibility with the sky verdict and a local, deduplicated Retry; every Home card, sheet, graph layer, hourly row and highlight keyed by exactly its inputs; Forecast nights as independent keyed facts; and the object detail, its events and its visibility graph keyed by object, place and date. Each section below states its own contract.

**Release checks:** Phase 20 covers physical Android and iOS qualification, including native permission and accessibility parity. Typed astronomy events and height conventions are in place since Phase 11 (see [Phase 11 operation limits](#phase-11-operation-limits)); no observing call returns a null event. The bundled seed stays a 32-object starter set whose miss is missing coverage, and a confirmed absence needs a complete source. Catalogue sources, breadth and caches are Phases 12 to 18. The nightly Forecast model and migrated-screen acceptance are Phase 19, and the weather age policy is an explicit unresolved limit (no cutoff). Phase order is unchanged.

Home cloud cover projects a captured scientific input key before showing retained values. `ObserverInputKey` distinguishes coordinates, model, optional UTC instant/interval and object identity; irrelevant display names and selection generations are not scientific inputs. Hourly weather uses its UTC hour, so ordinary minute ticks do not reset the value. `CurrentInput<T>` separates pending, ready and failed presentation from repository envelopes: another key is pending immediately, while a matching valid value stays visible during a quiet refresh. Unknown cloud is null, never a synthetic zero. The remaining consumers were integrated by plans 10-08 to 10-11, in the sections below.

Prepared 2026-10-11. This document defines interfaces and invariants for the agreed behaviour in [next steps](next-steps.md). Implementation status is recorded with each delivered contract, including the [Sky Map](#sky-map-runtime). Website guidelines remain authoritative for all presentation. Numerical performance limits remain in the catalogue measurement gate.

**Implementation status at pause (historical, 2026-10-11):** partial R2/R3 implementation has a passing automated checkpoint (537 tests, 29 skipped); background refresh is deferred to keep cache writes in the foreground; this contract remains the target, not a claim of completion. See [session handoff](session-handoff.md) for gaps and verification.

## Observer selection and asynchronous work

**Phase 10 acquisition boundary (2026-11-01):** `DeviceLocationService`
accepts an injectable `LocationPlatform`, keeping `ILocationService` unchanged.
Disabled services return `LocationServicesDisabledFailure`; permission denial
retains `PermissionFailure.permanentlyDenied`; time limits return `TimeoutFailure`;
unexpected service/permission/provider failures return `LocationFailure`.
`onPermissionPromptChanged(active: true/false)` brackets only the actual OS permission
future, including exception cleanup. The platform position `timeLimit` starts
after that future; there is no competing outer timeout. Overlapping callers
share one device attempt and one permission prompt while it is in flight. Smart launch preserves
these causes through `LaunchServiceDisabled`, `LaunchPermissionDenied`,
`LaunchTimeout` and `LaunchLocationUnavailable`. Zone-prefetch failure after a
valid fix keeps `LaunchSuccess` with unavailable zone data. H3 preparation failure
is generic unavailability, never evidence of a GPS timeout or disabled services.

`observerAcquisitionProvider` exposes `ObserverAcquisitionState`: phase
(`unresolved`, `acquiring`, `resolved`, `fallbackChoiceRequired`), attempt origin
(`automatic`, `explicitCurrent`), generation, typed failure, optional stored fix,
and separately identified `previousContext`/`previousRecordedAt`. For the
location picker, it also exposes the latest device fix from this session. A failed
device lookup clears that fix. Selecting another place does not replace it.
`refreshLocation(origin: ...)` preserves manual time; only a genuine return
changes it. Home pull-to-refresh refreshes weather for a manually selected
place without reacquiring GPS or changing the night. For a device or last-known
place it makes an explicit current-location attempt before refreshing weather.
Cold acquisition and a genuine-return reset declare automatic intent.
Riverpod can retain an old payload through loading/error. Retained GPS coordinates
are relabelled last-known and shell recovery covers the prior content instead of
promoting it to a current fix. The acquisition state keeps the previous
place/date as data; the location sheet no longer shows it as a disclosure (quick
261107-vnt-06, owner decision to confirm). Manual search stays reachable while
acquisition is pending and after failure. A last-known action exists only with a
stored fix; its original recording time, including unknown age, survives
selection and reverse geocoding. Manual selection invalidates pending fix/name
completions.

**Phase 10 genuine return (2026-11-01, D-01):** `MyApp` forwards every
`AppLifecycleState` to one owner, `ObserverLifecycleController`
(`observerLifecycleProvider`, beside the shared context). `hidden` or `paused`
starts one away interval timed by `observerClockProvider`; further `hidden`/`paused`
signals are duplicates of the same interval and never restart it. `inactive` alone
(OS alerts, the notification shade) starts nothing, and `resumed` without an open
interval is not a return, so a missing notification never invents one. At `resumed`,
`classifyObserverReturn` decides: away for less than `kResumeReacquireThreshold`
(five minutes) is brief, including a clock that moved backwards; 4:59.999 keeps the
selection and exactly 5:00 resets it. An acquisition still running is not restarted.
Only a genuine return calls `AstrContextNotifier.resetToCurrentSelection()`, which
resets both place and time: it re-acquires with automatic origin (so it can never
clear a durable GPS Ignore) and the next resolved selection uses the current clock,
including a place chosen manually after the reset's fix fails. The failed reset
keeps the old manual place/date as the separately identified previous context. One
away interval resets at most once. Every other return advances current-time mode to
the clock at once without a new generation; manual time stays fixed until an explicit
date choice or a genuine return. Controlled-clock tests cover these boundaries; they
are not device lifecycle evidence.

**Interruption leases (D-01/D-02):** permission prompts and pickers are explicit
`ObserverInterruptionLease`s owned by the same controller, never flags in screens.
`locationServiceProvider` passes `permissionPromptChanged` as
`DeviceLocationService.onPermissionPromptChanged`, so the real OS prompt opens a
lease immediately before the permission future and closes it in `finally`; an
unbalanced close is ignored. `showObserverPickerSheet` wraps the shell's date picker
and both location-picker entry points (top-bar place and the recovery action); it
releases its lease in `finally` and again when the sheet content is disposed, so a
route torn down without completing cannot leak an exemption. `holdInterruption`
releases on completion, null cancellation and synchronous or asynchronous errors.
An away interval is interrupted if a lease was open when it began, opened during it
or is still open at `resumed`, so a prompt answered just before Flutter reports the
return still counts; such a return keeps the shared selection however long it lasted
and never starts a fix. Leases nest (an options sheet or prompt inside the location
sheet) and the exemption ends with the last release. Releasing twice is harmless,
disposing the owner releases every lease, and the next uninterrupted five-minute
absence resets exactly once. `hasActiveInterruption` lets later reminder flows defer
instead of interrupting an open prompt or picker. The add-location search is a
navigated screen, not a lease: its route can outlive any awaited future, so leasing
it could leave a stuck exemption; a genuine return while it is open resets the
shared selection without changing that screen.

**GPS-off reminder (2026-11-02, D-04 to D-06):** one policy,
`GpsReminderController` (`gpsReminderProvider`), decides when the shared GPS-off
dialog may appear. Only a `LocationServicesDisabledFailure` from the shared
acquisition arms it; permission denial, timeout, unrelated location failure and
zone or weather outages never do, so GPS-off advice is never shown for another
cause. There is one armed reminder and one due instant, never a queue. Before every
prompt the controller checks location services again
(`locationServicesEnabledProvider`); if they are on, the reminder is disarmed and
only a new disabled-services failure arms another. A failed check is not a
confirmation and shows nothing. The dialog appears only in the foreground, with an
attached host that can present (no route, sheet, Terms screen or other dialog above
it) and no open interruption lease (`hasActiveInterruption`: permission prompt or
picker). Otherwise it is deferred and rechecked when the host's route becomes
current again, the acquisition changes, Astr returns, or after
`kGpsReminderDeferRetry` while still open; it never interrupts the open
interaction. **Understood** and a dismissal (barrier, Escape, back) both move the
due instant `kGpsReminderInterval` (ten minutes) ahead: 9:59.999 shows nothing and
10:00 may show one if services are still off. Dismissal is not Ignore and changes no
stored preference. **Ignore** sets a durable suppression. Nothing runs in the
background and no notification is scheduled: leaving Astr cancels the timer and any
check in flight (its late result is dropped), and on return an overdue reminder is
evaluated once, so many missed periods produce one dialog. An open dialog survives a
brief absence and its answer still counts; a detached or disposed host never shows
one, and its late result is dropped.

The durable choice is `GpsReminderSuppression` under the owned key
`gps_reminder_v1` (`StoredGpsReminder` on GetStorage): `version`, `ignored` and
`changedAt`. The compatibility reader accepts this or a later version whose
`ignored` is a boolean; anything malformed is unreadable and left in place, never
deleted or reinterpreted. Reads and writes wait for the storage box to load, so an
early read cannot miss a stored Ignore. Only `explicitCurrentAttempt()` clears it,
by writing `ignored: false`, never by deleting the key. `AstrContextNotifier` issues
that command at the start of an attempt whose origin is `explicitCurrent` (the
recovery dialog's **Try again**, Home pull-to-refresh, resetting after deleting
the selected place, and the location sheet’s **Current Location** row when it
requests a fix). Automatic opens, resumes and genuine-return resets never do. A choice made before the stored value has loaded wins over it. If a write
fails, the choice still holds in memory for the session and `persistenceLimited`
reports that restart durability is not certified; an unreadable store is a
limitation, not a stored choice. Saved locations and last-location metadata are
never touched. Controlled-clock tests cover these rules
(`test/features/context/gps_reminder_test.dart`); they are not device evidence.

**Location sheet and place-recovery dialog (quick 261107-vnt-06, UAT G-10-8 and G-10-7).**
The location sheet (`LocationSheet`) puts **Current Location** above the saved
places. It shows device coordinates when available, **Finding your location…**
during acquisition, and **Location Unavailable** without a device fix. Tapping
an active device row closes the sheet. Otherwise, tapping requests a fresh fix
and closes the sheet on success. A failed sheet attempt keeps the sheet open for
retry and preserves an already resolved selection and its observing time. The list marks
the selected place with the tone edge and wash (when the active place is that saved
place and not a current fix; no Selected pill), shows a Pinned pill (and no Stale pill: staleness
is a debug and report notion, not user-facing), opens place options on long press, and shows
loading, empty or unavailable as plain statuses. The footer holds two buttons of
identical size and full width: filled **Enter location manually** (closes the
sheet and opens the add-location route), then glass **Choose last known Location**,
present only when a stored last-known fix exists (uses it with its original
recorded time and closes the sheet). A one-line caption above the pair names that
place and its recorded age. `recordedLocationAge` reads `Recorded just now` under
one minute, then `Recorded N minute(s)/hour(s)/day(s) ago` with singular for one
(`1 minute`, `1 hour`, `1 day`), `Age unknown` for no time, and its existing
wording for an instant in the future.

When the acquisition phase becomes fallback choice required, `LocationRecoveryHost`
(mounted once in the navigation shell, beside `GpsRecoveryHost`) opens the shared
`AstrDialog` through `showAstrDialogResult` with `stackActions` true and
`dismissible` false. Title and body come from `locationRecoveryTitle` and
`locationRecoveryDetail` for the failure, or **Choose a location to see your sky.**
with no body when there is none. Actions: glass **Try again** above filled
**Choose location**, both full width and f8 apart. It is a required decision: the
barrier, Escape and back do nothing. **Try again** makes an explicit
current-location attempt (`refreshLocation(origin: explicitCurrent)`) and closes
the dialog; if the attempt ends in fallback choice again the dialog opens again.
**Choose location** opens the location sheet through `showObserverPickerSheet`;
closing the sheet without a choice returns to the dialog. **Enter location manually**
opens Add Location above the navigation shell so recovery dialogs wait while the
form is open. Going back without choosing a place resumes recovery if a place is
still required. Both recovery hosts wait behind screens pushed inside a tab
and behind routes covering the navigation shell. The place-recovery host shares
the dialog queue with the
GPS-off reminder, so only one is open and the reminder waits (the shell does not
count as current under a dialog). The shell no longer draws inline status text for
this state, so nothing overlaps the Home cards. An explicit current-location
attempt can start from Home pull-to-refresh on a device or last-known selection,
this dialog's **Try again**, the reset after deleting the selected place, or the
location sheet's **Current Location** row when it requests a fresh fix.

Copy superseded for these surfaces by the owner's UAT words: the Phase 10 copy-table
rows **Use last-known location** (now **Choose last known Location**) and
**Use current location** (now **Current Location** in the sheet and **Try again**
in the recovery dialog). The sheet's former row **Add location manually** is now
the footer's **Enter location manually**.
Failure titles and details are unchanged.

One app-wide observer selection serves Home, Forecast and object detail. A resolved selection contains coordinates, elevation with provenance, IANA timezone, selection origin, current-time/manual-time mode, selected UTC instant, civil observing date and the corresponding UTC observing interval. Preserve instants as instants; never reconstruct date fields to pretend a timezone conversion occurred. Night interval calculation uses the science specification, including no-darkness and polar cases.

Use a monotonically increasing selection generation. Every location/date change increments it. A request carries its generation and full scientific input key. Only a matching generation may update the visible state. Cancellation is best effort; generation checks remain mandatory after completion. A late geolocation response cannot replace an explicit manual/fallback selection.

Acquisition states: unresolved, acquiring, resolved, fallback-choice-required. An OS permission prompt suspends the acquisition timeout; actual acquisition has a ten-second budget. Permission denial immediately offers fallback. Display cached content only with its real place and fetch time. A stored fix remains last-known until selected; never label it current. Current-time mode advances with the clock, while manual selections stay shared until a genuine open/return resets them (see the Phase 10 genuine-return contract above). Permission dialogs, pickers and brief system interruptions must not trigger that reset; never treat every inactive-to-resumed transition as a return.

## Startup and readiness — Phase 10 (D-12–D-15)

Startup reflects real work only. Nothing timed and no animation loop decides when Astr is usable. The startup route then plays a short fixed brand sequence before Home (below); that minimum is the owner's decision of 2026-11-07 and supersedes the earlier line that the app exits as soon as it is usable. The sequence never waits for sky data, weather, zones or the smart-launch warm-up, and a failure never exits.

**Bootstrap (before the app shell).** `lib/main.dart` registers the bundled Inter licence, silences `debugPrint` in release builds, then hands the remaining pre-`runApp` work to `AppBootstrap` (`lib/app/bootstrap.dart`):

| Step | Kind | Why |
| --- | --- | --- |
| `tz.initializeTimeZones` | required | Observer time zones and the observing night need the database. |
| `EasyLocalization.ensureInitialized` | required | `MyApp` reads the localization delegates. |
| `initHive` (prefs, settings, locations, weather and zone caches) | required | Terms, Red Mode, saved places and the caches read these boxes. |
| `initializeBackgroundSync` | optional | Only retires WorkManager work from earlier versions; it schedules nothing. |
| `setPreferredOrientations` | optional | Portrait lock; the app still works without it. |
| `initializePlatformSpecific` | optional | Android high refresh rate; already best effort. |

Required steps run in order. The first one that throws stops startup; `BootstrapHost` then draws the shared `AstrStartup` with **Astr couldn’t start. Try again.** and **Retry**. Retry reruns that step and the ones after it, never a finished step and never an optional one, and shows **Preparing Astr** with the star while it runs. Optional steps start once with the first attempt and are not awaited: a failure is logged and kept in `BootstrapState.optionalFailures`, and a step that never finishes cannot keep startup busy. The recovery surface needs no storage, localization or provider scope, only the bundled icon and fonts. It cannot read the stored Red Mode preference, because that lives in the storage that failed.

The first attempt runs behind the static native launch screen, as this work always has, so a successful bootstrap draws no startup frame of its own: the first Flutter frame is the app, whose router opens the startup route (see Routing). The native launch screen is static, claims no progress and is a plain deep space ground with no mark; the logo first appears in the Flutter startup. Microsoft Clarity wraps the same app subtree as before; the bootstrap recovery surface is drawn outside it. A step that hangs without throwing still leaves the native launch screen in place; no timeout is invented for it. Tests: `test/app/bootstrap_test.dart` (no device, network or timer).

**Readiness (inside the app).** `InitializationNotifier` (`lib/features/splash/presentation/providers/initialization_provider.dart`) publishes a `StartupState`: the one stage really running, `usable`, `failed` and optional `limitations`. It starts once, when the router first listens, never from an animation callback. It begins loading the bundled JPL kernel through the shared `observingEphemerisProvider`, the one typed observing provider that every astronomy caller also reads (as `qualifiedObservingEphemerisProvider`, the same provider), so the ephemeris deduplicates its own load and astronomy reuses it. It also follows `observerAcquisitionProvider`. The stage is **Loading sky data** while the kernel loads, then **Finding your location** while the shared observer acquires; concurrent work names one stage, never a timed carousel. Startup is usable as soon as the acquisition is terminal: resolved, or fallback-choice-required. It does not wait for sky data, weather, zones or the smart-launch zone warm-up, which is kept alive but never awaited. A kernel failure becomes `StartupLimitation.skyData`; the astronomy sections explain their own unavailability. The OS permission prompt adds no startup timeout: the device service already starts its ten-second budget after the prompt, and startup only waits for the acquisition's outcome. `usable` latches, so later refreshes and returns never send the app back to startup. No in-app step is critical; `failed` comes only from required bootstrap work, and the bootstrap host and the startup route draw the same `SplashScreen`.

**The startup sequence.** The startup route draws `SplashScreen`, which draws `AstrStartup` with `ready` equal to `usable` and an `onFinished` that calls `StartupIntroNotifier.finish()`. `StartupIntroNotifier` (`lib/features/splash/presentation/providers/startup_intro_provider.dart`) is a kept-alive session flag that starts false, is set once when the exit fade ends and is never reset, so a later redirect, rebuild or return never replays the sequence. The sequence is the logo fade-in, the dip and spring with a pulsing ring, the wordmark and, after 1450 ms, the finished brand held with the star and the real status until the app is ready; the exit is a 300 ms fade of the whole screen, so the earliest exit ends about 1.75 seconds after the first frame (screen component page, Startup). An app that is usable at once still plays all of it. A failure replaces the star with the shared error status and never exits. Under reduced motion nothing animates and the exit happens on the next frame. A slow start holds the finished brand with the real status. The bootstrap host passes neither `ready` nor `onFinished`, so there the composition plays and holds as before.

**Routing.** `goRouterProvider` builds the router once. Its redirect reads the Terms and startup state when it runs, and only a change of Terms acceptance or of `usable` asks for a redirect, so stage changes, limitations and late results never rebuild the router or lose navigation. Order: unaccepted Terms go to `/tos` first (Terms need no location, so on a first-ever launch the sequence plays after Terms); otherwise, while startup is not usable or the sequence has not finished (`startupIntroProvider` is false), `/splash`; once both hold, `/splash` and `/tos` go to `/`, and every other route is left alone. A change of Terms acceptance, of `usable` or of the finished flag asks for a redirect. The shell route is a page whose transition is a 300 ms fade (the system's feedback duration, and no transition under reduced motion), so the whole startup screen fades out and Home fades in. Permission denial, disabled services, timeout and generic unavailability all open `/`, where the shell covers stale content with its manual/last-known recovery and the GPS-off host owns the services-off dialog. The launch result no longer forces the add-location screen and no longer routes at all. Tests: `test/features/splash/presentation/initialization_provider_test.dart`, `test/app/router/startup_routing_test.dart`, `test/features/splash/presentation/splash_screen_test.dart`, `test/features/splash/presentation/startup_intro_provider_test.dart`.

## Common data envelope

Each repository returns availability separately from its optional payload:

- Availability: available, partial, stale, missing coverage, confirmed absence, unavailable, corrupt.
- Provenance: provider, upstream identity/release, schema version, model version when applicable, successful fetch UTC, covered interval or spatial coverage, hash for published artifacts.
- Failure reason: offline, timeout, denied, rate limited, provider unavailable, malformed response, unsupported request or persistence failure.

A cache hit never changes the successful fetch timestamp. A failed refresh preserves valid previous data. Retention eligibility does not imply scientific validity. Repository adapters validate response type, identities, bounds and version before publishing or persisting. Deduplicate identical in-flight keys; obsolete callers cannot mutate the new context. A persistence failure can leave validated data usable in memory but must not imply successful offline retention.

### Guidance eligibility — Phase 10 (D-10, D-16–D-20)

Repository envelopes reach Home guidance through two projections. Neither replaces the envelope. Both carry its availability, reason and provenance.

- **`CurrentInput<T>`** (`lib/core/providers/observer_input_provider.dart`) tags a result with its `ObserverInputKey`. It is pending, ready or failed. A failed result lists one `InputLimit` per withholding input: the input (`weather`, `lightPollution`, and since 11-11 `astronomy` for the site's night and curves and `moonPhase`), the limitation (`unsupported`, `notCovered`, `retrievalFailed`, `corrupt`, `invalidValues`, and since 11-11 `heightRequired` and `calculationFailed`) and whether Retry can help. `settledForKey` keeps a same-key result quietly through a reload (minute tick, routine refresh, Retry). Any other key is pending in the same frame, so one selection's value never shows under another.
- **`WeatherGuidanceEligibility`** (`weather_provider.dart`) decides whether weather supports guidance for the requested hours. The decision comes only from these inputs:
  - **Supported window.** Each requested instant must lie in the retained window (today ±2 local days). A time outside it is `unsupported` with no Retry, even if hours are present. Missing coverage, confirmed absence and an unsupported request are also `unsupported`.
  - **Data.** No payload: a corrupt envelope is `corrupt` (Retry). Any other failure is `retrievalFailed`, with Retry unless the reason is `denied`.
  - **Coverage.** Every requested hour must be present in the payload, using the forecast's own hour marks; otherwise `notCovered` (Retry).
  - **Values.** Cloud and humidity must be in 0–100, temperature finite and wind finite and non-negative; otherwise `invalidValues`.
  - **Age.** No scientific usability limit on weather age is established (10-RESEARCH, open question 1). `WeatherGuidanceEligibility.agePolicy` is `unresolved`, so elapsed age withholds nothing. The 30-minute cadence only sets `refreshDue`, which is maintenance and is never shown. A covered, valid hour stays usable through a stale, failed, backing-off or unpersisted refresh, with the reason preserved.
- **Zone.** `VisibilityState.guidanceFor(place)` gives the zone decision. A state settled for another place is pending, never used. A valid measurement with available, partial or compatible stale availability is usable. An absent cell inside the release's coverage arrives as an implicit Zone 1 payload (`implicit` true, `rUpperBound` from the release's profile, see Zone failure semantics) and is usable like any measurement. A cell outside the release's coverage is missing coverage, never Zone 1. Unsupported requests (a point that cannot be converted to a cell) are `unsupported` with no Retry. A corrupt cache is `corrupt` (Retry). A payload that is not a valid measurement is `invalidValues`. Failed lookups (timeout, offline, rate limiting, server error, malformed answer) are `retrievalFailed` (Retry unless denied); none of them yields Zone 1.

**Verdict.** `skyVerdictResultProvider` runs the sky model only when the zone and the weather for every night hour are usable, keyed by the shared site night (`skyVerdictInputKeyProvider`: the place, its IANA zone, the effective WGS84 height and its source, and the observing frame; minute ticks keep the key). Otherwise it returns no verdict and one limit per input. The limits stay local: there is no combined partial-data state. A pending zone gives a finite pending result, not a future that never completes. Polar day stays a confirmed no-night result. `skyVerdictStateProvider` is the keyed projection that Home reads.

**Home's one night (Phase 11, 11-11; D-03, D-08 to D-11, D-13).** Every Home night consumer reads one typed night on the shared site, `nightPlotResultProvider` in `night_window_provider.dart` (`observingNightForSite` on the noon-to-noon frame that `nightPlotInputKeyProvider` names, so the night is a pure function of its key and matches the top bar, Objects and Forecast: before local noon it is the night that began the previous evening, also after its sunrise; CR-01). That file sits below every other Home provider and reads only the observer, the site and the qualified boundary, so no provider can wait on its own consumers. `nightWindowProvider`, which the shared `observerSelectionProvider` awaits, is a projection of the same night: only a computed night is a night, and anything else is thrown as `ObservingNightUnavailable` with its typed `Failure`. The verdict reads the night first: an unsupported date, a verified-height requirement and a failure each withhold it with one `astronomy` limit (`unsupported` and `heightRequired` without Retry, `calculationFailed` with Retry only when the failure is recoverable), and the hero says Date not supported, Needs verified height or Night unavailable. It then reads the Moon's geocentric phase (`moonPhaseResultProvider`, its own key; a failure is a `moonPhase` limit, never a new Moon: the former `AstronomyState.initial()` zero illumination is gone) and the Sun's and Moon's whole-interval curves on the same site (`altitudeTrajectory` from the first hour's middle to the last), read at each hour's own sample with `altitudesAt`. A curve that is not computed withholds the verdict with its reason, and a missing or non-finite hourly sample is a failure: a curve is never clamped to its last point, padded or read as a Moon below the horizon. Hero Retry for a recoverable astronomy limit invalidates the shared night (and the phase) for the same key. A new place, date, zone or height is a new key and is pending in the same frame; a late night for a superseded key is never used. `astronomyProvider` no longer substitutes `AstronomyState.initial()` (a zero-illumination Moon) while the observer loads or after a failure: it waits for the observer, a failed phase is its error, and its positions come from `getPositionForSite` with unsupported or failed bodies left out; Home guidance does not read it.

**Home facts (10-09).** Each Home region follows the key of exactly the inputs its calculation reads, so a new place or date replaces only what depends on it, in the same frame, and the rest stays. The astronomy facts are in `home_facts_provider.dart` and never wait for weather or the zone. A result provider watches its key and reads the observer once per key, so a minute tick or a display-name change recomputes nothing.
- **Day events** (`dayEventSlotsStateProvider`): sunrise, sunset, moonrise and moonset, keyed by the place, its IANA zone, the effective WGS84 height and its source, and the place's local calendar date, which is the civil day `dailyEvents` searches on the shared site (the coordinate-only `calculateRiseSetTransit` is removed, 11-07). A cell shows a time or `--:--`; one info pill under the cells says why a time is missing, so a failed calculation, an unsupported date and a confirmed absence keep their own words and never read as each other (11-04).
- **Night facts** (`nightFactsStateProvider`): dark hours and dark hours with the Moon up, keyed by the shared site night (`nightPlotInputKeyProvider`), from the Sun's and Moon's whole-interval curves on the same site (`altitudeTrajectory`, since 11-11) read at each hour's own sample with the sky verdict's thresholds, on the place's local hour marks (`nightHours(..., phaseMinutes:)`). A withheld verdict no longer hides them. They need the same supported night, height and kernel as the verdict, so an unsupported date, a height requirement or a failed night withholds them too (the card reads Sky data is missing); the weather and the geocentric phase stay.
- **Moon phase** (`moonPhaseStateProvider`): geocentric, so keyed by the selected UTC hour only. A new place keeps it; a new date or hour is pending at once.
- **Zone card.** `VisibilityMiniCard` reads `VisibilityState.guidanceFor(place)`: another place's state is loading, a compatible stale value is shown as data with no routine age notice, and an invalid measurement is unavailable.
- **Open sheets and graphs.** The Atmospherics sheet reads the same keys while it is open: the observing night, the day events, the hour's weather (`weatherInputStateProvider`), the place's weather hours (`weatherHoursStateProvider`, keyed by place only), the Prime View (`primeViewStateProvider`, since 11-11 keyed like the graph's night by `nightPlotInputKeyProvider` and computed from Home's one qualified night, the Moon's whole-night geometric curve `nightPlotMoonResultProvider` checked to span exactly that night, the geocentric phase and the weather hours, each checked to belong to its key; an unsupported date, a height requirement or a failed night, curve or phase is a typed failure and never a moonless or clear window; the coordinate-only `NightMoon` and `observingNightResultProvider` are removed) and the darkness (`darknessStateProvider`, keyed by the shared site, its effective height and the UTC hour since 11-11; the Moon's position comes from `getPositionForSite` at the middle of the keyed hour, so a minute tick never changes the value under its key, and an unsupported date or height requirement withholds the darkness while the geocentric phase stays). Missing weather hours are a failure with the envelope's reason, never an empty forecast. Darkness needs this place's usable zone, the Moon's phase and the Moon's position; a missing Moon position is a failure, never a Moon below the horizon (the former -90 degree fallback is removed). A weather outage keeps the events, the night's curves and the darkness and is explained beside the readouts, with Retry only when it can help. No night, a failed night and a pending night stay distinct. Since Phase 11 (11-10) the sheet's graph reads its own typed night plot, keyed by the place, its IANA zone, the effective WGS84 height and its source, and the observing frame (`nightPlotInputKeyProvider`): the night from `observingNightForSite` on the keyed frame (`nightPlotStateProvider`), the Moon's geometric curve over the whole night from `altitudeTrajectory` (`nightPlotMoonStateProvider`) and the Moon's certified rises inside the night, collected from the typed Moon days of both local dates the night spans (`nightPlotMoonRisesStateProvider`). The night is the required plot, and the frame always holds a plot: without a night it keeps the empty plot (`AstrGraphEmpty`: the grid and `--:--` time slots, with the spinner while loading), never a status. One info pill under the graph says why in short words with the full meaning spoken (Loading…, No night on this date, Not supported, Needs verified height, Not available), with Retry beside it only for a recoverable failure; the hourly rows read the same night. The curve and the rises are separate layers: a pending, unsupported or indeterminate rise is left out, never estimated, so the axes, the curve, another date's certified rise and the weather stay. The same single pill names a missing curve and an uncertified rise on the night's other date (`NightRises.unsettled`), which the cells for the selected date cannot show, joined with a middle dot (owner decision, 2026-12-03). The four rise and set cells are the typed day (`dayEventSlotsStateProvider`) in the shared `AstrEventTimes`, with the conditions card's words and Retry; the coordinate-only `DayEvents` projection is removed. Graph axis labels, hourly rows and the celestial sheet's times read in the observed place's time zone (`observerTime`). When the night is known the hourly rows list the night from the sunset (the first hour at or after it) to before the sunrise; otherwise they start at the selected time. The sheet's readouts are Visibility (this place's zone, read like Home's visibility card: a Zone N badge, the sky label, MPSAS and five rating bars), Darkness, Humidity and Temp; seeing is shown, tinted, in the hourly rows. The celestial sheet reads the catalogue's keyed object events and graph described under "Object events and graph (10-11)".
- **Highlights** (`tonightHighlightsStateProvider`): keyed by the shared site night (place, IANA zone, effective height and source, observing frame) since 11-11, from Home's one qualified night, whole-night `altitudeTrajectory` curves and `getPositionForSite` magnitudes on the same site only (curves that do not share the night's samples are a failure, never padded; an unsupported date reads Date not supported and a height requirement Needs verified height, never an empty feed), so they never wait for the weather (the former `observerSelectionProvider` dependency, which reloaded the feed when the elevation arrived, is removed). A minute tick keeps the rows quietly; a new place or night is pending in the same frame, and a late reply for a superseded key is rejected. A computed empty feed and a sky that never gets dark are answers; a failed night or position is unavailable with its reason, never an empty feed.

**Forecast (10-10).** The Forecast list follows the shared place and date. Its key (`forecastInputKeyProvider`) is the place and the observing frame date (`observingFrameDate`), like every other night provider. It lists seven nights starting at the night the observer is in, so between local midnight and noon the first row is the night in progress, the previous evening's night. Each night is the evening of its civil date, sampled at 22:00 in the place's time zone (`forecastNights`, built from `observingNightInstant`). The selected date is never moved into the weather window. A new place or date is pending in the same frame, and a same-key reload is quiet (`forecastStateProvider` over `settledForKey`). Each night is a `ForecastDayState` with three facts that stand on their own, each a `CurrentInput` that keeps its source's availability, reason and provenance:
- **Weather.** The cloud cover and weather code at the sampled hour. `forecastWeatherAt` decides it with the shared `WeatherGuidanceEligibility`, from the place's whole envelope (`forecastWeatherStateProvider`, keyed by place). Only the cache's window (today ±2 local days) is supported, so no night after the day after tomorrow carries weather; such nights, and nights before the window, are `unsupported` with no Retry. A stale or failed refresh that kept a covered, valid hour stays usable. Corrupt, offline, denied, not covered and invalid values each keep their own limitation.
- **Moon.** The geocentric illuminated fraction at each night's sampled UTC instant. The phase uses the UTC-to-TAI and JPL kernel coverage for that instant. It uses neither the observer's height nor Earth rotation, so it can remain available after the rotation cutoff. Results keep the typed unsupported-date or calculation reason. A missing value supplies no illumination or rating, and each night's result is independent.
- **Rating.** The 1 to 5 rating keeps the existing `ForecastLogic` formula. It runs only when the weather, the Moon and the zone (`VisibilityState.guidanceFor`, mapped by `forecastZoneOf`) are all valid. Otherwise it is pending or has one limit per withholding input. An absent zone-table cell is implicit Zone 1 and rates normally. The rating describes its existing one-hour sample. Phase 19 owns whole-night Forecast guidance.

The list never waits for the weather: the Moon shows at once, and the weather and ratings follow. `ForecastRepository.getForecastData` returns these nights in an envelope. It is available when every night is rated, partial when a fact or rating is missing or pending, and unavailable when no night has any fact; its provenance and reason are the weather's. The former zone throw and the stale-day skip are removed. The shared nightly sky-state model replaces the one-hour sample in Phase 19.

`ForecastScreen` reads `forecastStateProvider` and uses `forecastNightInputsProvider` while a new key is pending: the new nights keep their rows and show any covered weather at their own sampled instants while the Moon and rating load, so a change of date replaces only the superseded facts. Each row's second line keeps its cloud and Moon places: the value, “Cloud loading” or “Moon loading” while pending, or `--%` when the fact is missing (“Cloud --%”, “Moon --% lit”), as the Moon card does. Beside them is the named rating with its bars, a spinner while pending, or one quiet info pill (`ForecastScreen.nightNote`) that states every withholding input in the hero's words, joined with a middle dot: “Date not supported” for a Moon date outside coverage (heard as “Moon phase not supported for this date”) and “Moon phase unavailable” for a failed calculation. It is never a status block in the row. One shared status with Retry sits above the nights only when a weather, zone or Moon phase limit is retryable, or the weather failed without one; a Moon failure is retryable only when its typed outcome is recoverable, and an unsupported date never is. Retry runs once at a time for the current key, routed to `WeatherNotifier.refresh`, `VisibilityNotifier.retry` and a new keyed Forecast calculation as needed; while it runs the shared status is the spinner alone, the rows keep their facts and pills, and a recovery replaces them quietly. Tapping a night sets the shared date and opens Home. Tests: `test/features/forecast/data/forecast_envelope_test.dart`, `test/features/forecast/presentation/forecast_screen_test.dart`.

**Date selection (quick 261103-1nr, CR-01).** The night for civil date D is the one that begins on the evening of D in the place's zone, and there is one rule for it (`observing_night_date.dart`): `observingNightInstant(D)` is D at 22:00 (`kObservingNightHour`, the hour Forecast samples), and `observingFrameOf(local)` maps a time back to its noon-to-noon frame date. The top-bar stepper, the night picker and a Forecast row all call `updateDate` with that evening instant, so each selects exactly the night it names. The top bar names the night by `observingFrameDate`, the date every night provider keys on, so before local noon in current-time mode it shows the date the night in progress began (the previous civil date). The stepper and calendar check their ±10-day range against the observing place’s current civil date. The last allowed day stays reachable. Home’s past and future notices compare observing nights in that same time zone and are shown only for manual time.

**Catalogue object detail (10-11).** `ICatalogRepository.getObjectData(id)` returns an object's identity facts in a `DataEnvelope<CelestialObject>`, with the source's provenance. `getObjectById` stays as a flattened adapter. The lookup states are separate outcomes, and none of them is a generic "not found":
- **Available.** The object, with the source and schema version.
- **Missing coverage.** The source does not list the id. The bundled seed is a starter set of a few dozen objects, so its silence says nothing about the wider catalogue; a seed miss is never confirmed absence. This is an answer, so there is no Retry.
- **Confirmed absence.** Only a source that declares a complete, authoritative lookup (`CatalogObjectSource.isComplete`) can turn a miss into absence. The shipped seed never does. No new dataset or source is adopted in this phase.
- **Unavailable.** Offline, timeout, rate limit and provider failure keep their `FailureReason` (Retry, except unsupported requests and denial). A blank id is an unsupported request.
- **Corrupt.** Unreadable data (`FormatException`) and a payload that is not the requested object or has no name. Retry is offered, and it never becomes absence.

`ObjectDetailState` keeps the envelope next to the object. Identity facts do not depend on the observer, so a usable object stays through a place or date change and through a failed reload. `ObjectDetailNotifier.loadObject` (also Retry) owns the state by request generation: an earlier answer, or one after dispose, is dropped, and a completed lookup builds a new state, never `copyWith`, so a successful retry clears the earlier error and reason. One object's request never consumes another's, because each id has its own notifier. Search, listing and Recents are unchanged. Tests: `test/features/catalog/data/repositories/catalog_repository_impl_test.dart`, `test/features/catalog/presentation/providers/object_detail_notifier_test.dart`.

**Object events and graph (10-11, events typed in 11-05).** An object's rise, set, transit and visibility graph depend on the observer, unlike its identity facts, so each follows a `CurrentInput` keyed by the object plus exactly the inputs its calculation reads. A new place or date is pending in the same frame with no value, a minute of the same key recalculates nothing, and a reply for a superseded key is rejected (`settledForKey`).
- **Events** (`objectEventsStateProvider(object)`, in `rise_set_provider.dart`). Since Phase 11 (11-05) an object's rise and set are its qualified typed day (`ObjectEvents.day`, an `AstronomyOutcome<DailyAstronomyEvents>`) on the observer's local civil date (D-01, D-02, D-05, D-06): a planet, the Sun and the Moon from `dailyEvents` at their own standard altitudes, and a stored right ascension and declination from `fixedDailyEvents` as a point source at −34′. The fixed object's former trajectory scan, which interpolated a crossing of 0° geometric altitude from a 15-minute curve, is removed. The key is the shared site (`astronomyObserverSiteProvider`): the place, its IANA zone, the effective WGS84 height and its source, and the civil date, with the object in the identity (`'<zone>|<object id>'`). The shared selection is awaited: while it is unresolved the result is pending, never an empty day.
- **Outcomes.** A certified crossing, a confirmed absence (only from a complete day), a confirmed whole day above or below the horizon and an indeterminate slot stay distinct; a certified crossing stays beside an indeterminate or absent sibling. An unsupported date, a verified-height requirement and a failure are their own outcomes, and an exception that escapes the boundary is a calculation failure without Retry. `ObjectEvents.rise`, `set` and `transit` are conveniences for the first certified crossing and a complete day's altitude peak; a null there is not an absence. An object with neither an ephemeris body nor a right ascension and declination is unsupported input (`ObjectInputUnsupported`, availability missing coverage), not a calculation outcome: it is stated plainly, claims no support and has no Retry. `canRetryCalculation` (the graph's) is false for it, for a missing object and for a night that does not exist.
- **Object detail.** The RISES and SETS cells are the shared `AstrEventTimes` (`events`) with the conditions card's cells and words (`ConditionsCard.eventCells` with the object's name, `ConditionsCard.eventsNote`): each cell is a time or `--:--`, a confirmed answer is heard ("No set today") and stated once in the pill under the cells ("Sirius doesn't set today", "Mars stays up all day"), and a missing time is named with its cause ("Set unavailable today", "Rise and set times not supported for this date", "Rise and set times need a verified observer height", "Rise and set times need a sky position"). Retry sits beside the pill only for a recoverable failure (`ObjectEvents.recoverable`) and reruns only this object's day for the same key. The place's UTC offset stays as a quiet pill under them.
- **Checked before shown (Task 2).** The site and the instant are read once before the await and the result carries the key. A computed day is shown only if it is the observer-local civil day holding the selected instant, was calculated for exactly that site (provenance), and for the kind of target asked for (a stored direction or a body) (`objectDayMismatch`); otherwise it is a calculation failure without Retry, never a time. Tests drive a changed-key race through the detail screen and the list row.
- **Retry and Loading (owner decisions, 4 December 2026).** The Retry beside an info pill is the small replay icon (`AstrBusyAction(icon:)`). Once pressed, its component draws exactly its Loading variant until the answer (event times, Moon card, sky hero, the Atmospherics graph, the visibility graph); a Status with `actionBusy` is the spinner alone. There is no separate busy look. The celestial sheet's own TRANSIT and SET are the object's typed day: each readout a time or `--:--`, one info pill under the grid ("Jupiter doesn't set today", "Transit and set not supported for this date"), and the small Retry only when recoverable.
- **List rows** say the same day in words, since a row has no pill: "Rises 21:04 · No set today · UTC+5:30", "Rises 21:04 · Set unavailable", "Stays above the horizon", "Date not supported", "Needs verified height", "Rise and set unavailable", "No sky position", "Calculating rise and set".
- **Graph** (`visibilityGraphStateProvider(objectId)`, 11-12): captures the object and the selected site, IANA zone, effective WGS84 height and source, and local observing frame. The required route checks the qualified night and the geometric trajectory over its full interval, including the exact end. Polar day, a computed empty curve, an unsupported date, a verified-height requirement and a calculation failure each have their own status. Only a recoverable required failure offers graph Retry. Same-key background work keeps the plot; a new key is pending in the first frame.
- **Graph layers.** The Moon curve (positive geometric altitude × independently calculated illumination), weather, and the Sun's and Moon's civil days join separately. The curve is omitted if a required phase sample is unavailable; it cannot stand in for moonrise. Typed civil days keep an indeterminate, absent, unsupported or failed event distinct. Only certified crossings within the plot and their respective civil days become eligible markers. The painter places each eligible moonrise at its certified instant, which can be below 0° geometric altitude. The plot, eligible markers and available weather stay visible while another layer is pending or missing. The cloud caption explains missing coverage. Plot times read in the selected place's time zone.
- **Time zone.** `locationOffsetLabelProvider` is the selected place's UTC offset on the selected date, or null while the selection is unresolved; it is never the phone's offset. Detail times, list rows and the celestial sheet use `observerClock`. `TimezoneHelper.formatOffset` wrote the sign twice west of Greenwich (`UTC--5`); it is fixed.
- **Retry** invalidates the keyed result. The limitation stays while it runs (busy action), and a recovered answer builds a fresh result, so the error clears.

Tests: `test/features/catalog/presentation/providers/object_input_state_test.dart`, `screens/object_detail_screen_test.dart`, `widgets/visibility_graph_widget_test.dart`, `widgets/object_list_item_test.dart`, `test/features/dashboard/presentation/widgets/celestial_detail_sheet_test.dart`.

**Recovery and Retry.** A recovered result is a new envelope or state, never `copyWith`, which cannot clear a reason. Weather Retry is `WeatherNotifier.refresh`, which keeps the repository's per-location deduplication and its provider-side backoff but skips a transport wait (see "Reconnect recovery" under "Updates and recovery"). Zone Retry is `VisibilityNotifier.retry`: it keeps the current limitation until the answer arrives, the zone repository shares one in-flight request per cell, and a later place still wins. `hourlyForecastProvider` derives from `weatherForecastProvider`, so all weather consumers share one request per change. A non-cache weather repository keeps its own failure reason; it is no longer reported as an unsupported request. Tests: `test/features/dashboard/presentation/providers/weather_provider_test.dart`, `sky_verdict_provider_test.dart`, `visibility_race_test.dart`.

### Air quality input (Phase 13)

Air quality is a second source beside weather. It feeds two things that stand apart: the aerosol term of the sky verdict (AOD at 550 nm) and the display of the US AQI. It is **not a `GuidanceInput`**, there is no `InputLimit` for it, and it never withholds, delays or fails the verdict. Live provider calls do not belong in routine tests: every test uses a recorded response shape or a scripted source.

- **Source and provenance.** `OpenMeteoAirQualityService` requests `hourly=us_aqi,aerosol_optical_depth` from the Open-Meteo Air Quality host directly (never through the Worker) with `domains=cams_global`, `timeformat=unixtime` and `timezone=auto`. The envelope's provider is `open-meteo-air-quality` and its model is `cams_global`. The domain is pinned because `cams_europe` returns no aerosol optical depth and `auto` mixes models per variable without naming the model, which would make provenance and grid identity ambiguous; the pin is a **proposal** pending owner confirmation (RESEARCH OQ1). The units are checked exactly: `USAQI` for the AQI and the empty string for AOD (it is dimensionless). Grid identity is the latitude and longitude the response returns, checked before any merge. Hourly marks are strictly increasing whole quarter-hours, because zones on a half-hour or 45-minute offset (India, Nepal) return marks at :30 and :45 UTC; a whole-hour rule would reject them. Each field's bounds and nulls are kept independently, an hour is dropped only when both fields are unusable, and a missing value is never zero-filled.
- **Window and storage.** The window is exactly the weather window (today plus or minus 2 local days) for the selected place and the places the weather repository retains. The cache is its own Hive box (`airQualityCache`), pruned to that window, with a bounded hour count; a corrupt, wrong-grid or other-schema entry is deleted alone and nothing else is touched.
- **Refresh and stale.** A refresh is due 3 hours after the last success and an entry is labelled stale at 12 hours. **Both are proposals pending owner confirmation** (RESEARCH A5 and OQ2), held as named constants (`refreshInterval`, `staleAfter`). Staleness is a label only: a stale hour that covers the selected hour is still used and shown with its freshness time. A failed refresh keeps the previous data. Backoff reuses the weather ladders unchanged (transport 3, 5, 8, 13, 21 seconds; provider side 2 to 32 minutes).
- **Per-hour usability.** A cached hour is used only when it covers the selected hour. A nearby hour is never borrowed, and another place's hour is never shown: a new place or hour is pending in the same frame, and a late reply for a superseded place is discarded (epoch and current-eligibility checks after every await and inside the serialised write).
- **AQI and AOD are independent.** A missing AQI affects only the badge and the AIR QUALITY readout (shown as `--` with one info pill). A missing AOD affects only the HAZE readout and the verdict's partial disclosure. Neither implies the other.
- **Keyed input.** `airQualityInputStateProvider` is a `CurrentInput<AirQualityReading>` keyed by the place and the UTC hour. Its states are pending, ready (with independent AQI and AOD), unsupported (a date or place outside the source's coverage) and recoverable failure. **Retry** (`retryAirQuality`) skips only a transport wait, never a provider-side backoff and never the 3 hour due gate, shares one in-flight request per place, and until it settles the state shows exactly its Loading variant (a `retrying` flag, since no `InputLimit` exists to carry it). An unsupported date offers no Retry (`airQualityCanRetry` is false).
- **The verdict never waits.** `skyVerdictResultProvider` watches `airQualityForecastProvider` as an `AsyncValue` and reads each night hour's AOD by the hour that contains it. Pending, failed, unsupported or partly covered air quality is simply no AOD for those hours: the verdict computes on the default 0.05, counts the defaulted dark hours (`aerosolDefaultedHours`), and is `partial` (stale weather or zone still wins). It recomputes quietly under the same key when the forecast arrives. The first fetch for a place is therefore a verdict computed on the default, and the screen says so; whether to show that note while the first fetch is still in flight is an open presentation choice for the owner. The AQI never reaches the verdict.
- **Known limits, recorded and not bridged.** The legacy Darkness readout and Prime View do not include aerosols until Phase 19 (RESEARCH OQ7); the verdict's window and Best time carry the aerosol effect. Automatic transport recovery for air quality through `InputRecoveryController` is deferred (OQ8): recovery is the explicit Retry, plus the due refresh on open, resume and the foreground tick. Column AOD overstates the aerosol above a high site and no correction is adopted. The default 0.05 is a clean-air reference and an optimistic bound for hazy places, not a typical value.

Tests: `test/features/dashboard/data/repositories/cached_air_quality_repository_test.dart`, `test/features/dashboard/presentation/providers/air_quality_provider_test.dart`, `sky_verdict_provider_test.dart`, `test/features/dashboard/domain/logic/aerosol_tracer_test.dart`. The science is in [the sky synthesis](astr_sky_synthesis.md#5-extinction-and-aerosols). Attribution for the data is in `NOTICE`.

### Catalogue identity and lookup contract (Phase 12)

Phase 12 delivered the identity, lookup, redirect, record, capability and migration contracts as code and shared fixtures behind the unchanged `ICatalogRepository`; no screen changed. The types are in `lib/features/catalog/domain/identity/` and the seed adapter is in `lib/features/catalog/data/legacy/`. The Dart tests and `scripts/catalogue_identity_check.py` read one file, `docs/data/catalogue-identity-vectors.json`, so the two languages fail together if one drifts. The repository over local, static and live paths is not built (see "Not built in Phase 12" below).

**1. Lookup states.** `ICatalogLookup` (`resolveId`, `resolveAlias`) answers with the sealed `CatalogLookup`. An outage or an incomplete scope is never a confirmed miss, and ambiguity is never an identity.

| State | Class | Meaning |
| --- | --- | --- |
| Resolved | `CatalogResolved` | Exactly one object matched. Carries the `CatalogObject`, its `Provenance` and a `ResolutionFreshness` (current, stale or partial). |
| Ambiguous | `CatalogAmbiguous` | More than one object could be meant, so none is chosen. At most 50 candidates (`CatalogueLimits.lookupCandidateCap`) with a `truncated` flag. The reason is a shared common name, a split identity, a bare number (at least two namespace choices) or an alias collision. There is no `object` getter: the person picks. |
| Not found | `CatalogNotFound` | The searched scope holds no match. It carries a `CoverageScope` (source releases, query mode, `complete`, `truncated`). It is a confirmed miss only for a complete, untruncated scope (`isConfirmedMiss`); a typo-mode scope can never be complete. |
| Unavailable | `CatalogUnavailable` | Outage, timeout, rate limit, denial or a malformed payload. It keeps its `FailureReason` and is never reported as not found. |

There is no pending state: waiting is a UI state, not a lookup result. `ICatalogLookup` does not replace `ICatalogRepository`, and free-text candidate search is not declared in it.

**2. Availability mapping.** `LegacyCatalogLookupAdapter` converts the repository's `DataEnvelope` by an exhaustive switch over `Availability` with no default arm, so a new value fails compilation. An identity the table never minted, or one with no seed slug, is answered as not found in an incomplete scope (release `bundled-seed-v1`) without asking the repository.

| Availability | Lookup result |
| --- | --- |
| available | Resolved, current. |
| partial | Resolved with `ResolutionFreshness.partial` when the envelope has a payload; unavailable (its own reason, else malformed response) when it has none. |
| stale | Resolved with `ResolutionFreshness.stale`. A payload is required: an envelope that claims data but has none is unavailable, never a miss. |
| missingCoverage | Not found in an incomplete scope. The seed is a starter set, so its silence is not absence. |
| confirmedAbsence | Not found in a complete scope (a confirmed miss). |
| unavailable | Unavailable with the envelope's reason (provider unavailable when it has none). |
| corrupt | Unavailable with `FailureReason.malformedResponse`, never absence. |

**3. Identity.** An `ObjectId` is 13 canonical Crockford Base32 characters (digits and uppercase letters without I, L, O and U): 62 random bits plus one scope bit, with a first character of 0 to 7. It is opaque (D-08) and never derived from a source key, so a source upgrade, rename or merge cannot change it. It has no integer form, because a 63-bit value does not survive a JavaScript number or a web build. `ObjectId.tryParse` is strict: lowercase text, whitespace, full-width digits, legacy slugs and bare numbers all return null.

The scope model is the owner-approved two-scope model recorded in `docs/data/catalogue-id-decisions.json` (approved 2026-12-07, `scope_model` `two-scope`, ledger of 49 lines):

| Scope | First character | Minted by |
| --- | --- | --- |
| Hosted | 0 to 3 | The hosted catalogue through `scripts/catalogue_id_ledger.py`. Never minted on a device. |
| Device | 4 to 7 | The device (`ObjectId.mintDevice`, secure random) for a live-only object the hosted catalogue does not know. When it later enters a hosted pack, a device-local `MergedInto` redirect maps it to the hosted ID. |

The ledger `docs/data/catalogue-id-ledger.jsonl` is append-only. Each line is canonical JSON (sorted keys, compact separators) and carries `prev`, the SHA-256 of the previous line's bytes, so an edited history or a re-assigned ID is detected. The kinds are `mint`, `bind`, `merge`, `split` and `retire`. The committed genesis ledger holds 34 `mint` and 15 `bind` lines and no merge, split or retire line yet. The permanent redirect table is a projection of the ledger, and the Dart legacy table is generated from it by `scripts/catalogue_id_ledger.py --emit-dart` and never hand-edited.

Namespaces (`AliasNamespace`) are `name`, `messier`, `ngc`, `ic`, `pgc`, `hip`, `gaia_dr3`, `sbdb`, `norad`, `satcat`, `legacy_seed`, `legacy_sqlite_star` and `legacy_sqlite_dso`. Wire text this app version does not recognise decodes to `unknown` and keeps its raw text, so a catalogue that adds a namespace later still loads. A key is only compared inside its own namespace. A `NamespacedAlias` carries the original text, the normalised key, the normaliser version and an optional language; text and key are at most 128 UTF-8 bytes each.

Redirects are exactly three kinds (`IdentityRedirect`): `MergedInto` (the target survives), `SplitInto` (at least two targets) and `Retired` (the source states the identity does not exist). An old identity keeps its redirect permanently: an ID is never re-assigned or removed. `IdentityRedirectResolver` follows merges with cycle detection and an 8-hop cap (8 hops are allowed, 9 fail) and returns `RedirectFinal`, `RedirectSplit`, `RedirectRetired` or `RedirectInvalid` (a cycle or a depth overrun). `RedirectingCatalogLookup` wraps any `ICatalogLookup`:
- a merged identity answers with its target;
- a split identity answers `CatalogAmbiguous` with `AmbiguityReason.splitIdentity`, never one guessed target, and needs at least two resolvable targets;
- a retired identity answers its object with status retired, a stated fact and not a miss (a redirect that retires an object whose record is not retired is unavailable);
- a cycle or an over-long chain answers `CatalogUnavailable` with a malformed response, never not found.

**4. Identity record.** `IdentityRecord` is the minimal per-device note that outlives Recents eviction (D-15). It is not a published dataset and is never written into a pack or sent in telemetry. It never stores raw search text, a location, a time or any physical or orbital data. Exactly five keys are serialised: `v` (always 1), `id`, `family`, `name` and `aliases`.

| Bound | Value |
| --- | --- |
| Display name | 64 UTF-8 bytes (bytes, not characters) |
| Aliases | At most 8, each namespace and text at most 48 bytes |
| Serialised record | 512 bytes |
| Container | 1,000 records, least recently written evicted first, never a record a saved reference points at. This is a proposal (assumption A4) for Phase 15 to confirm. |

`IdentityRecord.fromJson` never repairs: it returns null for anything but a map with exactly the five keys, a wrong type, a bad ID, an unknown family, a version other than 1, an alias list over the cap, or an alias over its bound or repeated. `tryCreate` instead drops empty, oversize and repeated aliases and keeps the first eight. A record for a device-scope ID must carry at least one provider alias (`sbdb`, `gaia_dr3`, `norad` or `satcat`) so a live-only object can be fetched again. Every read goes through the redirects (`IdentityRecordResolver.read`): current, rewritten to the survivor of a merge (the survivor's name and family win, its aliases first), split (kept; the person chooses), retired (the name stays, shown as no longer catalogued) or unreadable (a cycle, an over-long chain or a rewritten record that would be invalid; the stored record is left as it was). Eviction deletes owned payloads only and the record has no payload fields. The container that holds records belongs to Phase 15.

**5. Capabilities and provenance.** `ObjectCapabilities` states all five capabilities of an object: `position`, `riseSet`, `orbit`, `photometry` and `observingWindow` (identity is always present). Each is `CapabilitySupported` with a `ValidityLimit` (validity interval, frame, epoch or a plain note) or `CapabilityUnsupported` with a `CapabilityAbsenceReason`: `noEphemeris`, `noPosition`, `noPhotometry`, `noOrbitSolution`, `notModelledYet`, `familyUnsupported` or `sourceLacksField`. A missing capability is a construction error that holds in a release build, never an implicit false, and an unsupported object stays discoverable and says why. The seed adapter derives its capabilities from what the seed states; that is a placeholder for the per-family models of Phase 16, and it carries no legacy numeric ephemeris key.

Provenance is `SourceRecord` (D-14): namespace, upstream identifier, release, optional URL, retrieval time in UTC, the SHA-256 of the retrieved file (64 lowercase hex characters), a licence reference and an attribution reference naming the row of `docs/data/catalogue-source-matrix.json` that holds the attribution text. `SourceRecord.tryCreate` returns null rather than a record without a licence or attribution reference. `FieldPrecedence` names, per field, the sources in order of precedence; the first source holding a value wins, which says nothing about accuracy. The per-envelope `Provenance` in `lib/core/data/data_envelope.dart` is unchanged.

**6. Legacy boundary.** `LegacyIdTable.genesis` is the permanent map from every legacy identifier to one canonical ID. It holds the 33 bundled seed slugs (`legacy_seed`, including `sirius`, `andromeda`, `andromeda-galaxy` and `pluto`) and the keys of the SQLite star and deep-sky tables (`legacy_sqlite_star`, `legacy_sqlite_dso`) and HIP, Messier and NGC keys. Two legacy objects join only through a stated namespace key, never by position or name, so the constellation `andromeda` and `andromeda-galaxy` stay different objects. `assets/db/astr.db` is not relied on or changed.
- `LegacyCatalogLookupAdapter` puts the seed behind `ICatalogLookup`, and `catalogLookupProvider` exposes it. No screen consumes it yet.
- `routeObjectKey` keeps `/catalog/:objectId` accepting legacy slugs and also accepts the canonical ID of any seed-backed object by replacing it with the seed slug. Everything else passes through unchanged, so the repository's own validation still applies, and a star only the SQLite file lists (Polaris) answers missing coverage, never a confirmed absence. It goes away when the real catalogue replaces the seed (Phase 18).
- `LegacyReferenceMigrator` (through `IReferenceStore`) moves a saved reference from a legacy seed key to its canonical ID, carrying the saved date and metadata. A canonical ID stays as it is, and an identifier it cannot resolve is written back untouched, never dropped. It writes only when at least one reference changed, so a second run is a no-op.
- Inventory result: no object reference is persisted anywhere in the app today (the Hive prefs, settings, locations, weather and zone boxes, the GetStorage observer and GPS keys, and the SQLite locations table were searched), so the migrator is the boundary for the saved-objects feature that comes later. A saved reference holds an identity, the saved date and caller metadata, and never pins a payload.

**7. Fixtures.** Fixture IDs begin `1FXT` (hosted) or `4FXT` (device) and are not shipped IDs. The names come from `docs/data/catalogue-identity-vectors.json`.

| Fixture | What it is |
| --- | --- |
| M31 (Andromeda Galaxy) | OpenNGC row NGC0224 with four aliases: Messier `M 31`, NGC `NGC 224`, PGC `PGC 002557` and the name Andromeda Galaxy. A real row under the stated CC BY-SA 4.0 licence; the core is a prototype. |
| M45 (Pleiades) | OpenNGC addendum row Mel022 (M=045), a real row. |
| Eagle Nebula | Real ambiguous common name shared by OpenNGC IC4703 and NGC6611. |
| Antennae Galaxies | Real ambiguous common name shared by OpenNGC NGC4038 and NGC4039. |
| IC0011 | Merge: a recorded OpenNGC Dup of NGC0281 (Pacman Nebula). Recorded identity; no source record is committed. |
| IC0067 | Retired: an OpenNGC NonEx row, where the source states the object does not exist. Recorded identity; no source record is committed. |
| C/2025 R3 (PANSTARRS) | Recorded identity from `docs/catalogue-d0-report.md` section 2. It carries no orbital elements. |
| C/2025 R3-A and C/2025 R3-B | Synthetic fragment fixtures derived from the designation grammar; not SBDB records and carrying no orbital elements. |
| PAN-STARRS | Synthetic. Two synthetic objects share the common name `PAN-STARRS` to exercise ambiguity; there is no real comet data. |

The split targets, the 9-link merge chain, the two-node cycle, the historical M102 merge and the constellation centre point are also synthetic. Comet fixtures carry identity only; no fixture carries orbital elements.

**8. Not built in Phase 12.** The local alias index and search UI, packs and the Recents store (and the identity-record container), per-family position models (Phase 16), object-detail progressive loading, and live provider adapters. The repository over local, static and live paths is still to build (Phases 15 and 18).

Tests: `test/features/catalog/domain/identity/object_id_test.dart`, `namespaced_alias_test.dart`, `catalog_lookup_test.dart`, `identity_redirects_test.dart`, `identity_record_test.dart`, `capability_test.dart`, `source_record_test.dart`, `catalogue_limits_test.dart`; `test/features/catalog/data/legacy/legacy_id_table_test.dart`, `legacy_catalog_lookup_adapter_test.dart`, `legacy_route_id_test.dart`, `legacy_reference_migrator_test.dart`; `test/features/catalog/presentation/providers/catalog_lookup_provider_test.dart`. These are not run by this documentation change.

## Cache ownership

| Dataset | Key and version | Refresh and retention | Invalidation |
| --- | --- | --- | --- |
| Zones | Hive key `zone_<release>_<hex>` per release and H3 resolution-8 cell, holding the release id, schema version, model version, `r` and `implicit`. The older unversioned key `zone_explicit_v1_<hex>` is read only as release `legacy-unversioned`. The active and previous release ids are kept in the prefs box under `zone_active_release` and `zone_previous_release` | Immutable releases (live: `zr-20261210-legacy-1`). The active release is discovered by an unpinned lookup, which also answers the cell, on the first lookup of an app session and then at most once a day, with a 2-minute backoff after a failed discovery. Between discoveries a cached answer for the active release younger than 365 days is served without a request; other cells are fetched pinned to the active release. A new release is adopted only after a valid answer from it: the value is written first, then the pointers move, and the previous release stays readable if storage fails during adoption. After a lookup that adopts or follows a previous release, the cell's previous-release and older unversioned keys are deleted and a bounded prune removes at most 500 keys of releases that are neither active nor previous. A failed lookup falls back to the cell's value from the active, then the previous, then `legacy-unversioned` release, labelled stale and carrying its own release identity as provenance | Versioned activation; never combine fields from different releases; preserve rollback. A 409 `release_unavailable` on a pinned lookup triggers rediscovery. Clearing the cache bumps a generation, so a lookup still in flight cannot write. Saved locations and other metadata are never touched |
| Weather | Exact provider location/grid metadata, IANA timezone, hourly UTC instant, schema/provider | Selected location plus two distinct recent extras; today ±2 local days; open/resume and 30-minute foreground refresh, with dedup/backoff; a transport failure retries on a short 3 to 21 second schedule (see Updates and recovery) | Six elapsed days since last explicit visit expires extras; fourth location evicts least recent extra; local-midnight pruning; late writes check current eligibility |
| Air quality | Exact returned grid latitude and longitude, hourly UTC instant, schema, provider and model (`open-meteo-air-quality`, `cams_global`) | Selected location plus the weather repository's retained places; today ±2 local days; refresh due 3 h after success and stale label at 12 h (both proposals); open, resume and the foreground tick, with dedup and backoff | Pruned to the weather window; eviction by the weather repository's eligibility; late writes check current eligibility and an epoch; a corrupt or wrong-grid entry is deleted alone |
| Object details/orbits | Canonical identity, source solution/release, schema, validity interval | At most 40 distinct opened objects; refresh scientifically stale inputs under provider rules | Eviction deletes owned fetched and calculated payloads; reopening fetches again; aliases never create extra slots |
| Calculations | Canonical identity, input solution hashes, observer coordinates/elevation, UTC interval, algorithm/model version | Reuse only with exact input match and valid inputs; belongs to retained object or bounded current-screen computation | Observer changes invalidate visible output; object eviction invalidates writes through an ownership generation |
| Search metadata | Namespace, index release, normaliser/schema version, partition ID/hash | Bundled popular metadata plus bounded LRU on-demand portions; numerical caps measured in D0 | Atomic version replacement; failed updates retain previous usable version; detail eviction does not remove discoverability |
| Search responses | Query mode, namespace/family, normalised query, source/release, cursor | Bounded transient cache; incomplete/failing responses never become successful misses | Clear on source/index version change; stale query generations cannot overwrite current results |

Air quality has its own box (`airQualityCache`, one `openBox` line in `initHive`) and its own repository, but no ledger of its own: its eligible places are the selected place plus whatever the weather repository retains, so there is one owner of which places are kept. See "Air quality input (Phase 13)".

Saved locations and saved references are metadata, not implicit permission to pin fetched object payloads. Bundled assets and installed packs are independently owned. Background refresh never updates visit/Recents ordering. All writes check the relevant ownership generation, even if the network request began while the object/location was eligible.

## Sky Map runtime

**Implemented 2026-12-08.** The map uses the shared `AstronomyObserverSite` and current UTC for its live sky frame. Supported solar-system positions come from the qualified astronomy engine. A site change or loss clears the body layer, and requests from a previous site generation cannot repopulate it. Android and iOS provide north-referenced attitude through `astr/sky_orientation` when supported. `SkyMotion` predicts between attitude updates from gyroscope samples and gradually corrects drift. Manual pan and zoom remain available if phone pointing is unavailable. See [the screen](../lib/features/sky_map/sky_map_screen.dart) and [motion estimator](../lib/features/sky_map/sky_motion.dart).

The map owns its bundled Hipparcos viewport and supplements it at a field of view of 2° or narrower with Gaia DR3 order-6 tiles, limited to 430 rows per tile in G magnitude 11.5–15.5. The map's on-device Hive store retains up to 128 raw tile responses. A failed fetch leaves the bundled map and any usable cached tiles available. Sky Map Recents store up to 10 unique target IDs in `sky_map_recent_targets` and have their own lifecycle. The Wikipedia card fetches on expansion and retains successful summaries in memory. See [Gaia tile loading](../lib/features/sky_map/gaia_sky_tiles.dart), [map search](../lib/features/sky_map/sky_search.dart) and [the shared trivia card](../lib/features/catalog/presentation/widgets/celestial_trivia_card.dart).

Focused fixtures cover synthetic full turns and compass jumps, viewport projection and picking, asset rendering, Gaia cache reload and search history. Physical-device pointing and performance still need release acceptance. See [the fixtures](../test/features/sky_map/) and [the feature and asset overview](catalogue-spec.md#13-interactive-sky-map).

## Zone failure semantics

**Live system (since 2026-12-10).** Every zone answer comes from a versioned release in R2. The active release is `zr-20261210-legacy-1` (`ACTIVE_RELEASE` in `cloudflare/wrangler.toml`; manifest `docs/data/zones/releases/zr-20261210-legacy-1.json`), served since 2026-12-11 by the R2-only Worker 78a145a1. The previous release `legacy-unversioned` stays bundled and stored as the rollback target. The contract is `docs/data/zones/schema-2-contract.json`; the Worker imports it, and `scripts/test_zone_docs_consistency.py` fails if a field or reason code below drifts from it.

A release stores only cells in zone 2 or above. Its manifest declares coverage (H3 cell centre latitude in [-65, 75] for both releases). An absent cell **inside** coverage is a confirmed dark cell: implicit Zone 1, by owner decision of 2026-11-07 (`website/content/light-pollution.mdx`, `website/content/zone-scale.mdx`). A cell **outside** coverage is missing coverage and is never Zone 1 (D-13). Every lookup is one etag-pinned ranged read of one block, checked against the bundled CRC table before any value is returned.

**Schema-2 route** (`GET /zone/{h3}?schema=2`, optionally `&release={id}`; without `release` the active release answers). Every 200 answer carries `h3`, `release`, `schemaVersion`, `modelVersion`, `coverage`, `zone`, `implicit`, `radiance`, `r` and `sqm`.

| Case | Status | Body | App outcome |
| --- | --- | --- | --- |
| Stored cell | 200 | `coverage` `inside`, `implicit` false, `zone`, `radiance`, `r` (null for a v1 release), `sqm` = 22.0 − 2.5 log10(1 + `r`) | Available measurement |
| Absent cell inside coverage | 200 | `coverage` `inside`, `zone` 1, `implicit` true, `rUpperBound` (the profile's exclusive bound, 0.32 for `astr-nine`), null `radiance`, `r` and `sqm` | Implicit Zone 1 |
| Cell outside coverage | 200 | `coverage` `outside`, `implicit` false, null `zone`, `radiance`, `r` and `sqm` | Missing coverage, never Zone 1, no Retry. It wins over a stale cached value |
| Malformed or non-resolution-8 cell | 400 | `reason` `invalid_cell` | Unavailable (invalid response) |
| Pinned release not bundled | 409 | `reason` `release_unavailable` | The app rediscovers the active release |
| Active release not bundled | 503 | `reason` `release_unavailable` | Unavailable |
| Release without a verified etag, or without a usable coverage rule | 503 | `reason` `release_unverified` | Unavailable |
| Stored object does not match the bundled size or etag | 503 | `reason` `release_mismatch` | Unavailable |
| Block fails its CRC, or a record breaks the profile | 503 | `reason` `release_corrupt` | Unavailable (release corrupt) |
| R2 read throws | 500 | `reason` `storage_error` | Unavailable |

**Legacy route** (`GET /zone/{h3}`), kept for installed apps (D-11). It reads the active release from R2 through the same path. A stored cell answers `bortle` (the Astr zone), `ratio` (the **radiance** in nW/cm²/sr, unchanged meaning), `sqm` and `h3`. An absent cell inside coverage answers 200 with `bortle` 1, `ratio` 0, `sqm` 22.0, the `h3` and `implicit: true`. A cell outside coverage answers 404 with `reason` `outside_coverage`, which the app reads as missing coverage. The 400 and the 409, 500 and 503 errors are the same as above. An app older than the release contract also accepts the 404 whose body carries `reason: "missing_coverage"` for the requested cell as implicit Zone 1; any other 404 (an empty body, a proxy or captive-portal page, another cell) stays unavailable. With a ten-zone release active, the legacy route would project the zone as `max(1, zone − 1)`; no ten-zone release exists.

**Downloads.** `GET /download` streams the ASTR v1 object of `legacy-unversioned`, the supported offline path for installed apps, pinned to that release whatever release is active. `GET /download?schema=2&release={id}` streams that release's object, bound to its manifest; without `release` it serves the active release. Both carry the identity headers `X-Astr-Release` and `X-Astr-Sha256`, so a client can check the bytes against the manifest's `sha256`. An unknown pinned release is 409 `release_unavailable`, and a release without a verified etag is 503 `release_unverified`.

**Never Zone 1.** Transport failure, timeout, offline, DNS failure, rate limiting (429), Cloudflare's Error 1027 (the account's daily request limit, served as an error page), server errors (5xx), any 4xx other than the coverage answers above, and a malformed or mismatched answer (another cell, another release than the one pinned, a value outside the release's profile) stay unavailable with their own reason. None of them yields Zone 1: show zone unavailable and withhold any verdict requiring that input. A compatible stale value may be displayed as stale with its own release as provenance; it must not be relabelled fresh. Missing weather, Moon or catalogue data keeps its own rules and is not covered by this one.

Tests: `test/features/data_layer/services/remote_zone_service_test.dart`, `test/features/data_layer/repositories/cached_zone_repository_test.dart`, `test/features/data_layer/zone_release_tracer_test.dart` ("outside coverage never becomes an implicit zone"), `test/features/data_layer/zone_release_rehearsal_test.dart`, and the Worker's `cloudflare/worker.test.js`.

## Updates and recovery

Install into staging, verify bytes/hash/schema/coverage and available storage including temporary overhead, then atomically activate. Readers finish against one immutable version. Interrupted updates preserve the last usable version. Recover corrupt caches by isolating invalid entries and reacquiring where possible; offline failure remains explicit. Never delete saved user metadata while repairing transient data. Record migration and rollback fixtures before changing schema/API field names.

**Zone release activation and rollback.** A release becomes active only through this sequence ([the R2 release guide](cloudflare_d1_setup.md)):

1. **Verified upload.** `scripts/upload_to_r2.py` refuses a local file whose size or SHA-256 differs from the manifest, writes only `releases/<id>/zones.bin` and `releases/<id>/manifest.json`, then verifies the stored object by one HEAD (size) and one etag-pinned streamed read of the full SHA-256. Only then is the etag written into the bundle and the manifest. A release id is single-use. The upload refuses an id already uploaded, bundled with an etag, active or `legacy-unversioned`. Every write (the single PUT, the multipart completion and the manifest) sends `If-None-Match: *`, so an existing object is never replaced; an existing release is checked with `--verify-only`. `build_zone_release.py` build, resume and publish refuse an existing id before they write anything.
2. **Bundle and register.** The release's block index, CRC table and `release.json` sit in `cloudflare/releases/<id>/` and are registered in `cloudflare/releases/index.js`. The previous release stays bundled, so one deploy can return to it.
3. **Flip.** A deploy changes `ACTIVE_RELEASE` in `cloudflare/wrangler.toml`. The flip counts only after `wrangler deployments list` shows the new version at 100% and three identity probes (cells outside coverage, which read nothing from R2) name the new release.
4. **Rollback.** Set `ACTIVE_RELEASE` back to the previous release and deploy, or `wrangler rollback` to a recorded version. The forward, back and forward flips of `zr-20261210-legacy-1` were rehearsed in production on 2026-12-10, with every lookup checked against the local release files: `docs/data/zones/rehearsal.json`. Since 2026-12-11 Worker versions no longer bind the retired D1 database (`docs/data/zones/d1-retirement.json`), so `wrangler rollback` to a version from before 78a145a1 works only while that database exists.

The app needs no update for a flip. It adopts a new release on its next discovery, after a valid answer from it (see Cache ownership), and keeps the previous release readable as a stale fallback. On a rollback a pinned lookup gets 409 `release_unavailable` only if the release it pinned is no longer bundled; it then rediscovers. Saved locations and other user metadata are never touched by activation, pruning or rollback.

**Reconnect recovery (G-10-2).** A failed weather fetch or zone lookup waits before the next try, and how long depends on why it failed.

- **Transport failures** (reason `offline` or `timeout`, which includes a client or DNS failure of the zone lookup) wait only the next slot of **3, 5, 8, 13 then 21 seconds**, repeating at 21. The count restarts when the input recovers or when the failure class changes.
- **Provider-side failures** (`rateLimited`, server errors and malformed answers) keep the existing backoff of **2, 4, 8, 16 then 32 minutes**, so an outage or a rate limit is never hammered.
- **Explicit Retry** (`WeatherNotifier.refresh`, which passes `explicit: true` to the repository) skips a transport wait but never a provider-side backoff. It still shares one in-flight request per place, and the zone repository still shares one request per cell.
- **Automatic recovery.** While the app is in the foreground and the selected place has a weather or zone input that failed by transport, `InputRecoveryController` tries again at those slots. It calls the cache repository's `refreshLocation` for the weather (the repository's change stream then lets the weather providers recompute) and `VisibilityNotifier.retry` for the zone, so it shows no loading state, badge or toast and asks nothing of the user. It does not retry a provider-side failure, and it never calls `WeatherNotifier.refresh`, which sets a loading state.
- **Stops.** It stops when the input recovers, when the selected place changes (the schedule restarts for the new place) or when the app leaves the foreground. An app resume tries once at once, then continues on the schedule. It owns one timer and never overlaps two attempts.

The cadence 3, 5, 8, 13, 21 seconds is a proposal for owner review. The design system has no timing scale for retries, so Fibonacci numbers were chosen to stay with its progression; changing them changes one constant list in the code and these two documents (`website/content/offline.mdx`). Tests: `test/features/dashboard/data/repositories/cached_weather_repository_test.dart`, `test/features/data_layer/services/remote_zone_service_test.dart`, `test/features/data_layer/repositories/cached_zone_repository_test.dart`, `test/features/dashboard/presentation/providers/input_recovery_provider_test.dart`. A real network switch on a device is not covered by these tests.

**Air quality recovery (Phase 13).** Air quality reuses the weather backoff ladders, so a transport failure waits 3, 5, 8, 13 then 21 seconds and a provider-side failure 2 to 32 minutes, and an explicit Retry skips only a transport wait. `InputRecoveryController` deferred (OQ8): it does not schedule air-quality attempts, so a failed air-quality fetch recovers on the next due refresh (open, resume or the foreground tick, each cheap because of the 3 hour gate, itself a proposal) or on an explicit Retry. Whether to add automatic transport recovery for air quality is an open owner decision.

## Required acceptance scenarios

1. Rapid place A → B and date changes: A responses cannot appear under B; late fixes cannot undo manual selection.
2. Cold launch without permission, offline launch, acquisition timeout, permission prompt, picker round trip and real resume: default/reset rules stay distinct.
3. Weather first install, partial refresh, failure, timezone/DST midnight, fourth-location visit, exact six-day expiry and suspended cleanup: payload eligibility and calendar coverage stay correct.
4. Zone absent cell inside coverage (implicit Zone 1, from the 200 and the older 404 answer) versus a cell outside coverage, timeout, offline, rate limiting, server error, other 404, malformed response, corrupt cache and old dataset: only the absent cell inside coverage yields Zone 1; outside coverage is missing coverage; every failure keeps its own reason and no fabricated pristine verdict. Tests: `test/features/data_layer/services/remote_zone_service_test.dart`, `test/features/data_layer/repositories/cached_zone_repository_test.dart`, `test/features/data_layer/zone_release_tracer_test.dart`.
5. Forty-one distinct object opens, alias reopens, eviction while fetch is in flight, restart and stale orbit: exactly the agreed Recents retention (cap 40, the 41st open evicts the oldest owned payloads), no invalid predictions.
6. Index/pack interrupted update, hash mismatch, incompatible schema, no disk space and rollback: old valid data remains usable. For zone releases: `test/features/data_layer/zone_release_rehearsal_test.dart` (interrupted prune, prefs failure, corrupt object served from the stale release with its own provenance, rollback answered by one pinned 409, saved metadata kept), `scripts/test_zone_release_rehearsal.py` (interrupted upload, size or hash mismatch, etag mismatch, failed verification or probe and budget overrun all stop without a flip or roll back), and the production rehearsal record `docs/data/zones/rehearsal.json`.
7. Scientific calculations with stale/missing weather or unsupported orbital dates: availability is explicit; no mock or assumed inputs produce confident guidance.

Implement these tests against repository boundaries and controllable clocks/network fixtures. Live provider calls do not belong in routine unit tests. R2/R3 acceptance requires the implemented fixtures to pass; this contract alone does not close R.

## B6/D2 observer and time conventions — 2026-10-11

Historical, 2026-10-11: at that date the experimental ephemeris layer was not yet the active app backend. It has been active since 2026-10-12, and the Phase 11 sections below define the current boundary. Inputs to the SPK reader are explicit TDB seconds from J2000, with geometric J2000 outputs. UTC conversion requires a sourced offset valid for the requested instant; no implicit extension beyond verified validity. Earth rotation additionally requires its own UT1/Earth-orientation policy; UTC, TT, TDB and UT1 are not interchangeable.

Weather-grid elevation is above mean sea level. Geodetic-to-body-fixed calculation requires ellipsoidal height and an explicit reference ellipsoid. Until a verified datum/geoid transformation or correctly identified height source exists, do not silently use the weather height for topocentric calculations. Body-fixed coordinates must be transformed with the chosen Earth-orientation model before combination with inertial vectors.

Reception light-time correction is a distinct operation from stellar aberration, deflection and refraction. Record applied corrections and frames; do not label a partial correction as a complete apparent position. Exact target identities remain mandatory: a planet-system barycentre is not that planet's centre. Kernel combination must explicitly own conflicting target segments and compute intersected coverage, including retarded emission instants.

See [the replacement investigation](astronomy-replacement.md) and [the observer-layer checkpoint](data/observer-layer-checkpoint.json).

### Phase 11 daily events

`IQualifiedObservingEphemeris.dailyEvents` takes the selected instant and an `AstronomyObserverSite` with coordinates, the IANA zone and optional source-verified WGS84 height. The adapter can assume 0 m on WGS84 for a ground site within the qualified height policy. Its provenance records the assumption or verified height, the target identity, the ephemeris and the frame and time inputs. The weather grid's mean-sea-level height still requires a verified datum conversion.

The service builds a half-open day from successive midnights in the observer's zone. It checks the UTC–TAI range (1972-01-01 to 2027-07-01 UTC), the separate UTC-as-UT1 range (2000-01-01 to 2027-02-27 UTC), and the DE442s reception and emission chains. The date ranges have exclusive upper bounds. If coverage ends during the day, the search stops before the cutoff. If the search cannot start on any eligible part of the day, the service returns a typed unsupported date or a calculation failure, according to the cause.

A computed result retains every independently certified crossing in UTC order. Each rise and set slot can carry crossings, confirmed absence or indeterminacy with a cause. A partial search may return a sunrise and leave sunset indeterminate. The result also carries a day-level limitation when the search could certify both slots but left part of the day unresolved. Confirmation of absence or a whole-day horizon state requires a complete civil day under both the coverage and crossing checks. The optional peak is a refined daily geometric altitude maximum.

Since 11-07 there is one typed observing interface and one provider. `IQualifiedObservingEphemeris` holds `init` and the six site-qualified operations, and `IObservingEphemeris` is its stable alias. `observingEphemerisProvider` and `qualifiedObservingEphemerisProvider` are the same provider object over `jplObservingEphemerisProvider`, so startup and every feature caller read one JPL adapter and one kernel load, and overriding either name overrides both. The coordinate-only methods (`calculateRiseSetTransit`, `calculateAltitudeTrajectory`, `calculateFixedObjectTrajectory`, `calculateMoonTrajectory`, `getMoonPhase`, `getObservingNight`, `observingNightFor`) and their compatibility projections are removed; a boundary test fails if any of them returns. A recoverable load failure drops the failed memoized attempt for the next request. Date limits and the height requirement travel as their own outcomes so feature callers can preserve independently valid content. [Position qualification](data/astronomy-phase-11-qualification.json) and [event qualification](data/astronomy-phase-11-event-qualification.json).

### Phase 11 position and Moon phase

`astronomyObserverSiteProvider` projects the resolved place, its IANA zone and any source-verified WGS84 ellipsoidal height. It reads the observer before the night or weather can finish. Heights are resolved against the exact coordinates, and the current weather-grid and device inputs supply no verified ellipsoidal height. For a qualified ground site the engine computes with an assumed 0 m on WGS84 and records that assumption in each result. The assumption is never stored as a measurement. Callers capture the site and use `JplOperationCoverage.effectiveHeight` with `ObserverInputKey.fromAstronomySite` before awaiting the result. Changing the height or its source invalidates a previous topocentric result at the same coordinates. A geocentric phase key stays tied to its UTC time.

`qualifiedAstroEngineProvider` exposes the site-aware `getPositionForSite` and `getDeepSkyPositionForSite` methods on the same JPL engine as `astroEngineProvider`. Geometric altitude and azimuth use the same WGS84 frame, UTC-as-UT1 policy and provenance as daily events. The qualified height domain is −600 m to 10,000 m, and a site outside the unknown ground-height assumption needs a verified height. The position result keeps its actual target identity, including the Mars through Pluto system barycentres. The coordinate-only compatibility methods use the qualified ground-site policy, while callers that have access to the shared observer can supply the complete site.

`getMoonPhaseInfo` uses verified UTC to derive TT and TDB, and checks Earth reception and the Moon and Sun emission segments. Its illumination and elongation are geocentric. It can return a phase after the UTC-as-UT1 support ends and needs no site height or Earth rotation. The position and phase APIs keep the `Either<Failure, T>` contract. The failure distinguishes an unsupported date and its coverage limit, a required height, invalid input, a failed kernel load, and a failed calculation. Only a recoverable failure may offer Retry.

### Phase 11 observing night and fixed directions

`observingNightForSite` qualifies both local-noon endpoints and the entire interval on the shared site. `observingNightAtSite` checks the previous frame first before local noon. If its night is still in progress, the service can return it without calculating the coming frame. After the previous night ends, it checks the coming frame separately. Coverage cutoffs in a required frame return a typed unsupported date. An unresolved solar crossing returns a calculation failure. A computed `NoNight` requires the Sun to stay above the standard horizon throughout the eligible frame. Polar night uses the frame endpoints and flags the absent crossings.

`fixedDailyEvents` accepts stored J2000 right ascension and declination in degrees. It applies the same event certification and whole-day rules to the standard −34′ threshold. The fixed direction uses aberration and Earth reception geometry, with no moving target emission, proper motion or parallax. Inputs need finite right ascension from 0° to 360° and declination from −90° to 90°. Callers without a supported stored direction cannot request that operation.

### Phase 11 trajectories and kernel retry

`altitudeTrajectory` and `fixedTrajectory` return an `AstronomyTrajectory`: geometric altitude every 15 minutes from the requested start, with the last sample exactly at the requested end. They use the same site, height policy, UTC-as-UT1 Earth rotation and provenance as daily events. A curve is a whole-interval claim. Both endpoints must lie inside the UTC–TAI and Earth-rotation ranges, and the target's reception and emission chains must cover the interval, or the result is a typed unsupported date with its limit. The adapter does not shorten or partly fill a curve, and it rejects an unsupported interval before sampling. One sample that throws or is not finite fails the curve as a calculation failure with its cause, and Retry is not offered. A reversed interval, an invalid site or an invalid stored direction is invalid input.

Daily rise and set markers are separate from the curve. A curve that crosses a coverage limit cannot remove crossings that `dailyEvents` certified on the supported part of the day. A curve failure for one body does not affect another body or a computed polar `NoNight` on the same service.

Every curve caller reads these typed curves (11-07 removed the coordinate-only curve projections). The object graph's moon value is computed by `VisibilityServiceImpl.moonCurve` from the typed Moon curve on the shared site times the geocentric illuminated fraction from `getMoonPhaseInfo` while the Moon is up, and 0 below; the layer is returned as its own typed outcome (`AstronomyOutcome<List<GraphPoint>>`): a curve that is not computed keeps its kind, and any sample without a valid phase, or a curve that does not match the site and interval, is a non-recoverable failure. It is never an empty curve, so it never reads as no Moon interference, and it is never estimated. An unsupported or failed Moon layer keeps its own outcome and never removes the Object's required curve: the graph names it in one info pill under the axis (with each night date whose moonrise is unknown), offers Retry beside it only for a recoverable curve failure, and draws no best-viewing windows without the curve (WR-01).

Concurrent callers share one kernel load. If that attempt fails recoverably, only that memoised attempt is cleared, so the next same-key Retry makes one new load. A malformed or unsupported kernel is a non-recoverable failure that stays memoised and is not re-read for each request. An unsupported date, an invalid input and a required height are returned before any load, so Retry cannot change them.

### Phase 11 operation limits

These are the limits the typed boundary applies. The Planets and the sky page publishes the same limits. Each was checked on 2026-12-04 against the reproduced references and the typed calls ([acceptance record](astronomy-replacement.md#phase-11-acceptance-record--2026-12-04)). Upper bounds are excluded.

| Operation | UTC range | Height | Outcome outside the domain |
| --- | --- | --- | --- |
| `getPositionForSite`, `getDeepSkyPositionForSite` | 2000-01-01 to 2027-02-27 (`JplOperationCoverage.rotationEndUtc`), plus DE442s reception and emission | Verified WGS84 from −600 to 10,000 m, or the recorded 0 m ground-site assumption | Unsupported date with its limit, or height required |
| `dailyEvents`, `fixedDailyEvents` | as above, over the observer's half-open civil day; a cutoff inside the day keeps the crossings certified before it | as above | Unsupported date when no eligible part remains; indeterminate slots stay indeterminate |
| `observingNightForSite`, `observingNightAtSite`, `altitudeTrajectory`, `fixedTrajectory` | as above, for the whole frame or interval | as above | Unsupported date; the night or curve is never shortened |
| `getMoonPhaseInfo` (geocentric) | 1972-01-01 to 2027-07-01 (`LeapSeconds.verifiedUntil`), plus DE442s | Not used | Unsupported date |

Agreement with the CSPICE references is model comparison on the same DE442s, not observational validation. The largest differences against their limits are 8.84″ of 20″ for positions at a verified height, 9.99″ of 25″ with the 0 m assumption, and 0.52 s of 30 s for event times under the same policy. The Earth-rotation end, 27 February 2027, is a real product limit: from that date the topocentric operations above are unsupported until a newer Earth-orientation qualification ships. No source of verified ellipsoidal height exists yet, so a site outside the fallback domain reads as needing verified height.
