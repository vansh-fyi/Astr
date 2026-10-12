import 'package:equatable/equatable.dart';

import '../../../astronomy/domain/entities/celestial_body.dart';

/// One object worth looking at tonight: when it is highest while the sky is
/// dark enough, how high, and how bright then.
class TonightHighlight extends Equatable {
  const TonightHighlight({
    required this.body,
    required this.time,
    required this.altitude,
    required this.magnitude,
  });

  final CelestialBody body;

  /// When it is highest in the dark span, to the 15-minute sample.
  final DateTime time;

  /// Geometric altitude then, degrees.
  final double altitude;

  /// Apparent visual magnitude then.
  final double magnitude;

  @override
  List<Object> get props => <Object>[body, time, altitude, magnitude];
}

/// Tonight's highlights: the dark span they were chosen in and the objects,
/// brightest first. A null span means the sky never gets dark enough.
class TonightHighlights extends Equatable {
  const TonightHighlights({required this.windowStart, required this.windowEnd, required this.items});

  /// The sky never gets dark enough tonight (or there is no night at all).
  const TonightHighlights.noDarkSky()
      : windowStart = null,
        windowEnd = null,
        items = const <TonightHighlight>[];

  final DateTime? windowStart;
  final DateTime? windowEnd;
  final List<TonightHighlight> items;

  bool get hasDarkSky => windowStart != null;

  @override
  List<Object?> get props => <Object?>[windowStart, windowEnd, items];
}
