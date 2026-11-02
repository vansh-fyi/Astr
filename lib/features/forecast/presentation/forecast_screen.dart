import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design/astr_feedback.dart';
import '../../../core/design/astr_list.dart';
import '../../../core/design/astr_roles.dart';
import '../../../core/design/astr_screen.dart';
import '../../../core/design/astr_spacing.dart';
import '../../../core/design/astr_widgets.dart';
import '../../../core/providers/observer_input_provider.dart';
import '../../context/domain/entities/geo_location.dart';
import '../../context/domain/entities/observer_timezone.dart';
import '../../context/presentation/providers/astr_context_provider.dart';
import '../../dashboard/presentation/providers/visibility_provider.dart';
import '../../dashboard/presentation/providers/weather_provider.dart';
import '../../dashboard/presentation/widgets/home_sky_hero.dart';
import '../domain/entities/daily_forecast.dart';
import 'providers/forecast_provider.dart';

/// The Forecast list: the keyed nights from [forecastStateProvider] in shared
/// list rows. Each row shows the facts that are ready (cloud and Moon in its
/// second line) and its rating beside them; a fact that is still loading says
/// so, and a withheld rating names its reason locally. A new place or date
/// shows that selection's nights loading in the first frame. One local Retry
/// appears only for a recoverable weather or zone failure; a routine refresh
/// or a recovery changes the rows quietly (D-07/D-08, D-16 to D-20).
class ForecastScreen extends ConsumerStatefulWidget {
  const ForecastScreen({super.key});

  static String ratingLabel(int n) => switch (n) {
        5 => 'EXCELLENT',
        4 => 'GOOD',
        3 => 'FAIR',
        2 => 'POOR',
        _ => 'BAD'
      };

  /// A failed Moon calculation, beside the rating it withholds.
  static const String moonUnavailable = 'Moon phase unavailable';

  /// The local reasons a night's rating is withheld, in order, each once.
  static List<String> ratingNotes(ForecastDayState day) => <String>{
        for (final InputLimit limit in day.rating.limits) HomeSkyHero.limitLabel(limit),
        if (day.moon.hasError) moonUnavailable,
        if (day.rating.limits.isEmpty && !day.moon.hasError) HomeSkyHero.loadFailure,
      }.toList();

