import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import 'catalogue_search_repository.dart' show catalogueSourceStatus;
import 'orbit_provider_transport.dart';

// The registry of catalogue discovery operations (docs/catalogue-spec.md
// section 5, docs/orbit-provider-contracts.md).
//
// A discovery adapter never builds an address. It names a registered operation
// and passes parameters; the registry checks the operation against its fixed
// host, port, path and allowed query parameters, checks the owner's clearance
// for that one operation, and only then opens a connection through the shared
// native transport. An operation the owner has not cleared is visibly
// unavailable and opens no connection. A search that is superseded cancels its
// queued exchanges (nothing is sent) and aborts its active one (only its own
// connection closes).
//
// A service with its own durable record (CelesTrak) is told what became of each
// request it counted: the status it was sent, no answer at all (offline: a
// connection was tried and failed; a timeout or a broken answer), or that the
// request never left because its owner cancelled first. Only the last starts no
// wait, since a cancel is no evidence about the network.
//
// A wait the service states in Retry-After (whole seconds or an HTTP date) is
// read by the transport with the status and replaces the generic 1, 2, 4 minute
// step, up to 24 hours, also when the exchange is cancelled right after the
// headers arrive.
//
// Nothing here logs, stores or returns a query, a location or a payload outside
// the one exchange result handed to the adapter that asked.

/// The most characters one query parameter value may hold.
const int kCatalogueDiscoveryValueMaxChars = 1024;

/// The most bytes one discovery response may hold (a labelled proposal: the
/// whole search is bounded at 100 KB across sources).
const int kCatalogueDiscoveryResponseMaxBytes = CatalogueSearchLimits.maxTransferBytes;

/// How long one discovery request may take (docs/catalogue-spec.md section 10,
/// a proposal).
const Duration kCatalogueDiscoveryTimeout = Duration(seconds: 10);

/// One fixed discovery operation: a service, an exact host, port and path, and
/// the only query parameters it may carry. Each is a proposal for the adapter
/// plan that uses it to confirm against the service's own documentation; a
/// change is a change to this table and to the owner's clearance record.
final class CatalogueSearchOperation extends Equatable {
  const CatalogueSearchOperation({
    required this.id,
    required this.sourceId,
    required this.label,
    required this.host,
    required this.path,
    required this.families,
    this.allowedParameters = const <String>{},
    this.requiredParameters = const <String>{},
    this.bareQuery = false,
    this.stopsOnAnyNon200 = false,
    this.answerStatuses = const <int>{},
  });

  /// The name of the operation, which the owner clears one by one.
  final String id;

  /// The source (and service queue) the operation belongs to: `sesame`,
  /// `vizier_gaia_dr3`, `esa_gaia_dr3`, `jpl_sbdb` or `celestrak_satcat`. The
  /// same ids the repository's declared exact groups use.
  final String sourceId;

  /// Plain words for the service, for a state line.
  final String label;

  final String host;
  final String path;

  /// The families the operation answers.
  final Set<ObjectFamily> families;

  /// The only query parameters that may be sent.
  final Set<String> allowedParameters;

  /// The parameters every request must carry.
  final Set<String> requiredParameters;

  /// The whole query string is one text value, named `text` (Sesame).
  final bool bareQuery;

  /// Any status but 200 stops every request to the service (CelesTrak).
  final bool stopsOnAnyNon200;

  /// Statuses besides 200 that are the service's documented ordinary answer and
  /// carry a body the adapter reads: JPL answers HTTP 300 with the list of the
  /// objects a search matched. Such a status counts as a success for the
  /// service's waits, never starts one, and is not read as unavailable.
  final Set<int> answerStatuses;

  /// Always 443: no other port is registered.
  int get port => 443;

  /// The address for [parameters], or null when any parameter is not allowed,
  /// a required one is missing, or a value is empty, too long or holds a
  /// control character.
  Uri? uriFor(Map<String, String> parameters) {
    if (parameters.isEmpty) return null;
    for (final MapEntry<String, String> entry in parameters.entries) {
      if (!allowedParameters.contains(entry.key) || !_validValue(entry.value)) return null;
    }
    if (!requiredParameters.every(parameters.containsKey)) return null;
    if (bareQuery) {
      return Uri(scheme: 'https', host: host, path: path, query: Uri.encodeQueryComponent(parameters['text']!));
    }
    return Uri.https(host, path, parameters);
  }

  static final RegExp _control = RegExp(r'[\u0000-\u001f\u007f]');

  static bool _validValue(String value) =>
      value.isNotEmpty && value.length <= kCatalogueDiscoveryValueMaxChars && !_control.hasMatch(value);

  @override
  List<Object?> get props => <Object?>[
        id,
        sourceId,
        host,
        path,
        families,
        allowedParameters,
        requiredParameters,
        bareQuery,
        stopsOnAnyNon200,
        answerStatuses,
      ];
}

