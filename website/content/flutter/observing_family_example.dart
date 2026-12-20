// The Planets and the sky page's executable example (Phase 16, CAT-07): one
// object of a family, with what the app computes for it or the one reason it
// computes nothing. It is a composition of components that already exist
// (AstrGlassCard, AstrReadout and AstrPill) and adds no screen and no
// component variant. It reads the app's own typed observing outcomes and
// calculates nothing itself.
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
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

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _day(DateTime utc) => '${utc.day} ${_months[utc.month - 1]} ${utc.year}';

String _clock(DateTime utc) => '${'${utc.hour}'.padLeft(2, '0')}:${'${utc.minute}'.padLeft(2, '0')}';

/// When the orbit behind a request was fetched. A [saved] one was reopened
/// from the device, and keeps the time of the answer it came from.
String? _fetched(CatalogueObservationRequest request, {bool saved = false}) {
  final OrbitInput? orbit = request.orbit;
  return orbit == null ? null : '${saved ? 'Saved orbit' : 'Orbit'} fetched ${_day(orbit.fetchedAt.toUtc())}';
}

String? _line(List<String?> parts) {
  final String line = parts.nonNulls.join(' · ');
  return line.isEmpty ? null : line;
}

/// The words for an operation that is not supported. Exhaustive, so a new
/// cause cannot compile until it has words.
String _causeWords(CatalogueUnsupportedCause cause) => switch (cause) {
      CatalogueUnsupportedCause.unsupportedKernel => 'No position model for this body',
      CatalogueUnsupportedCause.orbitModelUnavailable => 'No orbit model yet',
      CatalogueUnsupportedCause.operationNotOffered => 'Not offered for this object',
      CatalogueUnsupportedCause.orbitSolutionMissing => 'No orbit held',
      CatalogueUnsupportedCause.orbitSolutionRejected => 'Orbit cannot be used',
      CatalogueUnsupportedCause.orbitOutsideValidity => 'Orbit too far from this date',
      CatalogueUnsupportedCause.orbitQualityInsufficient => 'Orbit not known well enough',
      CatalogueUnsupportedCause.orbitOutsideModel => 'Orbit cannot be predicted here',
      CatalogueUnsupportedCause.orbitDecayed => 'Decayed',
      CatalogueUnsupportedCause.orbitAgeUnqualified => 'Element age limit not measured',
    };

/// Why [observation] has no value, or null when it has one.
String? _reason(CatalogueObservation<Object?> observation) => switch (observation) {
      CatalogueObservationComputed<Object?>() => null,
      CatalogueObservationUnsupported<Object?>(:final CatalogueUnsupportedCause cause) => _causeWords(cause),
      CatalogueObservationNotComputed<Object?>(:final AstronomyOutcome<Object?> outcome) => _outcomeWords(outcome),
      CatalogueObservationUnidentified<Object?>() => 'Object not identified',
    };

/// A planet, moon, comet or asteroid from `ICatalogueObserving.position`, with
/// its brightness where [magnitude] was asked. A brightness is only ever a
/// labelled estimate. [saved] marks an orbit reopened from the device.
ObservingReading readPosition(
  CatalogueObservation<CelestialPosition> position, {
  CatalogueObservation<EstimatedMagnitude>? magnitude,
  bool saved = false,
}) {
  final CelestialPosition? at = position.computation;
  final EstimatedMagnitude? estimate = magnitude?.computation;
  return ObservingReading(<ObservingValue>[
    ..._sky(at?.altitude, at?.azimuth).values,
    if (magnitude != null) (label: 'EST. MAGNITUDE', value: estimate?.value.toStringAsFixed(1)),
  ],
      note: _line(<String?>[
        _reason(position),
        if (at != null && magnitude != null && estimate == null) 'Brightness unknown',
        _fetched(position.request, saved: saved),
      ]));
}

ObservingReading _pass(GeometricPass? pass, String? note) => ObservingReading(<ObservingValue>[
      (label: 'RISE', value: pass?.riseUtc == null ? null : _clock(pass!.riseUtc!)),
      (label: 'PEAK', value: pass == null ? null : _clock(pass.peakUtc)),
      (label: 'SET', value: pass?.setUtc == null ? null : _clock(pass!.setUtc!)),
    ], note: note);

/// The first pass of `ICatalogueObserving.geometricPasses`, in UTC. A pass is
/// geometry only: it says nothing about light, darkness or visibility.
ObservingReading readPasses(CatalogueObservation<List<GeometricPass>> passes) {
  final List<GeometricPass>? found = passes.computation;
  return _pass(
      found?.firstOrNull,
      _line(<String?>[
        _reason(passes),
        if (found != null) found.isEmpty ? 'No pass in this window' : 'UTC · geometric, not visibility',
        _fetched(passes.request),
      ]));
}

/// The words for a lookup that led to no orbit, and no saved one.
String _lookupWords(OrbitSolutionUnavailable lookup) => switch (lookup.failure) {
      OrbitFetchFailure.offline => 'Offline · no saved orbit',
      OrbitFetchFailure.timeout => 'Provider did not answer',
      OrbitFetchFailure.decayed =>
        lookup.decayedOn == null ? 'Decayed' : 'Decayed on ${_day(lookup.decayedOn!.toUtc())}',
      OrbitFetchFailure.noCurrentElements => 'No current elements',
      OrbitFetchFailure.noRecord => 'No record at the provider',
      OrbitFetchFailure.ambiguous ||
      OrbitFetchFailure.identityMismatch ||
      OrbitFetchFailure.unsupportedVersion ||
      OrbitFetchFailure.unsupportedSolution ||
      OrbitFetchFailure.malformed ||
      OrbitFetchFailure.tooLarge ||
      OrbitFetchFailure.rejected =>
        'Provider answer cannot be used',
      OrbitFetchFailure.providerError ||
      OrbitFetchFailure.backingOff ||
      OrbitFetchFailure.cadenceWait ||
      OrbitFetchFailure.providerStopped ||
      OrbitFetchFailure.policyStateUnavailable =>
        'Provider not asked now',
      OrbitFetchFailure.unsupportedPlatform || OrbitFetchFailure.notApproved => 'Not available here',
    };

/// An exact provider lookup that found nothing to compute from. A satellite is
/// asked for passes and a comet or asteroid for its position.
ObservingReading readLookup(OrbitSolutionUnavailable lookup) => lookup.alias.namespace == AliasNamespace.norad
    ? _pass(null, _lookupWords(lookup))
    : ObservingReading(<ObservingValue>[
        ..._sky(null, null).values,
        (label: 'EST. MAGNITUDE', value: null),
      ], note: _lookupWords(lookup));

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
