// The device's only route to the two orbit providers, and the typed outcomes
// both clients return (docs/orbit-provider-contracts.md). The same native
// transport also carries the catalogue discovery operations, which reach their
// own fixed hosts through [IDiscoveryProviderTransport] and can be aborted.
// Nothing here hosts, mirrors or relays provider data.
import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';

/// The owner's clearance for one provider and the contact string sent to it.
/// Without both, a client makes no request.
final class OrbitProviderAccess {
  const OrbitProviderAccess.denied() : userAgent = null;

  const OrbitProviderAccess._(String this.userAgent);

  /// Denied unless the source is approved and [userAgent] is exactly the
  /// approved product, version and public project address. A string carrying
  /// anything else, such as an email address, is refused.
  factory OrbitProviderAccess.from({required bool sourceApproved, required String userAgent}) =>
      sourceApproved && _approved.hasMatch(userAgent)
          ? OrbitProviderAccess._(userAgent)
          : const OrbitProviderAccess.denied();

  static final RegExp _approved =
      RegExp(r'^Astr/\d+\.\d+\.\d+(\+\d+)? \(https://github\.com/vansh-fyi/Astr\)$');

  static String userAgentFor(String appVersion) => 'Astr/$appVersion (https://github.com/vansh-fyi/Astr)';

  /// Null when denied.
  final String? userAgent;
}

/// The longest wait a Retry-After header can state before it is clamped, so a
/// hostile value can neither overflow a [Duration] nor go negative.
const Duration kMaxStatedRetryAfter = Duration(days: 7);

final RegExp _retryAfterSeconds = RegExp(r'^[0-9]+$');

final RegExp _retryAfterDate = RegExp(
  '^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), ([0-9]{2}) (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) '
  r'([0-9]{4}) ([0-9]{2}):([0-9]{2}):([0-9]{2}) GMT$',
);

const List<String> _retryAfterMonths = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Reads a Retry-After header: whole seconds, or an HTTP date (IMF-fixdate,
/// such as `Wed, 21 Oct 2026 07:28:00 GMT`) taken as the time from [now].
///
/// Returns null when no wait is stated: no header, a zero, a date that is not in
/// the future, a sign, a fraction, an exponent, a list, an obsolete date form or
/// anything else. A null never shortens a back-off, because the caller then
/// applies its own generic step. A value over [kMaxStatedRetryAfter] is clamped
/// to it. Never throws and never returns a zero or negative [Duration].
Duration? parseRetryAfter(String? text, {required DateTime now}) {
  if (text == null) return null;
  final String value = text.trim();
  if (value.isEmpty) return null;
  if (_retryAfterSeconds.hasMatch(value)) {
    final String significant = value.replaceFirst(RegExp('^0+'), '');
    if (significant.isEmpty) return null; // a stated zero is not a wait
    // Ten digits already exceed the clamp; a longer run is clamped without being parsed.
    if (significant.length > 10) return kMaxStatedRetryAfter;
    final int seconds = int.parse(significant);
    final Duration wait = Duration(seconds: seconds);
    return wait > kMaxStatedRetryAfter ? kMaxStatedRetryAfter : wait;
  }
  final RegExpMatch? match = _retryAfterDate.firstMatch(value);
  if (match == null) return null;
  final int year = int.parse(match.group(4)!);
  final int month = _retryAfterMonths.indexOf(match.group(3)!) + 1;
  final int day = int.parse(match.group(2)!);
  final int hour = int.parse(match.group(5)!);
  final int minute = int.parse(match.group(6)!);
  final int second = int.parse(match.group(7)!);
  final DateTime date = DateTime.utc(year, month, day, hour, minute, second);
  // DateTime rolls an impossible day or hour over; read it back to refuse that.
  if (date.year != year ||
      date.month != month ||
      date.day != day ||
      date.hour != hour ||
      date.minute != minute ||
      date.second != second) {
    return null;
  }
  final Duration wait = date.difference(now.toUtc());
  if (wait <= Duration.zero) return null;
  return wait > kMaxStatedRetryAfter ? kMaxStatedRetryAfter : wait;
}

/// Why no HTTP status was obtained, or why the body was dropped.
enum OrbitTransportFault {
  /// This platform or address has no live access.
  unsupported,

  /// For discovery, the transport determined the request did not reach the network.
  offline,

  timeout,

  /// The exchange failed during or after sending, possibly before headers.
  interrupted,

  /// The body is over the caller's limit.
  tooLarge,
}

final class OrbitTransportException implements Exception {
  const OrbitTransportException(this.fault, {this.observedStatus});

  final OrbitTransportFault fault;

  /// The HTTP status the service had already sent when the exchange ended
  /// without a usable answer, or null. A status that was seen still counts for
  /// a service's stop and cadence, however the exchange ended.
  final int? observedStatus;

  @override
  String toString() => 'OrbitTransportException: ${fault.name}';
}

final class OrbitHttpResponse {
  const OrbitHttpResponse(this.status, {this.body, this.retryAfter});

  final int status;

  /// Read only for status 200 (and, for a discovery request, for 300, which JPL
  /// answers with the list of the objects a search matched).
  final Uint8List? body;

  /// The server's stated wait, when it gave one as whole seconds or an HTTP date.
  final Duration? retryAfter;
}

/// One bounded GET. Implementations never follow a redirect and never retry.
abstract interface class IOrbitProviderTransport {
  /// False where live provider access does not exist, such as on the web.
  bool get isSupported;

  Future<OrbitHttpResponse> get(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
  });
}