/// The owner's clearance, one operation at a time. Nothing is cleared by
/// default, and a clearance of one operation says nothing about another,
/// whatever the orbit providers or the same service have been cleared for.
final class CatalogueSearchClearance {
  /// No operation is cleared.
  const CatalogueSearchClearance.none() : _ids = const <String>{};

  /// Clears exactly the named operations. A name no operation has is ignored.
  CatalogueSearchClearance.of(Iterable<String> operationIds) : _ids = Set<String>.unmodifiable(operationIds);

  final Set<String> _ids;

  bool allows(CatalogueSearchOperation operation) => _ids.contains(operation.id);

  /// The cleared operation names, sorted.
  List<String> get cleared => _ids.toList()..sort();
}

/// Why an operation can or cannot be used now, in the order it is decided.
enum CatalogueSearchAvailability {
  available,

  /// The owner has not cleared the operation, or the contact string is missing.
  notCleared,

  /// This platform has no live access, such as the web.
  unsupportedPlatform,

  /// The service stopped after a refusal; no request is made.
  stopped,

  /// The service is waiting after a failure; no request is made.
  backingOff,
}

/// The owner of one exchange's cancellation. Cancelling it removes the exchange
/// from the queue if it has not started, and aborts its own connection if it
/// has.
final class CatalogueSearchCancellation {
  CatalogueSearchCancellation();

  /// A cancellation that follows [token]: a superseded search cancels the
  /// token, and with it every exchange that adopted it.
  factory CatalogueSearchCancellation.of(CatalogueCancelToken token) {
    final CatalogueSearchCancellation cancellation = CatalogueSearchCancellation();
    token.onCancel(cancellation.cancel);
    return cancellation;
  }

  final Completer<void> _cancelled = Completer<void>();
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled.isCompleted;

  /// Completes when [cancel] is called.
  Future<void> get whenCancelled => _cancelled.future;

  /// Runs [listener] when cancelled (at once if it already is).
  void onCancel(void Function() listener) {
    if (isCancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    if (isCancelled) return;
    _cancelled.complete();
    final List<void Function()> run = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final void Function() listener in run) {
      listener();
    }
  }
}

/// What one exchange came to.
enum CatalogueSearchExchangeOutcome {
  /// A status came back. Only status 200, or a status the operation declares as
  /// an ordinary answer, carries a body.
  answered,

  /// Not cleared: no connection was opened.
  notCleared,

  /// The operation is not registered, or a parameter is not allowed: no
  /// connection was opened.
  invalidRequest,

  /// This platform has no live access: no connection was opened.
  unsupportedPlatform,

  /// The service is stopped: no connection was opened.
  stopped,

  /// The service is waiting after a failure: no connection was opened.
  backingOff,

  /// The service's own record says this object was asked for inside its update
  /// interval (CelesTrak SATCAT, once in 12 hours): no connection was opened.
  cadenceWait,

  /// The service's own record of earlier requests cannot be read or written, so
  /// no request may leave: no connection was opened.
  policyUnavailable,

  /// The owner cancelled it, in the queue or on the wire.
  cancelled,

  timeout,
  offline,

  /// The answer began and did not finish.
  interrupted,

  /// The body passed the byte limit.
  tooLarge,
}

/// The settled result of one exchange. It never carries an address, a header
/// or a parameter, and [toString] holds the outcome and status only.
final class CatalogueSearchExchange {
  const CatalogueSearchExchange._(
    this.outcome, {
    this.status,
    this.body,
    this.retryAfter,
    this.dispatched = false,
  });

  final CatalogueSearchExchangeOutcome outcome;

  /// The HTTP status the service sent, when one was seen, even if the exchange
  /// was then cancelled.
  final int? status;

  /// Present only for status 200, or for a status the operation declares as an
  /// ordinary answer ([CatalogueSearchOperation.answerStatuses]).
  final Uint8List? body;

  /// The service's stated wait, when it gave one.
  final Duration? retryAfter;

  /// Whether a connection was opened for it. Refused and queue-cancelled
  /// exchanges never were.
  final bool dispatched;

  /// The bytes this exchange transferred, which count towards the 100 KB of the
  /// whole search.
  int get bytes => body?.length ?? 0;

