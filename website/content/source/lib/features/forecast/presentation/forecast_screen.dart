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
/// list rows. Each row's second line keeps its cloud and Moon places: the
/// value, "loading", or `--%` when it is missing. Beside them is the rating,
/// or one quiet info pill that says why it is withheld, the Moon's reason
/// included ([nightNote]). A new place or date shows that selection's nights
/// in the first frame, with any covered weather and the Moon and rating
/// loading. One shared Retry appears only for a recoverable input; the
/// independent facts stay while it runs.
class ForecastScreen extends ConsumerStatefulWidget {
  const ForecastScreen({super.key});

  static String ratingLabel(int n) => switch (n) {
        5 => 'EXCELLENT',
        4 => 'GOOD',
        3 => 'FAIR',
        2 => 'POOR',
        _ => 'BAD'
      };

  /// The local reasons a night's rating is withheld, in order, each once:
  /// every withholding input's short words (the Moon's "Date not supported"
  /// or "Moon phase unavailable" among them), or the load failure when no
  /// input names one.
  static List<String> ratingNotes(ForecastDayState day) {
    final List<String> notes = <String>{
      for (final InputLimit limit in day.rating.limits) HomeSkyHero.limitLabel(limit),
    }.toList();
    return notes.isEmpty ? const <String>[HomeSkyHero.loadFailure] : notes;
  }

  /// What a screen reader hears for one reason: an unsupported Moon date in
  /// full, as the Moon card says it; every other reason as written.
  static String _spokenNote(InputLimit limit) =>
      limit.input == GuidanceInput.moonPhase && limit.limitation == InputLimitation.unsupported
          ? 'Moon phase not supported for this date'
          : HomeSkyHero.limitLabel(limit);

  /// The one quiet info pill beside a night's withheld rating (the Pill's
  /// statement form, at the row's end): every reason in one pill, joined
  /// with a middle dot. An unsupported Moon date keeps its short words
  /// and is heard in full. A Retry never sits here: the list's one shared
  /// status carries it, only for a recoverable input.
  static Widget nightNote(ForecastDayState day) {
    final List<String> notes = ratingNotes(day);
    final List<String> heard = <String>{
      for (final InputLimit limit in day.rating.limits) _spokenNote(limit),
    }.toList();
    final String text = notes.join(' · ');
    final String spoken = heard.join('. ');
    return AstrPill(text, quiet: true, info: true, spoken: heard.isEmpty || spoken == text ? null : spoken);
  }

  @override
  ConsumerState<ForecastScreen> createState() => _ForecastScreenState();
}

class _ForecastScreenState extends ConsumerState<ForecastScreen> {
  ({ObserverInputKey? key, Object token})? _retryAttempt;

  bool _retrying(ObserverInputKey? key) => _retryAttempt != null && _retryAttempt!.key == key;

  Future<void> _runRetry(ObserverInputKey? key, Future<void> Function() action) async {
    if (_retrying(key)) return;
    final ({ObserverInputKey? key, Object token}) attempt = (key: key, token: Object());
    setState(() => _retryAttempt = attempt);
    try {
      await action();
    } finally {
      if (mounted && _retryAttempt == attempt) setState(() => _retryAttempt = null);
    }
  }

  /// The same keyed result is used for a whole-list or Moon phase retry.
  Future<void> _reload() async {
    ref.invalidate(forecastResultProvider);
    await ref.read(forecastResultProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final CurrentInput<List<ForecastDayState>> state = ref.watch(forecastStateProvider);
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Forecast', subtitle: '7-Day Outlook'),
        scrollHeader: true,
        body: _body(context, state));
  }

  Widget _body(BuildContext context, CurrentInput<List<ForecastDayState>> state) {
    final ObserverInputKey? key = state.key;
    final List<ForecastDayState>? days = state.value;
    if (days != null) return _list(context, key, days);
    if (state.isLoading && key != null) {
      try {
        return _list(context, key, ref.watch(forecastNightInputsProvider));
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
        actionBusy: _retrying(key),
        onAction: () => unawaited(_runRetry(key, _reload)));
  }

  Widget _list(BuildContext context, ObserverInputKey? key, List<ForecastDayState> days) {
    final List<InputLimit> retryable = <InputLimit>[
      for (final ForecastDayState d in days)
        for (final InputLimit l in d.rating.limits)
          if (l.retryable) l,
    ];
    final bool weatherFailed = days.any((ForecastDayState d) => d.weather.error != null && d.weather.limits.isEmpty);
    final bool retryWeather = weatherFailed || retryable.any((InputLimit l) => l.input == GuidanceInput.weather);
    final bool retryZone = retryable.any((InputLimit l) => l.input == GuidanceInput.lightPollution);
    final bool retryMoon = retryable.any((InputLimit l) => l.input == GuidanceInput.moonPhase);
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
            kind: retryMoon ? AstrStatusKind.error : AstrStatusKind.unavailable,
            title: retryNotes.first,
            detail: retryNotes.length > 1 ? retryNotes.skip(1).join('\n') : null,
            actionLabel: 'Retry',
            actionBusy: _retrying(key),
            onAction: () => unawaited(_runRetry(key, () async {
              await Future.wait(<Future<void>>[
                if (retryWeather) ref.read(weatherProvider.notifier).refresh(),
                if (retryZone) ref.read(visibilityProvider.notifier).retry(),
                if (retryMoon) _reload(),
              ]);
            })),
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
      // A missing value keeps its place as --%, as the Moon card does; the
      // pill beside the row says why.
      if (weather != null)
        'Cloud ${weather.cloudCover.round()}%'
      else if (day.weather.isLoading)
        'Cloud loading'
      else
        'Cloud --%',
      if (moon != null)
        'Moon ${(moon * 100).round()}% lit'
      else if (day.moon.isLoading)
        'Moon loading'
      else
        'Moon --% lit',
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
    return ForecastScreen.nightNote(day);
  }
}
