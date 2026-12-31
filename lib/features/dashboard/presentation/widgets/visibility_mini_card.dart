import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../domain/entities/light_pollution.dart';
import '../providers/visibility_provider.dart';
import 'atmospherics_sheet.dart';

/// Home's visibility card: maps the zone lookup to the documented
/// [AstrVisibilityCard] and its states. Draws nothing of its own. A press opens
/// the Atmospherics sheet, as Explore does.
///
/// The zone belongs to one place: a state for another place, or one still
/// loading, shows loading, so a new place never shows the previous zone. A
/// compatible stale measurement is shown quietly as data; its age is not a
/// routine notice (D-10). A cell absent from the zone table arrives as a Zone 1
/// measurement and shows as data. A failed lookup is unavailable with its
/// reason, and does not show Zone 1 or zero.
class VisibilityMiniCard extends StatelessWidget {
  const VisibilityMiniCard({super.key, required this.state, required this.place});

  final VisibilityState state;

  /// The selected place; null before one is resolved.
  final GeoLocation? place;

  @override
  Widget build(BuildContext context) {
    final LightPollution lp = state.lightPollution;
    final (AstrDataState cardState, String? note) = _present(state, place);
    return AstrVisibilityCard(
      zone: lp.visibilityIndex,
      mpsas: lp.mpsas,
      state: cardState,
      note: note,
      onPressed: () => unawaited(
          showAstrSheet<void>(context: context, builder: (_) => const AtmosphericsSheet())),
    );
  }

  static (AstrDataState, String?) _present(VisibilityState state, GeoLocation? place) {
    if (place == null) return (AstrDataState.loading, null);
    final ZoneGuidance guidance = state.guidanceFor(place);
    if (guidance.pending) return (AstrDataState.loading, null);
    if (guidance.usable) return (AstrDataState.data, null);
    return (AstrDataState.unavailable, _reason(state));
  }

  static String _reason(VisibilityState state) {
    return switch (state.reason) {
      FailureReason.offline => 'Offline',
      FailureReason.timeout => 'Timed out',
      FailureReason.rateLimited => 'Try again later',
      FailureReason.unsupportedRequest => 'Not available here',
      _ => 'No zone data',
    };
  }
}
