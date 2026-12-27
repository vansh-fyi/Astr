import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../catalog/data/repositories/catalog_repository_impl.dart'
    show kIssNoradNumber;
import '../catalog/data/repositories/celestrak_orbit_client.dart';
import '../catalog/data/services/satellite_observing.dart';

typedef SatelliteMarker = ({CelestrakSolution orbit, SatelliteLook look});
typedef SatelliteFrame = ({AstronomyObserverSite site, DateTime utc});
typedef SatellitePositions = ({
  SatelliteFrame frame,
  List<SatelliteMarker> markers,
  bool hasData
});

/// Stable catalogue identities keep the map symbol independent of provider
/// spelling and zoom level. This is a visual distinction only.
const Set<String> majorSatelliteIds = <String>{
  kIssNoradNumber,
  '48274', // Tiangong (Tianhe)
  '20580', // Hubble Space Telescope
};

String satelliteName(CelestrakSolution orbit) =>
    orbit.identity.providerId == kIssNoradNumber ? 'ISS' : orbit.identity.name;

/// Keep element parsing and propagation off the drawing isolate. Camera
/// changes only reproject the latest positions. While scrubbing, collapse
/// pending requests into the most recent frame.
class SkySatellites {
  SkySatellites(this.onPositions, this.onFailure);
  final void Function(SatellitePositions) onPositions;
  final void Function() onFailure;
  final ReceivePort _results = ReceivePort();
  Isolate? _worker;
  SendPort? _requests;
  SatelliteFrame? _latest;
  bool _busy = false;
  bool _closed = false;

  Future<void> start(Uint8List body, {DateTime? fetchedAt}) async {
    if (_closed) return;
    try {
      _results.listen((dynamic message) {
        if (_closed) return;
        if (message is SendPort) {
          _requests = message;
        } else if (message is SatellitePositions) {
          _busy = false;
          if (message.frame == _latest) {
            onPositions(message);
            return;
          }
        } else {
          onFailure();
          dispose();
          return;
        }
        _send();
      });
      final Isolate worker = await Isolate.spawn(
          _run, (_results.sendPort, body, fetchedAt ?? DateTime.now().toUtc()),
          onError: _results.sendPort, onExit: _results.sendPort);
      if (_closed) {
        worker.kill(priority: Isolate.immediate);
      } else {
        _worker = worker;
      }
    } on Object {
      if (!_closed) onFailure();
    }
  }

  void update(SatelliteFrame frame, {bool force = false}) {
    if (!force && _latest == frame) return;
    _latest = frame;
    _send();
  }

  void _send() {
    if (_closed || _busy || _requests == null || _latest == null) return;
    _busy = true;
    _requests!.send(_latest);
  }

  void dispose() {
    _closed = true;
    _results.close();
    _worker?.kill(priority: Isolate.immediate);
  }

  static void _run((SendPort, Uint8List, DateTime) input) {
    final (SendPort results, Uint8List bytes, DateTime fetchedAt) = input;
    final List<CelestrakSolution> orbits =
        CelestrakParser.active(bytes, fetchedAt: fetchedAt)
            .toList();
    if (orbits.isEmpty) {
      results.send(null);
      return;
    }
    final SatelliteObserving model = SatelliteObserving();
    final Map<CelestrakSolution, SatelliteLook? Function(DateTime)> samplers =
        <CelestrakSolution, SatelliteLook? Function(DateTime)>{};
    AstronomyObserverSite? site;
    final ReceivePort requests = ReceivePort();
    results.send(requests.sendPort);
    requests.cast<SatelliteFrame>().listen((SatelliteFrame frame) {
      if (site != frame.site) {
        site = frame.site;
        samplers.clear();
        for (final CelestrakSolution orbit in orbits) {
          final SatelliteLook? Function(DateTime)? sample =
              model.provisionalPosition(frame.site, orbit.epochUtc, orbit.elements);
          if (sample != null) samplers[orbit] = sample;
        }
      }
      final List<SatelliteMarker> markers = <SatelliteMarker>[];
      samplers.forEach(
          (CelestrakSolution orbit, SatelliteLook? Function(DateTime) sample) {
        final SatelliteLook? p = sample(frame.utc);
        if (p == null) return;
        markers.add((orbit: orbit, look: p));
      });
      results.send((frame: frame, markers: markers, hasData: markers.isNotEmpty));
    });
  }
}
