import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_guidance.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../context/presentation/providers/astr_context_provider.dart' show observerClockProvider;
import '../../data/services/satellite_observing.dart';
import '../providers/satellite_detail_position_provider.dart';
import 'visibility_graph_widget.dart';

final _groundSamplerProvider = Provider.autoDispose
    .family<SatelliteGroundPoint? Function(DateTime)?, SatelliteElements>(
        (Ref ref, SatelliteElements orbit) => SatelliteObserving()
            .provisionalGroundPoint(orbit.epoch, orbit.elements));

final _oceansProvider = FutureProvider<List<dynamic>>((Ref ref) async =>
    jsonDecode(await rootBundle
        .loadString('assets/data/natural_earth_oceans.json')) as List<dynamic>);

String? _oceanName(List<dynamic> oceans, SatelliteGroundPoint point) {
  for (final dynamic ocean in oceans) {
    for (final dynamic polygon in ocean[1] as List<dynamic>) {
      final List<dynamic> rings = polygon as List<dynamic>;
      if (_insideRing(rings.first as List<dynamic>, point) &&
          !rings.skip(1).any(
              (dynamic ring) => _insideRing(ring as List<dynamic>, point))) {
        return ocean[0] as String;
      }
    }
  }
  return null;
}

bool _insideRing(List<dynamic> ring, SatelliteGroundPoint point) {
  bool inside = false;
  for (int i = 0, j = ring.length - 2; i < ring.length; j = i, i += 2) {
    final num x = ring[i] as num;
    final num y = ring[i + 1] as num;
    final num lastY = ring[j + 1] as num;
    if ((y > point.latitude) == (lastY > point.latitude)) continue;
    final num lastX = ring[j] as num;
    if (point.longitude < (lastX - x) * (point.latitude - y) / (lastY - y) + x)
      inside = !inside;
  }
  return inside;
}

/// The ground track card and the ordinary Objects visibility graph.
class SatelliteDaySection extends ConsumerWidget {
  const SatelliteDaySection({super.key, required this.orbit, required this.selected, required this.position});

  final SatelliteElements? orbit;
  final DateTime? selected;
  final Widget position;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SatelliteElements? elements = orbit;
    final DateTime instant = selected ?? ref.watch(observerClockProvider)().toUtc();
    final SatelliteGroundPoint? point = elements == null
        ? null
        : ref.watch(_groundSamplerProvider(elements))?.call(instant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f21, children: <Widget>[
      if (point != null) _ground(ref, point),
      position,
      const AstrEventTimes(events: <AstrEventTime>[AstrEventTime('RISES', null), AstrEventTime('SETS', null)]),
      VisibilityGraphWidget.satellite(orbit: elements),
    ]);
  }

  Widget _ground(WidgetRef ref, SatelliteGroundPoint point) {
    final List<dynamic>? outlines = ref.watch(_oceansProvider).valueOrNull;
    final String? ocean = outlines == null ? null : _oceanName(outlines, point);
    final String latitude = '${point.latitude.abs().toStringAsFixed(2)}° ${point.latitude < 0 ? 'S' : 'N'}';
    final String longitude = '${point.longitude.abs().toStringAsFixed(2)}° ${point.longitude < 0 ? 'W' : 'E'}';
    return AstrGuidanceCard(
      state: AstrGuidanceState.rated,
      verdict: ocean == null ? 'Above $latitude, $longitude' : 'Passing over the $ocean',
      reason: ocean == null
          ? '${point.heightKm.round()} km above Earth'
          : '$latitude · $longitude · ${point.heightKm.round()} km above Earth',
      showWords: false,
    );
  }
}
