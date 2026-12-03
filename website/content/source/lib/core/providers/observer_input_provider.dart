import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/astronomy/domain/entities/astronomy_observer_site.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../data/data_envelope.dart';

/// Only inputs relevant to a calculation belong here. Generation and display
/// names are deliberately excluded: neither changes the scientific answer.
class ObserverInputKey extends Equatable {
  const ObserverInputKey({
    required this.latitude,
    required this.longitude,
    required this.model,
    this.instant,
    this.intervalEnd,
    this.identity,
    this.astronomyHeight,
  });

  factory ObserverInputKey.fromContext(
    AstrContext context, {
    required String model,
    DateTime? instant,
    DateTime? intervalEnd,
    String? identity,
  }) =>
      ObserverInputKey(
        latitude: context.location.latitude,
        longitude: context.location.longitude,
        model: model,
        instant: instant?.toUtc(),
        intervalEnd: intervalEnd?.toUtc(),
        identity: identity,
      );

  /// Topocentric inputs carry the effective height and its source.
  factory ObserverInputKey.fromAstronomySite(
    AstronomyObserverSite site, {
    required String model,
    required AstronomyHeight? effectiveHeight,
    DateTime? instant,
    DateTime? intervalEnd,
    String? identity,
  }) =>
      ObserverInputKey(
        latitude: site.latitudeDegrees,
        longitude: site.longitudeDegrees,
        model: model,
        instant: instant?.toUtc(),
        intervalEnd: intervalEnd?.toUtc(),
        identity: identity,
        astronomyHeight: effectiveHeight ?? site.verifiedHeight,
      );

  final double latitude;
  final double longitude;
  final String model;
  final DateTime? instant;
  final DateTime? intervalEnd;
  final String? identity;
  final AstronomyHeight? astronomyHeight;

  @override
  List<Object?> get props => <Object?>[
        latitude,
        longitude,
        model,
        instant,
        intervalEnd,
        identity,
        astronomyHeight,
      ];
}

/// An input that observing guidance depends on.
enum GuidanceInput {
  weather,
  lightPollution,

  /// The site's astronomy: the observing night and the Sun's and Moon's
  /// altitudes over it, on the shared site (Phase 11, D-03, D-10, D-13).
  astronomy,

  /// The Moon's geocentric phase, which needs no site or height.
  moonPhase,
}

/// Why guidance that needs an input is withheld. A projection of the input's
/// envelope availability and reason, never a replacement for them: the
/// envelope keeps the detail. See docs/runtime-contracts.md, "Guidance
/// eligibility".
enum InputLimitation {
  /// The source does not cover this place or time. Retrying cannot help.
  unsupported,

  /// The retained data does not include the requested time; a refresh may.
  notCovered,

  /// Fetching failed: offline, timeout, rate limit or provider failure.
  retrievalFailed,

  /// Stored data could not be read.
  corrupt,

  /// The values are not finite or are out of their physical range.
  invalidValues,

  /// The calculation needs a verified observer height for this place.
  /// Retrying cannot help.
  heightRequired,

  /// The calculation failed. Retry helps only when the failure is recoverable.
  calculationFailed,
}

/// One input that withholds dependent guidance, and whether Retry can help.
class InputLimit extends Equatable {
  const InputLimit(this.input, this.limitation, {required this.retryable});

  final GuidanceInput input;
  final InputLimitation limitation;

  /// False for unsupported coverage: it is not a transient outage.
  final bool retryable;

  @override
  List<Object?> get props => <Object?>[input, limitation, retryable];
}

/// A payload may be retained only for the exact scientific input it describes.
/// This presentation projection does not replace repository data envelopes:
/// it carries their availability, reason and provenance with the key, so a
/// screen never needs a second state vocabulary. A same-key value stays
/// usable during a quiet refresh; a different key is pending at once.
class CurrentInput<T> {
  const CurrentInput.pending(this.key)
      : value = null,
        error = null,
        isLoading = true,
        availability = null,
        reason = null,
        provenance = null,
        limits = const <InputLimit>[];
  const CurrentInput.ready(this.key, this.value,
      {this.availability, this.reason, this.provenance})
      : error = null,
        isLoading = false,
        limits = const <InputLimit>[];
  const CurrentInput.failed(this.key, this.error,
      {this.availability,
      this.reason,
      this.provenance,
      this.limits = const <InputLimit>[]})
      : value = null,
        isLoading = false;

  final ObserverInputKey? key;
  final T? value;
  final Object? error;
  final bool isLoading;

  /// The input envelope's availability, reason and provenance, when known.
  /// A usable value may carry a reason, such as a failed refresh that kept it.
  final Availability? availability;
  final FailureReason? reason;
  final Provenance? provenance;

  /// The inputs that withhold this value; empty when it is not withheld.
  final List<InputLimit> limits;

  bool get hasValue => value != null;
  bool get hasError => error != null || limits.isNotEmpty;

  /// Retry is offered only when it can help: no limit, or a recoverable one.
  bool get retryable =>
      limits.isEmpty ? hasError : limits.any((InputLimit l) => l.retryable);

  CurrentInput<T> forKey(ObserverInputKey? current) =>
      current != null && current == key
          ? this
          : CurrentInput<T>.pending(current);
}

/// The settled result for [key] from a keyed provider. A same-key reload
/// (minute tick, routine refresh, Retry) keeps the settled value or
/// limitation quietly; any other key is pending in the same frame, so one
/// selection's result never appears under another. A thrown error is a
/// failure for the current key.
CurrentInput<T> settledForKey<T>(AsyncValue<CurrentInput<T>> result, ObserverInputKey? key) {
  final CurrentInput<T>? settled = result.valueOrNull;
  if (result.hasError && !result.isLoading) return CurrentInput<T>.failed(key, result.error);
  if (settled == null || settled.isLoading) return CurrentInput<T>.pending(key);
  return settled.forKey(key);
}