/// The web boundary: there is no live provider access in a browser.
final class UnsupportedOrbitProviderTransport implements IOrbitProviderTransport, IDiscoveryProviderTransport {
  const UnsupportedOrbitProviderTransport();

  @override
  bool get isSupported => false;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
          {required String userAgent, required Duration timeout, required int maxBytes}) async =>
      throw const OrbitTransportException(OrbitTransportFault.unsupported);

  @override
  Future<OrbitHttpResponse> discover(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
    required Future<void> abortTrigger,
    void Function(int status, [Duration? retryAfter])? onStatus,
  }) async =>
      throw const OrbitTransportException(OrbitTransportFault.unsupported);
}

/// The exchange was aborted by its owner. Nothing it received is kept; only the
/// status the service had already sent, if any, is carried so that the service's
/// stop and cadence accounting still sees it.
final class DiscoveryCancelled implements Exception {
  const DiscoveryCancelled({this.observedStatus});

  final int? observedStatus;

  @override
  String toString() => 'DiscoveryCancelled';
}

/// One bounded, abortable GET for a catalogue discovery operation. The address
/// is one the discovery registry built from a registered operation; the
/// transport still refuses any other scheme, port, user information or host.
/// Aborting closes only the connection this call opened.
abstract interface class IDiscoveryProviderTransport {
  /// False where live provider access does not exist, such as on the web.
  bool get isSupported;

  /// [abortTrigger] completes when the owner cancels. [onStatus] is called once
  /// with the HTTP status as soon as the service has sent it, before the body
  /// is read, so a status that was seen is accounted for even if the exchange
  /// is then aborted. Its second argument is the wait the service stated in a
  /// Retry-After header (seconds or an HTTP date), or null when none was stated. Throws [DiscoveryCancelled] on abort and
  /// [OrbitTransportException] for every other failure; neither carries the
  /// address, a header or a body.
  Future<OrbitHttpResponse> discover(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
    required Future<void> abortTrigger,
    void Function(int status, [Duration? retryAfter])? onStatus,
  });
}

/// The native transport: HTTPS to the two provider hosts only, one connection
/// per request, closed afterwards. `dart:io` asks for gzip and unpacks it, so
/// [get]'s byte limit counts unpacked bytes; a declared packed length over the
/// limit is refused before reading.
final class HttpOrbitProviderTransport implements IOrbitProviderTransport, IDiscoveryProviderTransport {
  HttpOrbitProviderTransport({http.Client Function()? createClient, DateTime Function()? now})
      : _createClient = createClient ?? http.Client.new,
        _now = now ?? DateTime.now;

  static const Set<String> hosts = <String>{'ssd-api.jpl.nasa.gov', 'celestrak.org'};

  /// The hosts of the catalogue discovery operations (docs/catalogue-spec.md
  /// section 5). The registry holds the exact host, path and query of each
  /// operation; this is only the transport's own last line of refusal.
  static const Set<String> discoveryHosts = <String>{
    'cds.unistra.fr',
    'tapvizier.cds.unistra.fr',
    'gea.esac.esa.int',
    'ssd-api.jpl.nasa.gov',
    'ssd.jpl.nasa.gov',
    'celestrak.org',
  };

