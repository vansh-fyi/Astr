import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design/astr_feedback.dart';
import '../../../core/design/astr_forecast.dart';
import '../../../core/design/astr_screen.dart';
import '../../../core/design/astr_spacing.dart';
import '../../../core/engine/models/sky_state.dart';
import '../../../core/providers/observer_input_provider.dart';
import '../../context/domain/entities/geo_location.dart';
import '../../context/domain/entities/observer_timezone.dart';
import '../../context/presentation/providers/astr_context_provider.dart';
import '../../dashboard/domain/logic/sky_verdict.dart';
import '../../dashboard/presentation/providers/home_facts_provider.dart';
import '../../dashboard/presentation/providers/night_window_provider.dart' show nightPlotResultFamily;
import '../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../dashboard/presentation/providers/visibility_provider.dart';
import '../../dashboard/presentation/providers/weather_provider.dart';
import '../../dashboard/presentation/widgets/home_sky_hero.dart';
import '../domain/entities/forecast_night.dart';
import 'providers/forecast_provider.dart';
import 'widgets/upcoming_events_section.dart';

/// The Forecast list: one [AstrForecastDayRow] per observing night, each a member of the night-keyed
/// state Home reads ([forecastNightRowProvider]). A row says the night's sky state and one cause in
/// Home's words (`HomeSkyHero.stateLabel`, `causeLabel`) over the bars that state fills
/// ([ForecastScreen.barsOf]), the cloud at 22:00 or `--:--`, and at most
/// one short pill that says why a value is missing (`HomeSkyHero.limitLabel`). A night with usable
/// weather is pressable and selects its night; a night without it keeps its astronomical state, is a
/// static row and can never select one. A new place or date shows that selection's rows loading in
/// the same frame. After the rows come the Upcoming events of the seven nights after the selected one
/// ([UpcomingEventsSection], owner answer OPEN-1: days first). One shared Retry appears only for a recoverable weather, zone or night limit.
class ForecastScreen extends ConsumerStatefulWidget {
  const ForecastScreen({super.key});

  /// The state words of a night with no astronomical night (the hero's existing heading).
  static const String noNightState = 'No astronomical night';

  /// The state words of [night]'s verdict, or null when the night has no state to give.
  static String? stateWords(ForecastNight night) {
    final SkyVerdict? verdict = night.sky?.verdict;
    if (verdict == null) return null;
    return !verdict.hasAstronomicalNight || verdict.state == null ? noNightState : HomeSkyHero.stateLabel(verdict.state!);
  }

  /// How many of the five bars [state] fills, best to worst: Milky Way visible fills all five and
  /// too much light none, so the bars always agree with Home's verdict.
  static int barsOf(SkyState state) => switch (state) {
        SkyState.milkyWayVisible => 5,
        SkyState.starrySkies => 4,
        SkyState.planetsVisible => 3,
        SkyState.fewStars => 2,
        SkyState.cloudy => 1,
        SkyState.tooMuchLight => 0,
      };

  /// The bars of [night], or null when its state is not a whole answer: no state, no astronomical
  /// night, or no usable weather (the state then leaves out the clouds).
  static int? nightBars(ForecastNight night) {
    final SkyVerdict? verdict = night.sky?.verdict;
    if (!night.selectable || verdict == null || !verdict.hasAstronomicalNight || verdict.state == null) return null;
    return barsOf(verdict.state!);
  }

  /// The one pill's words: the weather limit of a night with no usable weather, or, for a night with
  /// no state, every limit that withholds it once, joined by a middle dot; the load failure when
  /// none names one. Null when the row needs no pill.
  static String? noteWords(ForecastNight night) {
    if (night.loading) return null;
    if (night.failed) {
      final List<String> labels = <String>{for (final InputLimit limit in night.limits) HomeSkyHero.limitLabel(limit)}.toList();
      return labels.isEmpty ? HomeSkyHero.loadFailure : labels.join(' · ');
    }
    final InputLimit? note = night.note;
    return note == null ? null : HomeSkyHero.limitLabel(note);
  }

