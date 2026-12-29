import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../constants/external_urls.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_graph.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/prime_view_calculator.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../utils/url_utils.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../providers/air_quality_provider.dart';
import '../providers/darkness_provider.dart';
import '../providers/home_facts_provider.dart';
import '../providers/night_window_provider.dart' show nightPlotResultFamily, selectedNightFrameProvider;
import '../providers/prime_view_provider.dart';
import '../providers/sky_verdict_provider.dart';
import '../providers/space_weather_provider.dart'
    show AuroraReading, AuroraUnavailableFailure, auroraEligibleProvider, auroraInputStateProvider, retryAurora;
import '../providers/visibility_provider.dart';
import '../providers/weather_provider.dart';
import 'air_quality_words.dart';
import 'aurora_words.dart';
import 'conditions_card.dart';
import 'conditions_graph.dart';
import 'hourly_forecast_list.dart';

/// The Atmospherics sheet: the night graph, the day's rise and set times, the
/// hour's readouts and the weather hours, on the shared sheet chrome.
///
/// Each region follows its own keyed input, the same ones Home's cards read
/// (docs/runtime-contracts.md, "Current input"), so while the sheet is open a
/// new place or date replaces only what depends on it, in the same frame, and
/// a late reply for the previous selection is never shown. The astronomy
/// never waits for weather: a weather outage keeps the events, the night's
/// Moon curve and the darkness, and explains itself beside the readouts with
/// Retry when Retry can help.
///
/// The graph's required plot is the typed observing night. The frame always
/// holds a plot: the graph on a night, or the empty plot (the grid and
/// `--:--` time slots, with the spinner while loading) when the night is
/// missing. Nothing replaces the graph with a status. Why something is
/// missing is said in one short info pill under the graph, with the full
/// meaning spoken, and one Retry beside it only for a recoverable failure. On
/// a night, the Moon's geometric curve and its certified rises are separate
/// layers: a pending, unsupported or indeterminate rise is left out and the
/// curve, the axes, the cloud and the times stay (D-04, D-07). The pill names
/// a missing curve, and an uncertified rise on the night's other date, which
/// the cells do not show. The four rise and set cells are the typed day in the
/// shared [AstrEventTimes], with Home's conditions card's words.
///
/// After the four readouts come AIR QUALITY (the hour's AQI and its category)
/// and HAZE (AOD at 550 nm and what it does to the stars), each its own cell
/// that fails alone: a missing one shows `--` with its badge, and one quiet
/// statement under the grid says why, with Retry only when a new attempt can
/// help. The statement also discloses
/// when the verdict assumed clear air for some dark hours. Neither value
/// reaches the legacy Darkness readout or Prime View (a documented limit,
/// Phase 19).
///
/// For a place where the aurora can matter (D-40) a last AURORA cell shows the
/// chance as a word and the integer Kp, never a percent. One more quiet pill
/// under the grid adds the first viewing note (daylight, cloud, the Moon, city
/// lights), or says why the space weather is missing, with Retry only when a new
/// attempt can help. The info dialog carries the fixed NOAA credit. Where the
/// aurora cannot matter nothing aurora is built, read or said, and the sheet is
/// unchanged. The aurora never reaches the verdict (D-34).
class AtmosphericsSheet extends ConsumerWidget {
  const AtmosphericsSheet({super.key, this.openLink = openUrl});

  /// Opens the credit link in the info dialog. A seam for tests; the app uses [openUrl].
  final Future<bool> Function(Uri) openLink;