  final http.Client Function() _createClient;
  final DateTime Function() _now;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
  }) async {
    if (uri.scheme != 'https' || !hosts.contains(uri.host) || uri.userInfo.isNotEmpty || uri.port != 443) {
      throw const OrbitTransportException(OrbitTransportFault.unsupported);
    }
    final http.Client client = _createClient();
    bool answered = false;
    Future<OrbitHttpResponse> exchange() async {
      final http.Request request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['User-Agent'] = userAgent;
      final http.StreamedResponse response = await client.send(request);
      answered = true;
      final Duration? retryAfter = parseRetryAfter(response.headers['retry-after'], now: _now());
      if (response.statusCode != 200) return OrbitHttpResponse(response.statusCode, retryAfter: retryAfter);
      if ((response.contentLength ?? 0) > maxBytes) {
        throw const OrbitTransportException(OrbitTransportFault.tooLarge);
      }
      final BytesBuilder body = BytesBuilder(copy: false);
      await for (final List<int> chunk in response.stream) {
        body.add(chunk);
        if (body.length > maxBytes) throw const OrbitTransportException(OrbitTransportFault.tooLarge);
      }
      return OrbitHttpResponse(response.statusCode, body: body.takeBytes(), retryAfter: retryAfter);
    }

    try {
      return await exchange().timeout(timeout);
    } on OrbitTransportException {
      rethrow;
    } on TimeoutException {
      throw const OrbitTransportException(OrbitTransportFault.timeout);
    } on Object {
      // The error may carry the address and headers, so only its kind is kept.
      throw OrbitTransportException(answered ? OrbitTransportFault.interrupted : OrbitTransportFault.offline);
    } finally {
      client.close();
    }
  }

  @override
  Future<OrbitHttpResponse> discover(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
    required Future<void> abortTrigger,
    void Function(int status, [Duration? retryAfter])? onStatus,
  }) async {
    if (uri.scheme != 'https' || !discoveryHosts.contains(uri.host) || uri.userInfo.isNotEmpty || uri.port != 443) {
      throw const OrbitTransportException(OrbitTransportFault.unsupported);
    }
    // One client per exchange: closing it can only end this exchange's own connection.
    final http.Client client;
    try {
      client = _createClient();
    } on Object {
      throw const OrbitTransportException(OrbitTransportFault.offline);
    }
    int? observed;
    bool aborted = false;
    final Completer<OrbitHttpResponse> done = Completer<OrbitHttpResponse>();
    Future<OrbitHttpResponse> exchange() async {
      final http.AbortableRequest request = http.AbortableRequest('GET', uri, abortTrigger: abortTrigger)
        ..followRedirects = false
        ..headers['User-Agent'] = userAgent;
      final http.StreamedResponse response = await client.send(request);
      observed = response.statusCode;
      // The header is read with the status, so a wait the service stated reaches the
      // caller before the body is read and survives an abort that follows at once.
      final Duration? retryAfter = parseRetryAfter(response.headers['retry-after'], now: _now());
      onStatus?.call(response.statusCode, retryAfter);
      // HTTP 300 is JPL's ordinary answer to a search that matched several objects, and its body is the list.
      if (response.statusCode != 200 && response.statusCode != 300) {
        return OrbitHttpResponse(response.statusCode, retryAfter: retryAfter);
      }
      if ((response.contentLength ?? 0) > maxBytes) {
        throw OrbitTransportException(OrbitTransportFault.tooLarge, observedStatus: observed);
      }
      final BytesBuilder body = BytesBuilder(copy: false);
      await for (final List<int> chunk in response.stream) {
        body.add(chunk);
        if (body.length > maxBytes) throw OrbitTransportException(OrbitTransportFault.tooLarge, observedStatus: observed);
      }
      return OrbitHttpResponse(response.statusCode, body: body.takeBytes(), retryAfter: retryAfter);
    }

    unawaited(abortTrigger.then<void>((_) {
      aborted = true;
      if (!done.isCompleted) done.completeError(DiscoveryCancelled(observedStatus: observed));
    }));
    unawaited(exchange().then<void>((OrbitHttpResponse response) {
      if (!done.isCompleted) done.complete(response);
    }, onError: (Object error, StackTrace stack) {
      if (done.isCompleted) return;
      if (aborted) {
        done.completeError(DiscoveryCancelled(observedStatus: observed));
      } else {
        done.completeError(error, stack);
      }
    }));

    try {
      return await done.future.timeout(timeout);
    } on DiscoveryCancelled {
      rethrow;
    } on OrbitTransportException {
      rethrow;
    } on TimeoutException {
      throw OrbitTransportException(OrbitTransportFault.timeout, observedStatus: observed);
    } on Object {
      // The error may carry the address and headers, so only its kind is kept.
      // A send can fail before headers even after the service saw the request.
      throw OrbitTransportException(OrbitTransportFault.interrupted, observedStatus: observed);
    } finally {
      client.close();
    }
  }
}