  /// The status of the source this exchange gives when there is nothing to
  /// parse: pending for a cancelled exchange (its answer is dropped), the
  /// visibly unavailable states for a refused or failed one, and null for a
  /// status 200 answer, which the adapter reads. Never a miss.
  CatalogueSearchSourceResult? statusResult(String sourceId, CatalogueSearchQuery query) {
    CatalogueSearchSourceResult status(CatalogueSourceState state, FailureReason? reason) =>
        catalogueSourceStatus(sourceId, query, state, reason: reason);
    switch (outcome) {
      case CatalogueSearchExchangeOutcome.answered:
        if (this.status == 200) return null;
        return this.status == 429
            ? status(CatalogueSourceState.rateLimited, FailureReason.rateLimited)
            : status(CatalogueSourceState.unavailable, FailureReason.providerUnavailable);
      case CatalogueSearchExchangeOutcome.notCleared:
        return status(CatalogueSourceState.unavailable, FailureReason.denied);
      case CatalogueSearchExchangeOutcome.invalidRequest:
      case CatalogueSearchExchangeOutcome.unsupportedPlatform:
        return status(CatalogueSourceState.unsupported, FailureReason.unsupportedRequest);
      case CatalogueSearchExchangeOutcome.stopped:
      case CatalogueSearchExchangeOutcome.backingOff:
      case CatalogueSearchExchangeOutcome.cadenceWait:
        return status(CatalogueSourceState.rateLimited, FailureReason.rateLimited);
      case CatalogueSearchExchangeOutcome.policyUnavailable:
        return status(CatalogueSourceState.unavailable, FailureReason.providerUnavailable);
      case CatalogueSearchExchangeOutcome.cancelled:
        return status(CatalogueSourceState.pending, null);
      case CatalogueSearchExchangeOutcome.timeout:
        return status(CatalogueSourceState.timeout, FailureReason.timeout);
      case CatalogueSearchExchangeOutcome.offline:
        return status(CatalogueSourceState.unavailable, FailureReason.offline);
      case CatalogueSearchExchangeOutcome.interrupted:
        return status(CatalogueSourceState.unavailable, FailureReason.providerUnavailable);
      case CatalogueSearchExchangeOutcome.tooLarge:
        return status(CatalogueSourceState.invalidResponse, FailureReason.malformedResponse);
    }
  }

  @override
  String toString() => 'CatalogueSearchExchange(${outcome.name}${status == null ? '' : ', HTTP $status'})';
}

/// What a service's own durable record decides before one exchange leaves.
final class CatalogueServiceAdmission {
  const CatalogueServiceAdmission._(this._kind, [this.status = 0]);

  /// The service is stopped by a status it sent earlier, possibly before this
  /// run of the app ([status] is 0 when the record cannot say which).
  const CatalogueServiceAdmission.stopped(int status) : this._(_Kind.stopped, status);

  /// A request may leave. The record has already counted it.
  static const CatalogueServiceAdmission proceed = CatalogueServiceAdmission._(_Kind.proceed);

  /// The service is waiting after a failure that gave no answer.
  static const CatalogueServiceAdmission backingOff = CatalogueServiceAdmission._(_Kind.backingOff);

  /// This object was asked for inside the service's update interval.
  static const CatalogueServiceAdmission cadenceWait = CatalogueServiceAdmission._(_Kind.cadenceWait);

  /// The record cannot be read or written, so nothing may be sent.
  static const CatalogueServiceAdmission policyUnavailable = CatalogueServiceAdmission._(_Kind.policyUnavailable);

  final _Kind _kind;

  /// The status a stop was made on; 0 when none applies or it is unknown.
  final int status;
}

enum _Kind { proceed, stopped, backingOff, cadenceWait, policyUnavailable }

/// A service's own durable policy record, consulted by the gate for every
/// exchange of that service. For CelesTrak it is the record the orbit client
/// keeps (the stop, and when each catalogue number was last asked for), so a
/// search, an element refresh and the Sky Map are one client of one policy.
abstract interface class ICatalogueServicePolicy {
  /// Decides at the exchange's turn, before any connection opens, and counts the
  /// request it allows. [parameters] are the exchange's own.
  Future<CatalogueServiceAdmission> admit(CatalogueSearchOperation operation, Map<String, String> parameters);

  /// Records a status the service sent, whatever happened to the exchange after
  /// it (finished, failed or cancelled). Durable before it completes.
  Future<void> reportStatus(CatalogueSearchOperation operation, Map<String, String> parameters, int status);

  /// Records a request that got no status: offline (a connection was tried and
  /// failed) before any answer is not counted, a timeout or a broken answer is.
  Future<void> reportNoAnswer(CatalogueSearchOperation operation, Map<String, String> parameters, OrbitTransportFault fault);

  /// A request the record counted at [admit] never left, because its owner
  /// cancelled first. The record forgets it. It is no evidence about the network,
  /// so no wait starts and no failure is recorded.
  Future<void> reportNotSent(CatalogueSearchOperation operation, Map<String, String> parameters);
}

final class _Job {
  _Job(this.operation, this.uri, this.cancellation, this.maxBytes, this.timeout, this.parameters) : external = null;

  /// A turn in the service's queue for a client that makes its own request,
  /// such as the orbit client: it waits for the open request to finish and holds
  /// the service until [external] settles. It has no address and cannot be cancelled.
  _Job.turn(this.operation, Future<void> Function() this.external)
      : uri = Uri(),
        cancellation = CatalogueSearchCancellation(),
        maxBytes = 0,
        timeout = Duration.zero,
        parameters = const <String, String>{};

