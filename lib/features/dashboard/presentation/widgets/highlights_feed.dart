import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/tonight_highlights.dart';
import '../providers/tonight_highlights_provider.dart';
import 'celestial_detail_sheet.dart';

/// Home's highlights: puts [tonightHighlightsStateProvider] into words for
/// the documented [AstrHighlights], with times in the observed place's zone.
/// Computes nothing and hides no failure: pending is loading, a failure is
/// unavailable with its reason, and only a computed answer is empty or
/// no night. A same-night refresh keeps the rows quietly.
class HighlightsFeed extends ConsumerWidget {
  const HighlightsFeed({super.key});

  /// A magnitude with a true minus sign and one decimal.
  static String magnitude(double m) {
    final String digits = m.abs().toStringAsFixed(1);
    return m < 0 ? '−$digits' : digits;
  }

  static String detail(TonightHighlight h, String Function(DateTime) local) =>
      'Highest at ${local(h.time)}, ${h.altitude.round()}° up · magnitude ${magnitude(h.magnitude)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CurrentInput<TonightHighlights> result =
        ref.watch(tonightHighlightsStateProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;

    String local(DateTime instant) {
      final DateTime t =
          observer == null ? instant : observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    if (result.isLoading) {
      return const AstrHighlights(state: AstrHighlightsState.loading);
    }
    return _present(context, result, local);
  }

  Widget _present(BuildContext context, CurrentInput<TonightHighlights> result,
      String Function(DateTime) local) {
    final TonightHighlights? tonight = result.value;
    if (tonight == null) {
      final Object? error = result.error;
      return AstrHighlights(
          state: AstrHighlightsState.unavailable,
          note: error is Failure ? error.message : null);
    }
    if (!tonight.hasDarkSky) {
      return const AstrHighlights(state: AstrHighlightsState.noNight);
    }
    if (tonight.items.isEmpty) {
      return const AstrHighlights(state: AstrHighlightsState.empty);
    }
    return AstrHighlights(
      window: '${local(tonight.windowStart!)} – ${local(tonight.windowEnd!)}',
      items: <AstrHighlight>[
        for (final TonightHighlight h in tonight.items)
          AstrHighlight(
            icon:
                h.body == CelestialBody.moon ? TablerIcons.moon : TablerIcons.planet,
            name: h.body.displayName,
            detail: detail(h, local),
            onPressed: () => showAstrSheet<void>(
              context: context,
              builder: (BuildContext context) => CelestialDetailSheet(
                objectId: h.body.name,
                title: h.body.displayName,
                subtitle: 'Highest at ${local(h.time)}',
              ),
            ),
          ),
      ],
    );
  }
}
