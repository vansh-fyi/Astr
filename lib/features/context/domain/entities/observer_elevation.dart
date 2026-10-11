import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';

/// Where an observer elevation came from.
enum ElevationSource {
  /// Terrain height of the weather provider's grid cell (about 90 m resolution);
  /// see docs/astr_sky_synthesis.md, inputs table.
  weatherGrid,
}

/// Observer elevation above mean sea level, with its provenance. Absent
/// elevation is reported as unavailable, never assumed to be sea level.
class ObserverElevation extends Equatable {
  const ObserverElevation({required this.metres, required this.source, required this.provenance});

  final double metres;
  final ElevationSource source;
  final Provenance provenance;

  @override
  List<Object?> get props => <Object?>[metres, source, provenance];
}
