import 'package:equatable/equatable.dart';

/// Whether a repository result can be used, reported separately from its payload.
/// See docs/runtime-contracts.md, "Common data envelope".
enum Availability {
  available,

  /// Valid, but does not cover everything requested.
  partial,

  /// Valid when fetched, now due for refresh.
  stale,

  /// The source does not cover this request; never implies a default value.
  missingCoverage,

  /// A validated source states that nothing exists here.
  confirmedAbsence,
  unavailable,
  corrupt,
}

/// Why data could not be fetched, refreshed or retained.
enum FailureReason {
  offline,
  timeout,
  denied,
  rateLimited,
  providerUnavailable,
  malformedResponse,
  unsupportedRequest,
  persistenceFailure,
}

/// Where a payload came from. A cache hit never changes [fetchedAt].
class Provenance extends Equatable {
  const Provenance({
    required this.provider,
    required this.schemaVersion,
    this.upstreamId,
    this.release,
    this.modelVersion,
    this.fetchedAt,
    this.coveredFrom,
    this.coveredUntil,
    this.hash,
  });

  final String provider;
  final int schemaVersion;

  /// Upstream identity of the request, such as a provider grid cell.
  final String? upstreamId;
  final String? release;
  final String? modelVersion;

  /// Last successful fetch, in UTC.
  final DateTime? fetchedAt;
  final DateTime? coveredFrom;
  final DateTime? coveredUntil;

  /// Content hash for published artefacts.
  final String? hash;

  @override
  List<Object?> get props =>
      <Object?>[provider, schemaVersion, upstreamId, release, modelVersion, fetchedAt, coveredFrom, coveredUntil, hash];
}

/// A repository result: availability, an optional payload, its provenance and,
/// when something went wrong, the reason.
///
/// [reason] may accompany a usable payload, for example a failed refresh that
/// kept previous data, or validated data that could not be persisted.
class DataEnvelope<T> extends Equatable {
  const DataEnvelope({required this.availability, this.payload, this.provenance, this.reason, this.message})
      : assert(payload != null ||
            availability == Availability.unavailable ||
            availability == Availability.missingCoverage ||
            availability == Availability.confirmedAbsence ||
            availability == Availability.corrupt);

  const DataEnvelope.failed(FailureReason this.reason, {this.message, this.availability = Availability.unavailable})
      : payload = null,
        provenance = null;

  final Availability availability;
  final T? payload;
  final Provenance? provenance;
  final FailureReason? reason;
  final String? message;

  /// The payload is present and may be shown, with its availability.
  bool get hasPayload => payload != null;

  DataEnvelope<R> map<R>(R Function(T payload) convert) => DataEnvelope<R>(
        availability: availability,
        payload: payload == null ? null : convert(payload as T),
        provenance: provenance,
        reason: reason,
        message: message,
      );

  DataEnvelope<T> copyWith({Availability? availability, FailureReason? reason, String? message}) => DataEnvelope<T>(
        availability: availability ?? this.availability,
        payload: payload,
        provenance: provenance,
        reason: reason ?? this.reason,
        message: message ?? this.message,
      );

  @override
  List<Object?> get props => <Object?>[availability, payload, provenance, reason, message];
}