  final CatalogueSearchOperation operation;
  final Uri uri;
  final CatalogueSearchCancellation cancellation;
  final int maxBytes;
  final Duration timeout;
  final Map<String, String> parameters;
  final Future<void> Function()? external;
  final Completer<CatalogueSearchExchange> completer = Completer<CatalogueSearchExchange>();
}

/// One service's queue and policy record.
final class _Service {
  final Queue<_Job> queue = Queue<_Job>();
  bool running = false;
  int? stoppedStatus;
  DateTime? blockedUntil;
  int serverFailures = 0;
  int transportFailures = 0;
}

/// The fixed discovery operations and the one gate every exchange passes.
///
/// One request is open at a time per service; the next waits in its queue. A
/// status that was seen always counts towards the service's stop and cadence,
/// whether the exchange then finished, failed or was cancelled.
final class CatalogueSearchProviderRegistry {
  CatalogueSearchProviderRegistry({
    required IDiscoveryProviderTransport transport,
    CatalogueSearchClearance clearance = const CatalogueSearchClearance.none(),
    String? userAgent,
    String? Function()? userAgentSource,
    DateTime Function()? now,
    Duration timeout = kCatalogueDiscoveryTimeout,
    void Function(String sourceId, int status)? onStatus,
    Map<String, ICatalogueServicePolicy> policies = const <String, ICatalogueServicePolicy>{},
  })  : _transport = transport,
        _clearance = clearance,
        _fixedUserAgent = OrbitProviderAccess.from(sourceApproved: true, userAgent: userAgent ?? '').userAgent,
        _userAgentSource = userAgentSource,
        _now = now ?? DateTime.now,
        _timeout = timeout,
        _onStatus = onStatus,
        _policies = Map<String, ICatalogueServicePolicy>.unmodifiable(policies);

  /// Sesame name resolution for stars and deep-sky objects (CDS).
  static const CatalogueSearchOperation sesameName = CatalogueSearchOperation(
    id: 'sesame_name',
    sourceId: 'sesame',
    label: 'Sesame',
    host: 'cds.unistra.fr',
    path: '/cgi-bin/nph-sesame/-oI/SNV',
    families: <ObjectFamily>{ObjectFamily.star, ObjectFamily.deepSky},
    allowedParameters: <String>{'text'},
    requiredParameters: <String>{'text'},
    bareQuery: true,
  );

  /// Sesame resolution of an explicit M, NGC, IC, PGC or HIP designation. A
  /// separate operation from the name search, so it is cleared on its own.
  static const CatalogueSearchOperation sesameDesignation = CatalogueSearchOperation(
    id: 'sesame_designation',
    sourceId: 'sesame',
    label: 'Sesame',
    host: 'cds.unistra.fr',
    path: '/cgi-bin/nph-sesame/-oI/SNV',
    families: <ObjectFamily>{ObjectFamily.star, ObjectFamily.deepSky},
    allowedParameters: <String>{'text'},
    requiredParameters: <String>{'text'},
    bareQuery: true,
  );

  /// An exact Gaia DR3 source id through VizieR (I/355/gaiadr3).
  static const CatalogueSearchOperation vizierGaiaDr3 = CatalogueSearchOperation(
    id: 'vizier_gaia_dr3',
    sourceId: 'vizier_gaia_dr3',
    label: 'VizieR',
    host: 'tapvizier.cds.unistra.fr',
    path: '/TAPVizieR/tap/sync',
    families: <ObjectFamily>{ObjectFamily.star},
    allowedParameters: <String>{'request', 'lang', 'format', 'query'},
    requiredParameters: <String>{'request', 'lang', 'format', 'query'},
  );

  /// An exact Gaia DR3 source id through the ESA archive, the backup.
  static const CatalogueSearchOperation esaGaiaDr3 = CatalogueSearchOperation(
    id: 'esa_gaia_dr3',
    sourceId: 'esa_gaia_dr3',
    label: 'the ESA Gaia archive',
    host: 'gea.esac.esa.int',
    path: '/tap-server/tap/sync',
    families: <ObjectFamily>{ObjectFamily.star},
    allowedParameters: <String>{'REQUEST', 'LANG', 'FORMAT', 'QUERY'},
    requiredParameters: <String>{'REQUEST', 'LANG', 'FORMAT', 'QUERY'},
  );

  /// One exact small body, by designation or SPK ID (JPL SBDB).
  static const CatalogueSearchOperation jplSbdbExact = CatalogueSearchOperation(
    id: 'jpl_sbdb_exact',
    sourceId: 'jpl_sbdb',
    label: 'JPL',
    host: 'ssd-api.jpl.nasa.gov',
    path: '/sbdb.api',
    families: <ObjectFamily>{ObjectFamily.smallBody},
    allowedParameters: <String>{'des', 'spk', 'full-prec', 'alt-des'},
    answerStatuses: <int>{300},
  );

