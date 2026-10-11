import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/condition_result.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/weather.dart';
import '../providers/condition_quality_provider.dart';
import '../providers/weather_provider.dart';
import 'atmospherics_sheet.dart';

/// Home's conditions card: maps the verdict, weather and rise/set times to
/// the documented [AstrConditionsCard]. Without a verdict it says so instead
/// of implying clear skies.
class ConditionsCard extends ConsumerWidget {
  const ConditionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Weather> weather = ref.watch(weatherProvider);
    final AsyncValue<ConditionResult> verdict = ref.watch(conditionQualityProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;

    final (String title, String subtitle) = switch (verdict) {
      AsyncData<ConditionResult>(:final ConditionResult value) => (value.shortSummary, value.detailedAdvice),
      AsyncError<ConditionResult>() => ('Conditions unavailable', 'Weather or sky data is missing'),
      _ => ('Checking the sky', 'Waiting for weather and darkness'),
    };

    Map<String, DateTime?>? times(String id) {
      final CelestialObject? object = ref.watch(objectDetailNotifierProvider(id)).object;
      return object == null ? null : ref.watch(riseSetProvider(object)).valueOrNull;
    }

    // Event times are shown in the observed place's time zone, not the phone's.
    String? local(DateTime? instant) {
      if (instant == null || observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    final Map<String, DateTime?>? sun = times('sun');
    final Map<String, DateTime?>? moon = times('moon');

    return AstrConditionsCard(
      title: title,
      subtitle: subtitle,
      cloud: weather.valueOrNull?.cloudCover ?? 0,
      cloudState: weather.hasValue
          ? AstrCloudBarState.data
          : weather.hasError
              ? AstrCloudBarState.error
              : AstrCloudBarState.loading,
      cloudMessage: weather.hasError ? 'Weather unavailable' : null,
      sunrise: local(sun?['rise']),
      sunset: local(sun?['set']),
      moonrise: local(moon?['rise']),
      moonset: local(moon?['set']),
      onExplore: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (BuildContext context) => const AtmosphericsSheet(),
      ),
    );
  }
}
