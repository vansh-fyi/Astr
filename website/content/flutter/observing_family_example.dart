// The Planets and the sky page's executable example (Phase 16, CAT-07): one
// object of a family, with what the app computes for it or the one reason it
// computes nothing. It is a composition of components that already exist
// (AstrGlassCard, AstrReadout and AstrPill) and adds no screen and no
// component variant. It reads the app's own typed observing outcomes and
// calculates nothing itself.
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:flutter/material.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// What every unavailable cell shows.
const String observingPlaceholder = '--:--';

/// One cell. A null value is unavailable.
typedef ObservingValue = ({String label, String? value});

/// The cells of one object and the one line below them. [note] is the reason
/// when a cell is unavailable; it is null when there is nothing to say.
final class ObservingReading {
  const ObservingReading(this.values, {this.note});

  final List<ObservingValue> values;
  final String? note;
}

String _degrees(double value) => '${value.toStringAsFixed(2)}°';

ObservingReading _sky(double? altitude, double? azimuth, {String? note}) => ObservingReading(<ObservingValue>[
      (label: 'ALTITUDE', value: altitude == null ? null : _degrees(altitude)),
      (label: 'AZIMUTH', value: azimuth == null ? null : _degrees(azimuth)),
    ], note: note);

/// The words for an engine that answered it could not compute. Exhaustive, so
/// a new outcome cannot compile until it has words.
String _outcomeWords(AstronomyOutcome<Object?> outcome) => switch (outcome) {
      AstronomyDateUnsupported<Object?>() => 'Date not supported',
      AstronomyVerifiedHeightRequired<Object?>() => 'Needs a verified height',
      AstronomyFailure<Object?>() || AstronomyComputed<Object?>() => 'Could not be calculated',
    };

/// A catalogue record at one instant, from
/// `IFixedSkyObservingEphemeris.fixedSkyPosition`.
ObservingReading readFixedSky(AstronomyOutcome<AstronomySkyPosition> outcome) => switch (outcome) {
      AstronomyComputed<AstronomySkyPosition>(:final AstronomySkyPosition value) =>
        _sky(value.altitudeDegrees, value.azimuthDegrees),
      _ => _sky(null, null, note: _outcomeWords(outcome)),
    };

/// One object's card. Its name and identifier stay whatever the reading says.
class ObservingFamilyExample extends StatelessWidget {
  const ObservingFamilyExample({
    super.key,
    required this.name,
    required this.identifier,
    required this.inputs,
    required this.reading,
  });

  final String name;
  final String identifier;

  /// The frame, epoch, time and site the reading was asked for.
  final String inputs;

  final ObservingReading reading;

  @override
  Widget build(BuildContext context) {
    final String? note = reading.note;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: AstrGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AstrSpace.f13,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, style: AstrText.heading),
                  Text(identifier, style: AstrText.labelSm),
                  Text(inputs, style: AstrText.labelSm),
                ],
              ),
              AstrReadoutGrid(
                children: <Widget>[
                  for (final ObservingValue cell in reading.values)
                    AstrReadout(
                      label: cell.label,
                      value: cell.value,
                      state: cell.value == null ? AstrDataState.unavailable : AstrDataState.data,
                      placeholder: observingPlaceholder,
                    ),
                ],
              ),
              if (note != null) Center(child: AstrPill(note, quiet: true, info: true)),
            ],
          ),
        ),
      ),
    );
  }
}