  /// A small-body name search (JPL SBDB `sstr`), asked only after the person
  /// chose Small bodies.
  static const CatalogueSearchOperation jplSbdbName = CatalogueSearchOperation(
    id: 'jpl_sbdb_name',
    sourceId: 'jpl_sbdb',
    label: 'JPL',
    host: 'ssd-api.jpl.nasa.gov',
    path: '/sbdb.api',
    families: <ObjectFamily>{ObjectFamily.smallBody},
    allowedParameters: <String>{'sstr', 'full-prec', 'alt-des'},
    requiredParameters: <String>{'sstr'},
    answerStatuses: <int>{300},
  );

  /// A comet or asteroid's altitude and azimuth for one place over an interval (JPL Horizons), asked only for an
  /// object whose SBDB orbit is too far from the date for the device's own two-body model. It belongs to the same
  /// JPL queue and wait as the SBDB operations: JPL asks for serial requests.
  static const CatalogueSearchOperation jplHorizons = CatalogueSearchOperation(
    id: 'jpl_horizons_ephemeris',
    sourceId: 'jpl_sbdb',
    label: 'JPL',
    host: 'ssd.jpl.nasa.gov',
    path: '/api/horizons.api',
    families: <ObjectFamily>{ObjectFamily.smallBody},
    allowedParameters: <String>{
      'format',
      'COMMAND',
      'OBJ_DATA',
      'MAKE_EPHEM',
      'EPHEM_TYPE',
      'CENTER',
      'SITE_COORD',
      'START_TIME',
      'STOP_TIME',
      'STEP_SIZE',
      'QUANTITIES',
      'ANG_FORMAT',
      'CSV_FORMAT',
    },
    requiredParameters: <String>{
      'format',
      'COMMAND',
      'MAKE_EPHEM',
      'EPHEM_TYPE',
      'CENTER',
      'SITE_COORD',
      'START_TIME',
      'STOP_TIME',
      'STEP_SIZE',
      'QUANTITIES',
    },
  );

  /// One exact SATCAT record by catalogue number (CelesTrak).
  static const CatalogueSearchOperation celestrakSatcatExact = CatalogueSearchOperation(
    id: 'celestrak_satcat_exact',
    sourceId: 'celestrak_satcat',
    label: 'CelesTrak',
    host: 'celestrak.org',
    path: '/satcat/records.php',
    families: <ObjectFamily>{ObjectFamily.artificialSatellite},
    allowedParameters: <String>{'CATNR', 'FORMAT'},
    requiredParameters: <String>{'CATNR', 'FORMAT'},
    stopsOnAnyNon200: true,
  );

  /// A SATCAT name search, asked only after the person chose Satellites.
  static const CatalogueSearchOperation celestrakSatcatName = CatalogueSearchOperation(
    id: 'celestrak_satcat_name',
    sourceId: 'celestrak_satcat',
    label: 'CelesTrak',
    host: 'celestrak.org',
    path: '/satcat/records.php',
    families: <ObjectFamily>{ObjectFamily.artificialSatellite},
    allowedParameters: <String>{'NAME', 'FORMAT', 'MAX'},
    requiredParameters: <String>{'NAME', 'FORMAT'},
    stopsOnAnyNon200: true,
  );

  /// Every registered operation. There is no other way to reach a service.
  static const List<CatalogueSearchOperation> operations = <CatalogueSearchOperation>[
    sesameName,
    sesameDesignation,
    vizierGaiaDr3,
    esaGaiaDr3,
    jplSbdbExact,
    jplSbdbName,
    jplHorizons,
    celestrakSatcatExact,
    celestrakSatcatName,
  ];

  final IDiscoveryProviderTransport _transport;
  final CatalogueSearchClearance _clearance;
  final String? _fixedUserAgent;

  /// Where the contact string comes from when it is not known at construction (the app version is read
  /// asynchronously). It is asked when a request is about to leave, so the registry is built once and never
  /// rebuilt, which would rebuild every orbit client that shares its queue.
  final String? Function()? _userAgentSource;

  /// The approved contact string, or null while there is none (nothing is asked without one).
  String? get _userAgent =>
      _fixedUserAgent ?? OrbitProviderAccess.from(sourceApproved: true, userAgent: _userAgentSource?.call() ?? '').userAgent;
  final DateTime Function() _now;
  final Duration _timeout;
  final void Function(String sourceId, int status)? _onStatus;

  /// A service's durable policy record by source id; absent for a service that
  /// keeps its waits in memory.
  final Map<String, ICatalogueServicePolicy> _policies;
  final Map<String, _Service> _services = <String, _Service>{};

  _Service _service(String sourceId) => _services.putIfAbsent(sourceId, _Service.new);

  /// The registered operation named [id], or null.
  static CatalogueSearchOperation? operation(String id) {
    for (final CatalogueSearchOperation candidate in operations) {
      if (candidate.id == id) return candidate;
    }
    return null;
  }

  bool _registered(CatalogueSearchOperation operation) => operations.contains(operation);

