import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../astronomy/domain/entities/astronomy_state.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import 'celestial_detail_sheet.dart';

/// Home's moon card: maps the calculated moon phase to the documented
/// [AstrMoonCard]. While the ephemeris loads or fails, no moon is drawn.
class MoonMiniCard extends StatelessWidget {
  const MoonMiniCard({super.key, required this.astronomy});

  final AsyncValue<AstronomyState> astronomy;

  @override
  Widget build(BuildContext context) {
    final MoonPhaseInfo? moon = astronomy.valueOrNull?.moonPhaseInfo;
    if (moon == null) {
      return AstrMoonCard(
        angle: 0,
        state: astronomy.hasError ? AstrDataState.unavailable : AstrDataState.loading,
        note: astronomy.hasError ? 'Moon position unavailable' : null,
      );
    }
    // Known gap: a tappable card is not yet a documented pressable component.
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (BuildContext ctx) => CelestialDetailSheet(
          objectId: 'moon',
          title: 'Moon',
          subtitle: AstrMoonCard.phase(moon.phaseAngle).label,
        ),
      ),
      child: AstrMoonCard(angle: moon.phaseAngle, illumination: moon.illumination),
    );
  }
}