  @override
  ConsumerState<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends ConsumerState<ForecastScreen> {
  bool _retrying = false;

  /// One Retry at a time. Each recoverable input goes to its own owner, which keeps its
  /// deduplication and backoff; every night that was withheld is then read again.
  Future<void> _runRetry(List<ForecastNight> nights) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final Set<GuidanceInput> inputs = <GuidanceInput>{
      for (final ForecastNight night in nights)
        for (final InputLimit limit in _retryable(night)) limit.input,
    };
    final bool weatherFailed = nights.any(_weatherFailed);
    try {
      await Future.wait(<Future<void>>[
        if (weatherFailed || inputs.contains(GuidanceInput.weather)) ref.read(weatherProvider.notifier).refresh(),
        if (inputs.contains(GuidanceInput.lightPollution)) ref.read(visibilityProvider.notifier).retry(),
      ]);
      for (final ForecastNight night in nights) {
        final Set<GuidanceInput> own = <GuidanceInput>{for (final InputLimit limit in _retryable(night)) limit.input};
        if (own.isEmpty && !_weatherFailed(night)) continue;
        if (own.contains(GuidanceInput.astronomy)) ref.invalidate(nightPlotResultFamily(night.frameDate));
        if (own.contains(GuidanceInput.moonPhase)) ref.invalidate(nightMoonPhaseFamily(night.frameDate));
        ref.invalidate(skyNightStateFamily(night.frameDate));
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  /// The limits on [night] that a Retry can help: those that withhold its state, and the weather
  /// limit of a night with no usable weather.
  static List<InputLimit> _retryable(ForecastNight night) => <InputLimit>[
        if (night.failed)
          for (final InputLimit limit in night.limits)
            if (limit.retryable) limit,
        if (night.note case final InputLimit note when note.retryable) note,
      ];

  /// A weather failure no limit names (the load failure).
  static bool _weatherFailed(ForecastNight night) =>
      !night.loading && night.sky != null && night.weather.error != null && night.weather.limits.isEmpty;

  @override
  Widget build(BuildContext context) {
    final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
    final List<DateTime> frames = ref.watch(forecastNightRowsProvider);
    final List<ForecastNight> nights = <ForecastNight>[
      for (final DateTime frame in frames) ref.watch(forecastNightRowProvider(frame)),
    ];
    final bool observerLoading = ref.watch(astrContextProvider).isLoading;
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Forecast'),
        scrollHeader: true,
        body: _body(context, key, nights, observerLoading));
  }

  Widget _body(BuildContext context, ObserverInputKey? key, List<ForecastNight> nights, bool observerLoading) {
    if (key == null && observerLoading) {
      return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading forecast');
    }
    // No resolved place or time zone: nothing can be placed, so the whole forecast failed.
    if (key == null || nights.isEmpty || nights.every((ForecastNight n) => n.instant == null)) {
      return AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Forecast unavailable',
          detail: HomeSkyHero.loadFailure,
          actionLabel: 'Retry',
          actionBusy: _retrying,
          onAction: () => unawaited(_reload()));
    }
    return _list(context, key, nights);
  }

  /// Asks the keyed inputs again after a whole-forecast failure.
  Future<void> _reload() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      ref
        ..invalidate(forecastInputKeyProvider)
        ..invalidate(skyNightStateFamily);
      await ref.read(weatherProvider.notifier).refresh();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  Widget _list(BuildContext context, ObserverInputKey key, List<ForecastNight> nights) {
    final List<InputLimit> retryable = <InputLimit>[for (final ForecastNight night in nights) ..._retryable(night)];
    final bool weatherFailed = nights.any(_weatherFailed);
    final List<String> retryNotes = <String>{
      for (final InputLimit limit in retryable) HomeSkyHero.limitLabel(limit),
      if (weatherFailed) HomeSkyHero.loadFailure,
    }.toList();
    final bool retryAstronomy =
        retryable.any((InputLimit l) => l.input == GuidanceInput.astronomy || l.input == GuidanceInput.moonPhase);
    final DateTime? today = _today(key);
    return ListView(
      padding: AstrScreen.scrollPadding(context),
      children: <Widget>[
        if (retryNotes.isNotEmpty) ...<Widget>[
          AstrStatus(
            kind: retryAstronomy ? AstrStatusKind.error : AstrStatusKind.unavailable,
            title: retryNotes.first,
            detail: retryNotes.length > 1 ? retryNotes.skip(1).join('\n') : null,
            actionLabel: 'Retry',
            actionBusy: _retrying,
            onAction: () => unawaited(_runRetry(nights)),
          ),
          const SizedBox(height: AstrSpace.f8),
        ],
        for (int i = 0; i < nights.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AstrSpace.f8),
          _row(context, nights[i], today),
        ],
        // The seven nights after Home's selected night, after the day rows (OPEN-1).
        const SizedBox(height: AstrSpace.f21),
        const UpcomingEventsSection(),
      ],
    );
  }

  /// The place's local date now, or null when its time zone is unknown.
  DateTime? _today(ObserverInputKey key) {
    try {
      return observerTime(GeoLocation(latitude: key.latitude, longitude: key.longitude), ref.read(observerClockProvider)());
    } on Object {
      return null;
    }
  }

  Widget _row(BuildContext context, ForecastNight night, DateTime? today) {
    final DateTime d = night.frameDate;
    final bool isToday = today != null && today.year == d.year && today.month == d.month && today.day == d.day;
    final String title = isToday ? 'Today' : DateFormat('EEEE').format(d);
    final String date = DateFormat('d MMM').format(d);
    if (night.loading) return AstrForecastDayRow(title: title, date: date, loading: true);
    final double? cloud = night.cloud?.cloudCover;
    final DateTime? instant = night.instant;
    return AstrForecastDayRow(
      title: title,
      date: date,
      state: ForecastScreen.stateWords(night),
      bars: ForecastScreen.nightBars(night),
      cloud: cloud == null ? null : 'Cloud ${cloud.round()}%',
      note: ForecastScreen.noteWords(night),
      // A covered night selects its night and goes to Home (OPEN-7); any other is a static row.
      onPressed: night.selectable && instant != null
          ? () {
              ref.read(astrContextProvider.notifier).updateDate(instant);
              context.go('/');
            }
          : null,
    );
  }
}