  /// Whether [operation] can be used now, and if not, why. It decides nothing
  /// by itself: every exchange runs the same checks.
  CatalogueSearchAvailability availabilityOf(CatalogueSearchOperation operation) {
    if (!_clearance.allows(operation) || _userAgent == null) return CatalogueSearchAvailability.notCleared;
    if (!_transport.isSupported) return CatalogueSearchAvailability.unsupportedPlatform;
    final _Service service = _service(operation.sourceId);
    if (service.stoppedStatus != null) return CatalogueSearchAvailability.stopped;
    final DateTime? blocked = service.blockedUntil;
    if (blocked != null && _now().isBefore(blocked)) return CatalogueSearchAvailability.backingOff;
    return CatalogueSearchAvailability.available;
  }

  /// The status that shows [operation]'s service as visibly unavailable, or
  /// null when it is available. Never a miss.
  CatalogueSearchSourceResult? unavailableResult(CatalogueSearchOperation operation, CatalogueSearchQuery query) =>
      switch (availabilityOf(operation)) {
        CatalogueSearchAvailability.available => null,
        CatalogueSearchAvailability.notCleared =>
          catalogueSourceStatus(operation.sourceId, query, CatalogueSourceState.unavailable, reason: FailureReason.denied),
        CatalogueSearchAvailability.unsupportedPlatform =>
          catalogueSourceStatus(operation.sourceId, query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest),
        CatalogueSearchAvailability.stopped || CatalogueSearchAvailability.backingOff =>
          catalogueSourceStatus(operation.sourceId, query, CatalogueSourceState.rateLimited, reason: FailureReason.rateLimited),
      };

  /// The HTTP status a service has stopped on, or null.
  int? stoppedStatusOf(String sourceId) => _services[sourceId]?.stoppedStatus;

  /// Lifts the stop this process holds for [sourceId], after the service's own
  /// record has been cleared by a written finding. Nothing else lifts it.
  void liftStop(String sourceId) => _services[sourceId]?.stoppedStatus = null;

