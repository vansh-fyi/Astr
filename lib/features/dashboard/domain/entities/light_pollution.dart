import 'package:equatable/equatable.dart';

enum LightPollutionSource {
  precise, // From Binary Tile
  fallback, // From PNG Map
  estimated, // No data, rough estimate
}

class LightPollution extends Equatable { // e.g. "4b"

  const LightPollution({
    required this.visibilityIndex,
    required this.brightnessRatio,
    required this.mpsas,
    required this.source,
    required this.zone,
    this.isStale = false,
    this.lastUpdated,
  });
  
  // Factory for empty/unknown state
  factory LightPollution.unknown() {
    return const LightPollution(
      visibilityIndex: 0,
      brightnessRatio: double.nan,
      mpsas: double.nan,
      source: LightPollutionSource.estimated,
      zone: 'unavailable',
    );
  }

  factory LightPollution.fromJson(Map<String, dynamic> json) {
    final int bortle = (json['bortle_class'] ?? json['bortle']) as int? ?? 0;
    final bool isFallback = json['fallback'] == true;
    return LightPollution(
      visibilityIndex: bortle,
      brightnessRatio: 0, // Not provided by API yet
      mpsas: (json['mpsas'] as num?)?.toDouble() ?? 22.0,
      source: isFallback ? LightPollutionSource.fallback : LightPollutionSource.precise,
      zone: bortle.toString(),
    );
  }
  final int visibilityIndex; // 0-9 (Mapped from Bortle/Brightness)
  final double brightnessRatio; // Artificial / Natural brightness
  final double mpsas; // Magnitudes per square arc-second
  final LightPollutionSource source;
  final String zone;
  final bool isStale;
  final DateTime? lastUpdated;

  bool get isAvailable => visibilityIndex >= 1 && visibilityIndex <= 9 &&
      brightnessRatio.isFinite && mpsas.isFinite;

  @override
  List<Object?> get props => <Object?>[visibilityIndex, brightnessRatio, mpsas, source, zone, isStale, lastUpdated];
}
