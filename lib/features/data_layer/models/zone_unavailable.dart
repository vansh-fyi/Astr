enum ZoneFailureReason {
  timeout,

  /// The device could not reach the Worker (client, socket or DNS failure).
  /// A transport failure like [timeout], so it recovers on the short schedule
  /// (docs/runtime-contracts.md, "Reconnect recovery").
  offline,
  rateLimited,
  unavailable,
  invalidResponse,
  outsideCoverage,
  releaseUnavailable,
  releaseCorrupt,
  cacheMiss
}

class ZoneUnavailable implements Exception {
  const ZoneUnavailable(this.reason);

  final ZoneFailureReason reason;

  @override
  String toString() => 'Zone unavailable (${reason.name})';
}