  // graphs.mdx: the darkness bar maps 17 to 22 mag/arcsec².
  static const double _darkMin = 17;
  static const double _darkMax = 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<AstronomyOutcome<ObservingNight>> night = ref.watch(nightPlotStateProvider);
    final CurrentInput<AstronomyOutcome<AstronomyTrajectory>> moon = ref.watch(nightPlotMoonStateProvider);
    final CurrentInput<NightRises> rises = ref.watch(nightPlotMoonRisesStateProvider);
    final CurrentInput<PrimeViewWindow> prime = ref.watch(primeViewStateProvider);
    final CurrentInput<DayEventSlots> events = ref.watch(dayEventSlotsStateProvider);
    final CurrentInput<Weather> weather = ref.watch(weatherInputStateProvider);
    final CurrentInput<List<HourlyForecast>> hours = ref.watch(weatherHoursStateProvider);
    final CurrentInput<DarknessState> darkness = ref.watch(darknessStateProvider);
    final CurrentInput<AirQualityReading> air = ref.watch(airQualityInputStateProvider);
    final bool airResultLoading = ref.watch(airQualityInputResultProvider).isLoading;
    final bool airRetrying = ref.watch(airQualityRetryingProvider);
    // How many dark hours the verdict took on the default haze: read, never recomputed.
    final int defaultedHours = ref.watch(skyVerdictStateProvider).value?.aerosolDefaultedHours ?? 0;
    final DateTime? firstDefaulted = ref.watch(skyVerdictStateProvider).value?.firstAerosolDefaulted;
    // Whether the verdict ran on an estimated solar flux that moves the result by more than the model
    // resolves (D-36): the only words about the natural sky, joined to the statement below.
    final bool airglowEstimated = ref.watch(skyVerdictStateProvider).value?.airglowEstimated ?? false;
    // Whether the aurora row exists at all (D-40): a pure function of the place. For an ineligible place nothing
    // aurora is built, said or read; no other aurora provider is watched here.
    final bool auroraRow = ref.watch(auroraEligibleProvider);
    final CurrentInput<AuroraReading>? aurora = auroraRow ? ref.watch(auroraInputStateProvider) : null;
    void refresh() => unawaited(ref.read(weatherProvider.notifier).refresh());

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime instant) {
      if (observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    // The typed day through the conditions card's helpers, so the sheet and
    // the card show the same cells and the same note for the same key.
    final DayEventSlots? slots = events.value;
    final bool today = observer != null && observerIsToday(observer, ref.watch(observerClockProvider)());
    final bool timesRetryable = ConditionsCard.timesRetryable(slots);
    const BodyEvents failedDay =
        BodyEvents(EventCell.missing(EventGap.unavailable), EventCell.missing(EventGap.unavailable));
    BodyEvents? body(AstronomyOutcome<DailyAstronomyEvents>? outcome, String name) => outcome == null
        ? (events.isLoading ? null : failedDay)
        : ConditionsCard.eventCells(outcome, body: name, today: today, local: local);
    final BodyEvents? sun = body(slots?.sun, 'Sun');
    final BodyEvents? moonDay = body(slots?.moon, 'Moon');

    // One pill under the graph. A running Retry is the Loading variant, with
    // no second busy look: a night being retried reads as a loading night
    // (the empty plot with its spinner), and a curve being retried as a
    // pending layer (left out, and not named in the pill).
    final DateTime? selectedDate = observer == null ? null : observerCivilDate(observer);
    final GraphNote? settledNote = graphNote(night: night, curve: moon, rises: rises, selectedDate: selectedDate);
    final bool nightRetrying =
        settledNote?.retry == GraphRetry.night && ref.watch(nightPlotResultProvider).isLoading;
    final bool curveRetrying =
        settledNote?.retry == GraphRetry.curve && ref.watch(nightPlotMoonResultProvider).isLoading;
    final GraphNote? note = nightRetrying || curveRetrying
        ? graphNote(
            night: nightRetrying ? CurrentInput<AstronomyOutcome<ObservingNight>>.pending(night.key) : night,
            curve: curveRetrying ? CurrentInput<AstronomyOutcome<AstronomyTrajectory>>.pending(moon.key) : moon,
            rises: rises,
            selectedDate: selectedDate)
        : settledNote;

    // The frame always holds a plot: the graph on a night, else the empty plot.
    final NightInterval? interval = nightPlotInterval(night);
    final AstronomyOutcome<AstronomyTrajectory>? curve = moon.value;
    final Widget graph = AstrGraphFrame(
        child: interval == null
            ? AstrGraphEmpty(loading: night.isLoading || nightRetrying)
            : ConditionsGraph(
                location: observer?.location,
                startTime: interval.start,
                endTime: interval.end,
                moonRises: rises.value?.times ?? const <DateTime>[],
                moonCurve: switch (curve) {
                  AstronomyComputed<AstronomyTrajectory>(:final AstronomyTrajectory value) => <GraphPoint>[
                      for (final AstronomyAltitudeSample p in value.samples)
                        GraphPoint(time: p.utc, value: p.altitudeDegrees)
                    ],
                  _ => null,
                },
                cloudCoverData: hours.value,
                primeViewWindow: prime.value));

    // The hour's weather readouts: loading for a new key, unavailable when
    // the weather cannot support the hour. Darkness is its own input.
    final AstrDataState weatherState = weather.isLoading
        ? AstrDataState.loading
        : weather.hasValue
            ? AstrDataState.data
            : AstrDataState.unavailable;
    final Weather? w = weather.value;
    AstrReadout weatherReadout(String label, String? value, IconData icon, {String? detail, double? meter}) =>
        AstrReadout(
            label: label,
            value: value,
            detail: detail,
            icon: icon,
            meter: meter,
            state: weatherState == AstrDataState.data && value == null ? AstrDataState.unavailable : weatherState);
    final DarknessState? dark = darkness.value;
    final AstrReadout darknessReadout = darkness.isLoading
        ? const AstrReadout(label: 'DARKNESS', state: AstrDataState.loading)
        : dark == null
            ? AstrReadout(
                label: 'DARKNESS',
                state: AstrDataState.unavailable,
                detail: darkness.limits.isNotEmpty ? 'Zone unavailable' : 'Moon position unavailable')
            : AstrReadout(
                label: 'DARKNESS',
                value: dark.mpsas.toStringAsFixed(1),
                detail: dark.label,
                icon: TablerIcons.moon,
                meter: ((dark.mpsas - _darkMin) / (_darkMax - _darkMin)).clamp(0, 1));

    // The zone of this place, as Home's visibility card words it: the Astr zone
    // in a badge, the sky label, the sky brightness and the rating bars.
    final VisibilityState zone = ref.watch(visibilityProvider);
    final GeoLocation? place = observer?.location;
    final ZoneGuidance? guidance = place == null ? null : zone.guidanceFor(place);
    final AstrReadout visibilityReadout = guidance == null || guidance.pending
        ? const AstrReadout(label: 'VISIBILITY', state: AstrDataState.loading)
        : guidance.usable
            ? AstrReadout(
                label: 'VISIBILITY',
                badge: 'Zone ${zone.lightPollution.visibilityIndex}',
                value: AstrVisibilityCard.skyLabel(zone.lightPollution.visibilityIndex),
                detail: '${zone.lightPollution.mpsas.toStringAsFixed(2)} MPSAS',
                bars: AstrVisibilityCard.activeBars(zone.lightPollution.visibilityIndex))
            : const AstrReadout(label: 'VISIBILITY', state: AstrDataState.unavailable, detail: 'No zone data');

    // Air quality: its own keyed input, independent of the weather and the verdict (D-05).
    // The statement decides whether a Retry is on offer; while one runs both readouts are
    // Loading and the statement and Retry are not drawn.
    final DateTime clock = ref.watch(observerClockProvider)();
    final AirQualityStatement? said = observer == null || air.isLoading
        ? null
        : AirQualityWords.statement(air,
            location: observer.location,
            now: clock,
            defaultedDarkHours: defaultedHours,
            airglowEstimated: airglowEstimated,
            firstDefaulted: firstDefaulted,
            requestableEnd: AirQualityEligibility.requestableEnd(location: observer.location, now: clock));
    final bool airBusy = observer == null || air.isLoading || airRetrying || ((said?.canRetry ?? false) && airResultLoading);
    final AirQualityReading? aq = airBusy ? null : air.value;
    final int? aqi = aq?.usAqi;
    final double? aod = AirQualityWords.aodUsable(aq?.aod550) ? aq!.aod550 : null;
    final AstrDataState airShown = aq != null && aq.stale ? AstrDataState.stale : AstrDataState.data;
    // The standard and the unit live in the info dialog, not on the readout's face; the info
    // button's spoken name carries them so they are still heard.
    final String? valid =
        observer == null || aq == null ? null : AirQualityWords.validLabel(observer.location, aq.hourStart, observer.selectedDate);
    final DateTime? fetched = aq?.fetchedAt;
    final String? updated =
        observer == null || fetched == null ? null : AirQualityWords.updatedLabel(observer.location, fetched, clock);
    final String aboutTimes = <String>[if (valid != null) 'Valid $valid', if (updated != null) 'Updated $updated'].join(' · ');
    final AstrReadout airReadout = airBusy
        ? const AstrReadout(label: 'AIR QUALITY', state: AstrDataState.loading)
        : aqi == null
            ? AstrReadout(
                label: 'AIR QUALITY',
                state: AstrDataState.unavailable,
                placeholder: '--',
                infoLabel: 'About air quality, ${AstrAqiCategory.standard}',
                onInfo: () => unawaited(_about(
                    context, 'Air quality', '${AstrAqiCategory.standard} is a health index, shown for information only. '
                        'The sky state does not use it.', aboutTimes)))
            : AstrReadout(
                label: 'AIR QUALITY',
                value: '$aqi',
                detail: AstrAqiCategory.fromUsAqi(aqi).label,
                state: airShown,
                infoLabel: 'About air quality, ${AstrAqiCategory.standard}',
                onInfo: () => unawaited(_about(
                    context, 'Air quality', '${AstrAqiCategory.standard} is a health index, shown for information only. '
                        'The sky state does not use it.', aboutTimes)));
    final AstrReadout hazeReadout = airBusy
        ? const AstrReadout(label: 'HAZE', state: AstrDataState.loading)
        : aod == null
            ? AstrReadout(
                label: 'HAZE',
                state: AstrDataState.unavailable,
                placeholder: '--',
                infoLabel: 'About haze, aerosol optical depth',
                onInfo: () => unawaited(_about(context, 'Haze', _hazeText, aboutTimes)))
            : AstrReadout(
                label: 'HAZE',
                value: aod.toStringAsFixed(2),
                detail: AirQualityWords.hazeDetail(aod),
                state: airShown,
                infoLabel: 'About haze, aerosol optical depth',
                onInfo: () => unawaited(_about(context, 'Haze', _hazeText, aboutTimes)));

    // Aurora: its own keyed input, apart from the weather and the verdict (D-34). The state is Loading while it loads
    // or a Retry runs; a reading is the level word and the integer Kp; no reading is `--` with the info button.
    final AuroraReading? auroraReading = aurora?.value;
    final AuroraStatement? auroraSaid = aurora == null || aurora.isLoading ? null : AuroraWords.statement(aurora);
    final AstrReadout? auroraReadout = aurora == null
        ? null
        : aurora.isLoading || observer == null
            ? const AstrReadout(label: 'AURORA', state: AstrDataState.loading)
            : auroraReading != null
                ? AstrReadout(
                    label: 'AURORA',
                    value: AuroraWords.value(auroraReading),
                    detail: AuroraWords.detail(auroraReading),
                    infoLabel: 'About aurora chance',
                    onInfo: () => unawaited(_aboutAurora(
                        context,
                        AuroraWords.aboutText(auroraReading, observer.location, selectedDate: observer.selectedDate))))
                : AstrReadout(
                    label: 'AURORA',
                    state: AstrDataState.unavailable,
                    placeholder: '--',
                    infoLabel: 'About aurora chance',
                    onInfo: () => unawaited(_aboutAurora(
                        context,
                        AuroraWords.unavailableAboutText(
                            beyondCoverage: aurora.error is AuroraUnavailableFailure &&
                                (aurora.error! as AuroraUnavailableFailure).beyondCoverage))));

    return AstrSheet(
      title: 'Atmospherics',
      subtitle: 'Current viewing conditions',
      onClose: () => Navigator.pop(context),
      closeIcon: TablerIcons.x,
      trailing: <Widget>[
        AstrGlassTile(
            icon: TablerIcons.refresh,
            label: 'Refresh',
            tone: AstrTone.spaceGrey,
            size: AstrTileSize.sm,
            onPressed: refresh)
      ],
      children: <Widget>[
        Column(spacing: AstrSpace.f13, children: <Widget>[
          const AstrLegend(items: <AstrLegendItem>[
            AstrLegendItem(label: 'CLOUD COVER', kind: AstrLegendKind.cloud),
            AstrLegendItem(label: 'MOON', kind: AstrLegendKind.moon),
            AstrLegendItem(label: 'PRIME VIEW', kind: AstrLegendKind.prime),
            AstrLegendItem(label: 'NOW', kind: AstrLegendKind.now)
          ]),
          graph,
          // One plain pill under the graph for everything it is missing, with
          // Retry beside it only when a new attempt can help.
          if (note != null)
            Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AstrSpace.f13,
                runSpacing: AstrSpace.f13,
                children: <Widget>[
                  if (note.hidden)
                    // The spinner announces loading once; the words are for the eye.
                    ExcludeSemantics(child: AstrPill(note.text, quiet: true, info: true))
                  else
                    AstrPill(note.text, quiet: true, info: true, spoken: note.spoken),
                  if (note.retry case final GraphRetry retry)
                    AstrBusyAction(
                        label: 'Retry',
                        icon: TablerIcons.rotate,
                        onPressed: () => retry == GraphRetry.night ? retryNight(ref) : retryMoonCurve(ref)),
                ]),
        ]),
        AstrEventTimes(
          state: sun == null || moonDay == null ? AstrDataState.loading : AstrDataState.data,
          sunrise: sun?.rise.value,
          sunset: sun?.set.value,
          moonrise: moonDay?.rise.value,
          moonset: moonDay?.set.value,
          note: sun == null || moonDay == null ? null : ConditionsCard.timesNote(sun: sun, moon: moonDay, today: today),
          onRetry: timesRetryable ? () => ConditionsCard.retryTimes(ref) : null,
          retryBusy: timesRetryable && ref.watch(dayEventSlotsResultProvider).isLoading,
        ),
        AstrReadoutGrid(children: <Widget>[
          visibilityReadout,
          darknessReadout,
          weatherReadout('HUMIDITY', w?.humidity == null ? null : '${w!.humidity!.round()}%', TablerIcons.droplet),
          weatherReadout(
              'TEMP', w?.temperatureC == null ? null : '${w!.temperatureC!.round()}°C', TablerIcons.temperature),
          airReadout,
          hazeReadout,
          if (auroraReadout != null) auroraReadout,
        ]),
        // One statement under the grid, only when something needs saying; Retry beside it
        // only when a new attempt can help (never for an unsupported date).
        if (!airBusy && said != null)
          Wrap(
              alignment: WrapAlignment.center,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AstrSpace.f13,
              runSpacing: AstrSpace.f13,
              children: <Widget>[
                AstrPill(said.text, quiet: true, info: true),
                if (said.canRetry)
                  AstrBusyAction(
                      label: 'Retry', icon: TablerIcons.rotate, onPressed: () => unawaited(retryAirQuality(ref))),
              ]),
        // The aurora statement, in its own row below: one viewing note, or why the space weather is missing,
        // with Retry only when a new attempt can help. Never drawn while loading or for an ineligible place.
        if (auroraSaid != null)
          Wrap(
              alignment: WrapAlignment.center,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AstrSpace.f13,
              runSpacing: AstrSpace.f13,
              children: <Widget>[
                AstrPill(auroraSaid.text, quiet: true, info: true),
                if (auroraSaid.canRetry)
                  AstrBusyAction(
                      label: 'Retry', icon: TablerIcons.rotate, onPressed: () => unawaited(retryAurora(ref))),
              ]),
        if (weather.hasError)
          AstrStatus(
              kind: AstrStatusKind.unavailable,
              title: ConditionsCard.weatherProblem(weather),
              // Unsupported coverage is not a transient outage: no futile Retry.
              actionLabel: weather.retryable ? 'Retry' : null,
              onAction: weather.retryable ? refresh : null),
        if (hours.isLoading)
          const AstrStatus(kind: AstrStatusKind.loading, title: 'Reading hourly forecast')
        else if (hours.value != null)
          HourlyForecastList(
              forecasts: hours.value!,
              location: observer?.location,
              from: observer?.selectedDate,
              night: interval)
        else
          const AstrStatus(kind: AstrStatusKind.unavailable, title: 'Hourly forecast unavailable'),
      ],
    );
  }

  static const String _hazeText = 'Haze is aerosol optical depth (AOD) at 550 nm. It dims stars and scatters '
      'moonlight, and the sky state uses it. At high sites the value can read too high.';

  /// The info dialog behind a readout's info button: what the value is, when it is valid, and the
  /// data credit with a link. The standard is named here, not on the readout's face.
  Future<void> _about(BuildContext context, String title, String what, String times) async {
    final bool open = await showAstrDialog(
        context: context,
        title: title,
        message: <String>[what, if (times.isNotEmpty) times, 'Air quality data: CAMS via Open-Meteo.com.'].join('\n\n'),
        confirmLabel: 'Open Open-Meteo.com',
        cancelLabel: 'Close');
    if (!open) return;
    try {
      await openLink(Uri.parse(ExternalUrls.openMeteo));
    } on Object catch (error) {
      debugPrint('[AtmosphericsSheet] could not open the Open-Meteo site: $error');
    }
  }

  /// The info dialog behind the AURORA cell: what the chance is and its honest limits, then the fixed NOAA credit
  /// with a link to spaceweather.gov (D-25). The words never promise a sighting and never imply endorsement.
  Future<void> _aboutAurora(BuildContext context, String what) async {
    final bool open = await showAstrDialog(
        context: context,
        title: 'Aurora chance',
        message: '$what\n\n${AuroraWords.creditText}',
        confirmLabel: 'Open spaceweather.gov',
        cancelLabel: 'Close');
    if (!open) return;
    try {
      await openLink(Uri.parse(ExternalUrls.spaceWeather));
    } on Object catch (error) {
      debugPrint('[AtmosphericsSheet] could not open the spaceweather.gov site: $error');
    }
  }

  /// The one note under the graph, or null when nothing is missing. Without
  /// a night to plot it is the night's own words alone: "Loading…" while it is
  /// calculated (hidden, as the spinner announces it), "No night on this date"
  /// for polar day, "Not supported" for a date outside the supported range,
  /// "Needs verified height", or "Not available" for a failure, which offers
  /// Retry when a new attempt can help. On a night it names a missing Moon
  /// curve and an uncertified moonrise on the night's other date, which the
  /// cells for [selectedDate] cannot show; a missing rise on [selectedDate] is
  /// left to the cells. Several parts share the one pill, joined with a middle
  /// dot, and their full meanings are spoken in order.
  static GraphNote? graphNote({
    required CurrentInput<AstronomyOutcome<ObservingNight>> night,
    required CurrentInput<AstronomyOutcome<AstronomyTrajectory>> curve,
    required CurrentInput<NightRises> rises,
    required DateTime? selectedDate,
  }) {
    if (night.isLoading) return const GraphNote('Loading…', hidden: true);
    const GraphNote failed = GraphNote('Not available', spoken: 'Night not available');
    switch (night.value) {
      case AstronomyComputed<ObservingNight>(value: NoNight()):
        return const GraphNote('No night on this date',
            spoken: 'No night on this date. The Sun does not set here on this date, so there is no night');
      case AstronomyDateUnsupported<ObservingNight>():
        return const GraphNote('Not supported', spoken: 'Night not supported for this date');
      case AstronomyVerifiedHeightRequired<ObservingNight>():
        return const GraphNote('Needs verified height', spoken: 'The night needs a verified observer height');
      case AstronomyFailure<ObservingNight>(:final bool recoverable):
        return GraphNote(failed.text, spoken: failed.spoken, retry: recoverable ? GraphRetry.night : null);
      case null:
        return failed;
      case AstronomyComputed<ObservingNight>(:final ObservingNight value):
        final List<(String, String?)> parts = <(String, String?)>[];
        GraphRetry? retry;
        if (!curve.isLoading) {
          switch (curve.value) {
            case AstronomyComputed<AstronomyTrajectory>():
              break;
            case AstronomyDateUnsupported<AstronomyTrajectory>():
              parts.add(('Moon altitude not supported for this date', null));
            case AstronomyVerifiedHeightRequired<AstronomyTrajectory>():
              parts.add(('Moon altitude needs a verified observer height', null));
            case AstronomyFailure<AstronomyTrajectory>(:final bool recoverable):
              parts.add(('Moon altitude unavailable', null));
              if (recoverable) retry = GraphRetry.curve;
            case null:
              parts.add(('Moon altitude unavailable', null));
          }
        }
        final DateTime first = DateTime.utc(value.civilDate.year, value.civilDate.month, value.civilDate.day);
        for (final DateTime date in rises.value?.unsettled ?? const <DateTime>[]) {
          if (date == selectedDate) continue;
          parts.add((date == first ? 'Moonrise unavailable before midnight' : 'Moonrise unavailable after midnight', null));
        }
        if (parts.isEmpty) return null;
        return GraphNote(parts.map(((String, String?) p) => p.$1).join(' · '), retry: retry);
    }
  }

  /// One local Retry for the night: the same key's night runs again, and the
  /// Moon's curve and rises with it. A press while it reloads does nothing.
  static void retryNight(WidgetRef ref) {
    if (ref.read(nightPlotResultProvider).isLoading) return;
    // The selected night is the family member Home's reader waits on (D-21): refresh both.
    final DateTime? frame = ref.read(selectedNightFrameProvider);
    ref.invalidate(nightPlotResultProvider);
    if (frame != null) ref.invalidate(nightPlotResultFamily(frame));
  }

  /// One local Retry for the Moon's curve alone, for a recoverable failure.
  static void retryMoonCurve(WidgetRef ref) {
    if (ref.read(nightPlotMoonResultProvider).isLoading) return;
    ref.invalidate(nightPlotMoonResultProvider);
  }
}

/// Which operation the Retry beside the graph's note runs again.
enum GraphRetry { night, curve }

/// The one info pill under the Conditions graph: the short [text] shown, the
/// full meaning [spoken] when it is longer, [hidden] from assistive technology
/// when a spinner already announces it, and the [retry] it offers, if any.
class GraphNote {
  const GraphNote(this.text, {this.spoken, this.hidden = false, this.retry});

  final String text;
  final String? spoken;
  final bool hidden;
  final GraphRetry? retry;
}