  CatalogueSearchExchange? _refusal(CatalogueSearchOperation operation) {
    switch (availabilityOf(operation)) {
      case CatalogueSearchAvailability.available:
        return null;
      case CatalogueSearchAvailability.notCleared:
        return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.notCleared);
      case CatalogueSearchAvailability.unsupportedPlatform:
        return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.unsupportedPlatform);
      case CatalogueSearchAvailability.stopped:
        return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.stopped);
      case CatalogueSearchAvailability.backingOff:
        return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.backingOff);
    }
  }

  /// Runs one exchange for [operation] with [parameters].
  ///
  /// Refused, uncleared and already-cancelled exchanges settle at once and open
  /// no connection. Otherwise the exchange waits in its service's queue (one
  /// request open at a time), and a cancellation while it waits removes it
  /// without a request. [maxBytes] may lower the response limit, never raise it.
  Future<CatalogueSearchExchange> exchange(
    CatalogueSearchOperation operation,
    Map<String, String> parameters, {
    required CatalogueSearchCancellation cancellation,
    int? maxBytes,
  }) {
    if (cancellation.isCancelled) {
      return Future<CatalogueSearchExchange>.value(const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cancelled));
    }
    // Clearance comes first: an uncleared operation is not even inspected.
    final CatalogueSearchExchange? refused = _refusal(operation);
    if (refused != null) return Future<CatalogueSearchExchange>.value(refused);
    final Uri? uri = _registered(operation) ? operation.uriFor(parameters) : null;
    if (uri == null) {
      return Future<CatalogueSearchExchange>.value(const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.invalidRequest));
    }
    final int limit = maxBytes == null || maxBytes > kCatalogueDiscoveryResponseMaxBytes
        ? kCatalogueDiscoveryResponseMaxBytes
        : maxBytes;
    final _Job job = _Job(operation, uri, cancellation, limit, _timeout, Map<String, String>.unmodifiable(parameters));
    final _Service service = _service(operation.sourceId);
    service.queue.add(job);
    cancellation.onCancel(() {
      // Only a job still waiting is removed here; a running one is aborted by its transport.
      if (service.queue.remove(job) && !job.completer.isCompleted) {
        job.completer.complete(const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cancelled));
      }
    });
    _pump(service);
    return job.completer.future;
  }

  /// Runs [task] as one turn of [operation]'s service, after every request ahead
  /// of it and before every request behind it, so a client that makes its own
  /// request (the orbit client) and the discovery adapters share one serial
  /// queue. A task that throws still releases the service and its error reaches
  /// the caller. The turn is not gated: the caller has its own approval.
  Future<T> runExclusive<T>(CatalogueSearchOperation operation, Future<T> Function() task) {
    final Completer<T> done = Completer<T>();
    final _Service service = _service(operation.sourceId);
    service.queue.add(_Job.turn(operation, () async {
      try {
        done.complete(await task());
      } on Object catch (error, stack) {
        done.completeError(error, stack);
      }
    }));
    _pump(service);
    return done.future;
  }

  /// When the wait of [sourceId]'s service ends, or null when none applies now.
  /// A client that shares the service checks it before it asks. [at] is that
  /// client's own reading of the time, so it compares like with like.
  DateTime? blockedUntilOf(String sourceId, {DateTime? at}) {
    final DateTime? until = _services[sourceId]?.blockedUntil;
    return until != null && (at ?? _now()).isBefore(until) ? until : null;
  }

  void _pump(_Service service) {
    if (service.running || service.queue.isEmpty) return;
    service.running = true;
    final _Job job = service.queue.removeFirst();
    final Future<void> Function()? turn = job.external;
    if (turn != null) {
      unawaited(turn().whenComplete(() {
        service.running = false;
        scheduleMicrotask(() => _pump(service));
      }));
      return;
    }
    unawaited(_run(job).then<void>((CatalogueSearchExchange result) {
      if (!job.completer.isCompleted) job.completer.complete(result);
    }).whenComplete(() {
      service.running = false;
      scheduleMicrotask(() => _pump(service));
    }));
  }

  /// Runs a policy call whose failure must not decide the exchange: the policy
  /// keeps what it could not write in memory.
  static Future<void> _quietly(Future<void> Function() call) async {
    try {
      await call();
    } on Object {
      // The exchange's own outcome stands.
    }
  }

  Future<CatalogueSearchExchange> _run(_Job job) async {
    // Re-checked at its turn: it may have been cancelled, or the service may
    // have stopped, while it waited.
    if (job.cancellation.isCancelled) {
      return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cancelled);
    }
    final CatalogueSearchExchange? refused = _refusal(job.operation);
    if (refused != null) return refused;
    final ICatalogueServicePolicy? policy = _policies[job.operation.sourceId];
    if (policy != null) {
      // The service's own durable record decides first, and counts the request it allows.
      CatalogueServiceAdmission admission;
      try {
        admission = await policy.admit(job.operation, job.parameters);
      } on Object {
        admission = CatalogueServiceAdmission.policyUnavailable;
      }
      switch (admission._kind) {
        case _Kind.proceed:
          break;
        case _Kind.stopped:
          // A stop made before this run holds here too, queued exchanges included.
          _service(job.operation.sourceId).stoppedStatus ??= admission.status;
          return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.stopped);
        case _Kind.backingOff:
          return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.backingOff);
        case _Kind.cadenceWait:
          return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cadenceWait);
        case _Kind.policyUnavailable:
          return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.policyUnavailable);
      }
      if (job.cancellation.isCancelled) {
        // Counted but never sent: the record forgets it and starts no wait. A cancel is not an outage.
        await _quietly(() => policy.reportNotSent(job.operation, job.parameters));
        return const CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cancelled);
      }
    }
    int? settled;
    bool waitStated = false;
    // Records the policy writes made while the exchange runs, so none is lost to a cancellation.
    final List<Future<void>> accounting = <Future<void>>[];

    /// Records the status of this exchange once: one notification, one step of
    /// the failure ladder and one policy write, however many times it is told.
    /// The first call to carry a stated wait sets it, also when an earlier call
    /// carried the status alone: the transport reports the status with the wait
    /// as the headers arrive, and the response repeats both afterwards.
    void settle(int status, Duration? retryAfter) {
      final Duration? stated = retryAfter != null && retryAfter > Duration.zero ? retryAfter : null;
      if (settled == null) {
        settled = status;
        waitStated = stated != null;
        _recordStatus(job.operation, status, retryAfter: stated);
        if (policy != null) accounting.add(_quietly(() => policy.reportStatus(job.operation, job.parameters, status)));
        return;
      }
      if (settled == status && stated != null && !waitStated) {
        waitStated = true;
        _refineWait(job.operation, status, stated);
      }
    }

    void noAnswer(OrbitTransportFault fault) {
      if (policy != null && settled == null) {
        accounting.add(_quietly(() => policy.reportNoAnswer(job.operation, job.parameters, fault)));
      }
    }

    void recordTransportFailure() {
      final int? status = settled;
      // A failure status has already established the service wait or stop.
      if (status == null || status == 200 || job.operation.answerStatuses.contains(status)) {
        _recordTransportFailure(job.operation);
      }
    }

    try {
      final OrbitHttpResponse response = await _transport.discover(
        job.uri,
        userAgent: _userAgent!,
        timeout: job.timeout,
        maxBytes: job.maxBytes,
        abortTrigger: job.cancellation.whenCancelled,
        onStatus: (int status, [Duration? wait]) => settle(status, wait),
      );
      settle(response.status, response.retryAfter);
      return CatalogueSearchExchange._(
        CatalogueSearchExchangeOutcome.answered,
        status: response.status,
        body: response.body,
        retryAfter: response.retryAfter,
        dispatched: true,
      );
    } on DiscoveryCancelled catch (cancelled) {
      final int? seen = cancelled.observedStatus ?? settled;
      if (seen != null) settle(seen, null);
      return CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.cancelled, status: seen, dispatched: true);
    } on OrbitTransportException catch (error) {
      final int? seen = error.observedStatus ?? settled;
      if (seen != null) settle(seen, null);
      final CatalogueSearchExchangeOutcome outcome = switch (error.fault) {
        OrbitTransportFault.unsupported => CatalogueSearchExchangeOutcome.unsupportedPlatform,
        OrbitTransportFault.offline => CatalogueSearchExchangeOutcome.offline,
        OrbitTransportFault.timeout => CatalogueSearchExchangeOutcome.timeout,
        OrbitTransportFault.interrupted => CatalogueSearchExchangeOutcome.interrupted,
        OrbitTransportFault.tooLarge => CatalogueSearchExchangeOutcome.tooLarge,
      };
      if (error.fault != OrbitTransportFault.unsupported && error.fault != OrbitTransportFault.tooLarge) {
        recordTransportFailure();
      }
      if (seen == null) noAnswer(error.fault);
      return CatalogueSearchExchange._(outcome, status: seen, dispatched: error.fault != OrbitTransportFault.unsupported);
    } on Object {
      // The error may carry the address; only its kind survives.
      recordTransportFailure();
      noAnswer(OrbitTransportFault.interrupted);
      return CatalogueSearchExchange._(CatalogueSearchExchangeOutcome.interrupted, status: settled, dispatched: true);
    } finally {
      if (accounting.isNotEmpty) await Future.wait(accounting);
    }
  }

  /// Records a status the service sent. Public so the clients that share a
  /// service (the orbit clients) can feed it: the wait it starts, or the stop,
  /// applies to every exchange of that service.
  ///
  /// [retryAfter] is the wait the service stated, when it stated one. It replaces
  /// the generic 1, 2, 4 minute step, up to 24 hours; a zero or negative value is
  /// not a stated wait. The exchange path reaches the same rule through
  /// [exchange]: the transport reports the stated wait with the status as the
  /// headers arrive, so it holds even when the exchange is cancelled right after.
  ///
  /// [at] is the reporting client's own reading of the time: a wait it starts
  /// runs from there, so a client with its own clock stays consistent with itself.
  void recordStatus(CatalogueSearchOperation operation, int status, {Duration? retryAfter, DateTime? at}) =>
      _recordStatus(operation, status, retryAfter: retryAfter, at: at);

  void _recordStatus(CatalogueSearchOperation operation, int status, {Duration? retryAfter, DateTime? at}) {
    final _Service service = _service(operation.sourceId);
    _onStatus?.call(operation.sourceId, status);
    if (status == 200 || operation.answerStatuses.contains(status)) {
      service
        ..serverFailures = 0
        ..transportFailures = 0
        ..blockedUntil = null;
      return;
    }
    service.transportFailures = 0;
    if (operation.stopsOnAnyNon200) {
      // A stop is for the rest of the run: nothing lifts it here, and a screen offers no Retry.
      service.stoppedStatus ??= status;
      return;
    }
    service.serverFailures++;
    // 1, 2, 4 minutes up to an hour; a 403 waits an hour; a stated wait is honoured up to a day.
    Duration wait = status == 403
        ? const Duration(hours: 1)
        : Duration(minutes: _doubling(service.serverFailures, 60));
    if (retryAfter != null && retryAfter > Duration.zero) wait = _capped(retryAfter);
    service.blockedUntil = (at ?? _now()).add(wait);
  }

  /// A stated wait that arrives after the status was recorded replaces the
  /// generic step it started, for a status that starts a wait at all: not a 200,
  /// not an answer of the operation and not a status that stops the service.
  /// It records nothing else: no notification and no further step of the ladder.
  void _refineWait(CatalogueSearchOperation operation, int status, Duration stated) {
    if (status == 200 || operation.answerStatuses.contains(status) || operation.stopsOnAnyNon200) return;
    _service(operation.sourceId).blockedUntil = _now().add(_capped(stated));
  }

  /// A stated wait is honoured up to a day.
  static Duration _capped(Duration wait) => wait > const Duration(hours: 24) ? const Duration(hours: 24) : wait;

  /// Records a failure that gave no status (no connection, a timeout, a broken
  /// answer). Public for the same reason as [recordStatus].
  void recordTransportFailure(CatalogueSearchOperation operation, {DateTime? at}) =>
      _recordTransportFailure(operation, at: at);

  void _recordTransportFailure(CatalogueSearchOperation operation, {DateTime? at}) {
    final _Service service = _service(operation.sourceId);
    service.transportFailures++;
    // 5, 10, 20 seconds up to 15 minutes.
    final int seconds = 5 * _doubling(service.transportFailures, 180);
    service.blockedUntil = (at ?? _now()).add(Duration(seconds: seconds));
  }

  /// 1, 2, 4 ... for the n-th failure, at most [cap].
  static int _doubling(int failures, int cap) {
    int value = 1;
    for (int i = 1; i < failures && value < cap; i++) {
      value *= 2;
    }
    return value > cap ? cap : value;
  }
}