/// The transport of this platform.
IOrbitProviderTransport createOrbitProviderTransport({bool isWeb = kIsWeb}) {
  if (isWeb) return const UnsupportedOrbitProviderTransport();
  return HttpOrbitProviderTransport();
}

/// The discovery transport of this platform: unsupported on the web.
IDiscoveryProviderTransport createDiscoveryProviderTransport({bool isWeb = kIsWeb}) {
  if (isWeb) return const UnsupportedOrbitProviderTransport();
  return HttpOrbitProviderTransport();
}

/// Why no orbit came back. Only [noRecord] is the provider's own statement
/// that it holds nothing under the identifier, and even that says nothing
/// about whether the object exists.
enum OrbitFetchFailure {
  unsupportedPlatform,
  notApproved,
  noRecord,

  /// The identifier matches more than one object; none is chosen.
  ambiguous,

  /// The answer is for another object or solution than the one asked.
  identityMismatch,

  unsupportedVersion,

  /// A frame, unit or element theory the models do not accept.
  unsupportedSolution,

  malformed,
  tooLarge,

  /// The provider refused the request itself.
  rejected,

  offline,
  timeout,

  /// Another status than 200 where the provider policy allows a later try.
  providerError,

  /// Waiting after an earlier failure; no request was made.
  backingOff,

  /// The provider's update interval has not passed; no request was made.
  cadenceWait,

  /// All requests to this provider are stopped until someone investigates.
  providerStopped,

  /// The record of past requests cannot be read or written, so none is made.
  policyStateUnavailable,

  /// The catalogue states the satellite has decayed.
  decayed,

  noCurrentElements,
}

/// Who the provider says an answer is about.
final class ProviderIdentity extends Equatable {
  const ProviderIdentity({
    required this.namespace,
    required this.providerId,
    required this.name,
    required this.family,
    this.designation,
    this.fragment,
  });

  /// [AliasNamespace.sbdb] or [AliasNamespace.norad].
  final AliasNamespace namespace;

  /// The SBDB SPK ID or the NORAD catalogue number, as text.
  final String providerId;

  final String name;
  final ObjectFamily family;

  /// The primary designation, or the international designator of a satellite.
  final String? designation;

  /// The fragment letters of a split comet, which make it a separate object.
  final String? fragment;

  @override
  List<Object?> get props => <Object?>[namespace, providerId, name, family, designation, fragment];
}

/// A validated solution for one provider identity. It becomes an [OrbitInput]
/// only once the caller has bound that identity to an object ID. [payload] is
/// for the owned cache only; it is never published or logged.
abstract base class ProviderOrbit {
  ProviderOrbit({
    required this.identity,
    required this.solutionId,
    required this.fetchedAt,
    required this.payload,
  }) : payloadSha256 = sha256.convert(payload).toString();

  final ProviderIdentity identity;
  final String solutionId;

  /// When the provider answered, in UTC.
  final DateTime fetchedAt;

  final Uint8List payload;
  final String payloadSha256;

  OrbitInput inputFor(ObjectId objectId);
}

/// The answer of one fetch.
sealed class OrbitFetchResult {
  const OrbitFetchResult();
}

final class OrbitFetched extends OrbitFetchResult {
  const OrbitFetched(this.orbit);

  final ProviderOrbit orbit;

  /// Never the payload or the elements, so that a log line holds neither.
  @override
  String toString() => 'OrbitFetched';
}

final class OrbitNotFetched extends OrbitFetchResult {
  const OrbitNotFetched(this.failure, {this.retryAt, this.httpStatus, this.identity, this.decayedOn});

  final OrbitFetchFailure failure;

  /// The earliest time another request would be made, when one is known.
  final DateTime? retryAt;

  final int? httpStatus;

  /// Present when the provider identified the object but holds no orbit.
  final ProviderIdentity? identity;

  final DateTime? decayedOn;

  @override
  String toString() => 'OrbitNotFetched(${failure.name}${httpStatus == null ? '' : ', HTTP $httpStatus'})';
}
