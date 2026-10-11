enum ZoneFailureReason {
  missingCoverage,
  timeout,
  rateLimited,
  unavailable,
  invalidResponse,
  cacheMiss
}

class ZoneUnavailable implements Exception {
  const ZoneUnavailable(this.reason);

  final ZoneFailureReason reason;

  @override
  String toString() => 'Zone unavailable (${reason.name})';
}