  @override
  ConsumerState<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends ConsumerState<ForecastScreen> {
  bool _retrying = false;

  /// One explicit Retry at a time, routed to each recoverable input's owner,
  /// which keeps its deduplication and backoff. The rows keep their reasons
  /// until the answer arrives; a recovery appears quietly.
  Future<void> _retry({required bool weather, required bool zone}) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await Future.wait(<Future<void>>[
        if (weather) ref.read(weatherProvider.notifier).refresh(),
        if (zone) ref.read(visibilityProvider.notifier).retry(),
      ]);
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  /// A whole-list failure (no time zone, for example): read it again.
  Future<void> _reload() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      ref.invalidate(forecastResultProvider);
      await ref.read(forecastResultProvider.future);
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CurrentInput<List<ForecastDayState>> state = ref.watch(forecastStateProvider);
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Forecast', subtitle: '7-Day Outlook'),
        body: _body(context, state));
  }

  Widget _body(BuildContext context, CurrentInput<List<ForecastDayState>> state) {
    final ObserverInputKey? key = state.key;
    final List<ForecastDayState>? days = state.value;
    if (days != null) return _list(context, key, days);
    if (state.isLoading && key != null) {
      // The new selection's nights keep their rows, every value loading.
      try {
        return _list(context, key, <ForecastDayState>[
          for (final DateTime night in forecastNights(key))
            ForecastDayState(
              night: night,
              weather: CurrentInput<ForecastWeather>.pending(key),
              moon: CurrentInput<double>.pending(key),
              rating: CurrentInput<int>.pending(key),
            ),
        ]);
      } on Object {
        // No time zone yet: nothing can be placed, so the list loads as one.
      }
    }
    if (state.isLoading) return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading forecast');
    return AstrStatus(
        kind: AstrStatusKind.error,
        title: 'Forecast unavailable',
        detail: HomeSkyHero.loadFailure,
        actionLabel: 'Retry',
        actionBusy: _retrying,
        onAction: () => unawaited(_reload()));
  }

  Widget _list(BuildContext context, ObserverInputKey? key, List<ForecastDayState> days) {
    // Retry only where it can help: a recoverable weather or zone limit, or
    // weather that failed without one. Unsupported coverage has none.
    final List<InputLimit> retryable = <InputLimit>[
      for (final ForecastDayState d in days)
        for (final InputLimit l in d.rating.limits)
          if (l.retryable) l,
    ];
    final bool weatherFailed = days.any((ForecastDayState d) => d.weather.error != null && d.weather.limits.isEmpty);
    final bool retryWeather = weatherFailed || retryable.any((InputLimit l) => l.input == GuidanceInput.weather);
    final bool retryZone = retryable.any((InputLimit l) => l.input == GuidanceInput.lightPollution);
    final List<String> retryNotes = <String>{
      for (final InputLimit l in retryable) HomeSkyHero.limitLabel(l),
      if (weatherFailed) HomeSkyHero.loadFailure,
    }.toList();
    final DateTime? today = _today(key);
    return ListView(
      padding: AstrScreen.scrollPadding(context),
      children: <Widget>[
        if (retryNotes.isNotEmpty) ...<Widget>[
          AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: retryNotes.first,
            detail: retryNotes.length > 1 ? retryNotes.skip(1).join('\n') : null,
            actionLabel: 'Retry',
            actionBusy: _retrying,
            onAction: () => unawaited(_retry(weather: retryWeather, zone: retryZone)),
          ),
          const SizedBox(height: AstrSpace.f8),
        ],
        for (int i = 0; i < days.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AstrSpace.f8),
          _row(context, days[i], today),
        ],
      ],
    );
  }

  /// The place's local date now, or null when its time zone is unknown.
  DateTime? _today(ObserverInputKey? key) {
    if (key == null) return null;
    try {
      return observerTime(GeoLocation(latitude: key.latitude, longitude: key.longitude), ref.read(observerClockProvider)());
    } on Object {
      return null;
    }
  }

  Widget _row(BuildContext context, ForecastDayState day, DateTime? today) {
    final DateTime night = day.night;
    final bool isToday =
        today != null && today.year == night.year && today.month == night.month && today.day == night.day;
    final ForecastWeather? weather = day.weather.value;
    final double? moon = day.moon.value;
    final String facts = <String>[
      DateFormat('MMM d').format(night),
      if (weather != null) 'Cloud ${weather.cloudCover.round()}%' else if (day.weather.isLoading) 'Cloud loading',
      if (moon != null)
        'Moon ${(moon * 100).round()}% lit'
      else if (day.moon.isLoading)
        'Moon loading'
      else
        'Moon unavailable',
    ].join(' · ');
    return AstrListRow(
        title: isToday ? 'Today' : DateFormat('EEEE').format(night),
        subtitle: facts,
        trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: AstrSpace.f144), child: _rating(day)),
        onPressed: () {
          ref.read(astrContextProvider.notifier).updateDate(night);
          context.go('/');
        });
  }

  Widget _rating(ForecastDayState day) {
    final int? stars = day.rating.value;
    if (stars != null) {
      return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AstrSpace.f5,
          children: <Widget>[
            Text(ForecastScreen.ratingLabel(stars), style: AstrText.labelMd.copyWith(fontWeight: FontWeight.w700)),
            SizedBox(width: AstrSpace.f144, child: AstrRatingBars(lit: stars.clamp(0, 5))),
          ]);
    }
    if (day.rating.isLoading) {
      return Semantics(label: 'Loading rating', child: const ExcludeSemantics(child: AstrSpinner()));
    }
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: AstrSpace.f2,
        children: <Widget>[
          for (final String note in ForecastScreen.ratingNotes(day))
            Text(note, textAlign: TextAlign.end, style: AstrText.labelSm),
        ]);
  }
}
