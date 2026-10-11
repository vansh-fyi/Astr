import 'package:flutter/widgets.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../domain/entities/light_pollution.dart';
import '../providers/visibility_provider.dart';

/// Home's visibility card: maps the zone lookup to the documented
/// [AstrVisibilityCard] and its states. Draws nothing of its own.
class VisibilityMiniCard extends StatelessWidget {
  const VisibilityMiniCard({super.key, required this.state});

  final VisibilityState state;

  @override
  Widget build(BuildContext context) {
    final LightPollution lp = state.lightPollution;
    final (AstrDataState cardState, String? note) = _present(state);
    return AstrVisibilityCard(
      zone: lp.visibilityIndex,
      mpsas: lp.mpsas.isFinite ? lp.mpsas : 0,
      state: cardState,
      note: note,
    );
  }

  static (AstrDataState, String?) _present(VisibilityState state) {
    final LightPollution lp = state.lightPollution;
    if (state.isLoading || state.availability == null) return (AstrDataState.loading, null);
    if (lp.isAvailable) {
      final bool stale = state.availability == Availability.stale || lp.isStale;
      if (!stale) return (AstrDataState.data, null);
      final DateTime? at = lp.lastUpdated;
      return (AstrDataState.stale, at == null ? null : 'Updated ${timeago.format(at)}');
    }
    return (AstrDataState.unavailable, _reason(state));
  }

  static String _reason(VisibilityState state) {
    if (state.availability == Availability.missingCoverage) return 'Not covered';
    return switch (state.reason) {
      FailureReason.offline => 'Offline',
      FailureReason.timeout => 'Timed out',
      FailureReason.rateLimited => 'Try again later',
      FailureReason.unsupportedRequest => 'Not available here',
      _ => 'No zone data',
    };
  }
}
