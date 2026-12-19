// The device's only route to the two orbit providers, and the typed outcomes
// both clients return (docs/orbit-provider-contracts.md). Nothing here hosts,
// mirrors or relays provider data.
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

/// Why no HTTP status was obtained, or why the body was dropped.
enum OrbitTransportFault {
  /// This platform or address has no live access.
  unsupported,

  /// Nothing came back.
  offline,

  timeout,

  /// The answer began and did not finish.
  interrupted,

  /// The body is over the caller's limit.
  tooLarge,
}

final class OrbitTransportException implements Exception {
  const OrbitTransportException(this.fault);

  final OrbitTransportFault fault;

  @override
  String toString() => 'OrbitTransportException: ${fault.name}';
}

final class OrbitHttpResponse {
  const OrbitHttpResponse(this.status, {this.body, this.retryAfter});

  final int status;

  /// Read only for status 200.
  final Uint8List? body;

  /// The server's stated wait, when it gave one in seconds.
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
final class UnsupportedOrbitProviderTransport implements IOrbitProviderTransport {
  const UnsupportedOrbitProviderTransport();

  @override
  bool get isSupported => false;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
          {required String userAgent, required Duration timeout, required int maxBytes}) async =>
      throw const OrbitTransportException(OrbitTransportFault.unsupported);
}

/// The native transport: HTTPS to the two provider hosts only, one connection
/// per request, closed afterwards. `dart:io` asks for gzip and unpacks it, so
/// [get]'s byte limit counts unpacked bytes; a declared packed length over the
/// limit is refused before reading.
final class HttpOrbitProviderTransport implements IOrbitProviderTransport {
  HttpOrbitProviderTransport({http.Client Function()? createClient})
      : _createClient = createClient ?? http.Client.new;

  static const Set<String> hosts = <String>{'ssd-api.jpl.nasa.gov', 'celestrak.org'};

  final http.Client Function() _createClient;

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
      final int? seconds = int.tryParse(response.headers['retry-after'] ?? '');
      final Duration? retryAfter = seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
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
}

/// The transport of this platform.
IOrbitProviderTransport createOrbitProviderTransport({bool isWeb = kIsWeb}) =>
    isWeb ? const UnsupportedOrbitProviderTransport() : HttpOrbitProviderTransport();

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
