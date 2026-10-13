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
import '../../context/presentation/providers/astr_context_provider.dart';
import '../domain/entities/daily_forecast.dart';
import 'providers/forecast_provider.dart';

class ForecastScreen extends ConsumerWidget {
  const ForecastScreen({super.key});
  static String _rating(int n) => switch (n) {
        5 => 'EXCELLENT',
        4 => 'GOOD',
        3 => 'FAIR',
        2 => 'POOR',
        _ => 'BAD'
      };
  @override
  Widget build(BuildContext context, WidgetRef ref) => AstrScreen(
      header:
          const AstrScreenHeader(title: 'Forecast', subtitle: '7-Day Outlook'),
      body: ref.watch(forecastListProvider).when(
          data: (List<DailyForecast> forecasts) => ListView.separated(
              padding: AstrScreen.scrollPadding(context),
              itemCount: forecasts.length,
              separatorBuilder: (_, __) => const SizedBox(height: AstrSpace.f8),
              itemBuilder: (BuildContext context, int i) {
                final DailyForecast f = forecasts[i];
                return AstrListRow(
                    title: i == 0 ? 'Today' : DateFormat('EEEE').format(f.date),
                    subtitle: DateFormat('MMM d').format(f.date),
                    trailing: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: AstrSpace.f5,
                        children: <Widget>[
                          Text(_rating(f.starRating),
                              style: AstrText.labelMd
                                  .copyWith(fontWeight: FontWeight.w700)),
                          SizedBox(
                              width: AstrSpace.f144,
                              child:
                                  AstrRatingBars(lit: f.starRating.clamp(0, 5)))
                        ]),
                    onPressed: () {
                      ref.read(astrContextProvider.notifier).updateDate(f.date);
                      context.go('/');
                    });
              }),
          loading: () => const AstrStatus(
              kind: AstrStatusKind.loading, title: 'Loading forecast'),
          error: (Object error, _) => AstrStatus(
              kind: AstrStatusKind.error,
              title: 'Forecast unavailable',
              detail: error.toString())));
}
