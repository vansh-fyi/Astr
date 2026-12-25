import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/design/astr_time.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../catalog/presentation/providers/iss_tracking_provider.dart';
import 'gaia_sky_tiles.dart';
import 'iss_sky_track.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_path.dart';

enum Pointing { manual, ready, following, unavailable }

class SkyMapController extends ChangeNotifier {
  SkyMapController(this.catalogue, this.bundle, this.controls,
      {GaiaSkyTiles? gaia})
      : _gaia = gaia,
        artwork = <String, SkyArtwork>{
          for (final SkyPattern pattern in catalogue.patterns.values)
            if (pattern.artwork(catalogue.bright) case final SkyArtwork art)
              pattern.code: art,
        };

  final GaiaSkyTiles? _gaia;
  final LinkedHashMap<int, List<SkyStar>> _gaiaCache =
      LinkedHashMap<int, List<SkyStar>>();
  final Map<int, DateTime> _gaiaRetry = <int, DateTime>{};
  Set<int> _gaiaWanted = <int>{};
  Timer? _gaiaTimer;
  bool _gaiaLoading = false;

  final SkyCatalogue catalogue;
  final AssetBundle bundle;
  final VoidCallback controls;
  final Map<String, SkyArtwork> artwork;
  final Map<String, double> reveal = <String, double>{};
  final Map<String, double> artReveal = <String, double>{};
  final LinkedHashMap<int, List<SkyStar>> _tiles =
      LinkedHashMap<int, List<SkyStar>>();
  final Set<int> _loading = <int>{};
  final Set<int> _unreadable = <int>{};
  final LinkedHashMap<String, ui.Image> images =
      LinkedHashMap<String, ui.Image>();
  final Set<String> _imageRequests = <String>{};
  SkyFrame? frame;
  bool _opened = false;
  SkyCamera camera = SkyCamera.level(const SkyVector(0, 1, 0.8));
  SkyCamera? _devicePose;
  SkyCamera? _gestureCamera;
  SkyVector? _gestureAnchor;
  final Set<int> _pointers = <int>{};
  bool _pinching = false;
  bool _followRequested = false;
  bool _poseAccurate = false;
  double heading = 0;
  double _gestureFov = 62 * degrees;
  ui.Size size = ui.Size.zero;
  double fov = 62 * degrees;
  bool showArt = true;
  bool animate = true;
  Pointing pointing = Pointing.manual;
  bool _armed = true;
  DateTime? _raised;
  String? focus;
  String? _nextFocus;
  Duration? _nextSince;
  Duration? _previousFrame;
  SkyStar? selected;
  CelestialBody? selectedBody;
  Map<CelestialBody, SkyVector> bodies = <CelestialBody, SkyVector>{};
  Map<CelestialBody, double> bodyAngularRadii = <CelestialBody, double>{};
  double? moonIllumination;
  ui.Image? moonTexture;
  ui.Image? milkyWayTexture;
  SkyVector? _fixedTarget;
  String? guidedTargetName;
  IssPositionReading? station;
  IssSkyTrack? passTrack;
  Map<int, String> passLabels = const <int, String>{};
  bool stationSelected = false;
  SkyVector? get stationDirection {
    final IssPositionReading? p = station;
    return p == null
        ? null
        : frame?.horizontalDirection(p.altitudeDegrees, p.azimuthDegrees);
  }

  SkyPathPreview? preview;
  bool get centered => _lock;

  SkyVector? get targetDirection {
    if (preview case final SkyPathPreview path) {
      return frame?.toSky(path.selected.horizontal);
    }
    if (stationSelected) return stationDirection;
    return bodies[selectedBody] ?? selected?.direction ?? _fixedTarget;
  }

  void alignPreview({required bool aim}) {
    final SkyPathPreview? path = preview;
    if (path == null) return;
    if (aim && path.path.target.canAim) {
      guidedTargetName = path.path.target.name;
      _lock = false;
      follow();
    } else {
      guidedTargetName = null;
      centerSelection();
    }
    controls();
    invalidate();
  }

  /// Phone guidance keeps the user's camera. A centred preview follows the
  /// moving position until a pan releases the lock.
  void selectStation({required bool guide}) {
    clearSelection();
    stationSelected = true;
    if (guide) {
      guidedTargetName = 'ISS';
      follow();
    } else {
      centerSelection();
    }
    controls();
    invalidate();
  }

  String? selectedPattern;
  bool _lock = false;
  bool _disposed = false;
  int? _frameCallback;

  bool get following => pointing == Pointing.following;
  double get magnitudeLimit => fov <= GaiaSkyTiles.activationFov
      ? (13 + 2.4 * math.log(GaiaSkyTiles.activationFov / fov)).clamp(13, 15.5)
      : (6.5 + 1.45 * math.log(62 * degrees / fov)).clamp(6.5, 11);
  SkyProjection? get projection {
    final SkyFrame? current = frame;
    if (current == null || size.isEmpty) return null;
    return SkyProjection(camera.inFrame(current), size, fov);
  }

  Iterable<SkyStar> get stars sync* {
    yield* catalogue.bright.values;
    if (magnitudeLimit <= 6.5) return;
    final SkyProjection? view = projection;
    if (view == null) return;
    for (final SkyTile tile in catalogue.tiles) {
      final List<SkyStar>? rows = _tiles[tile.index];
      if (rows == null || !tile.inView(view)) continue;
      for (final SkyStar star in rows) {
        if (star.magnitude > magnitudeLimit) break;
        yield star;
      }
    }
    if (fov <= GaiaSkyTiles.activationFov) {
      for (final int tile in _gaiaWanted) {
        final List<SkyStar>? rows = _gaiaCache[tile];
        if (rows == null) continue;
        for (final SkyStar star in rows) {
          if (star.magnitude <= magnitudeLimit) yield star;
        }
      }
    }
  }

  void updateFrame(SkyFrame? value) {
    frame = value;
    if (!_opened && value != null) {
      _opened = true;
      final SkyVector? artworkCenter = artwork['UMa']?.direction(0.5, 0.5);
      final SkyVector? openingDirection = artworkCenter != null &&
              catalogue.constellation(artworkCenter) == 'UMa'
          ? artworkCenter
          : catalogue.bright[54061]?.direction; // Dubhe
      if (!following && openingDirection != null) _center(openingDirection);
    }
    final SkyVector? target = targetDirection;
    if (_lock && target != null) _center(target);
    invalidate();
  }

  void updateBodies(
    Map<CelestialBody, SkyVector> positions, {
    Map<CelestialBody, double> angularRadii = const <CelestialBody, double>{},
    double? illumination,
  }) {
    bodies = positions;
    bodyAngularRadii = angularRadii;
    moonIllumination = illumination;
    final SkyVector? target = targetDirection;
    if (_lock && target != null) _center(target);
    invalidate();
  }

  void resize(ui.Size viewport) {
    if (size == viewport) return;
    size = viewport;
    invalidate();
  }

  void updatePose(SkyCamera pose, {required bool accurate}) {
    _devicePose = pose;
    _poseAccurate = accurate;
    if (preview?.path.target.canAim == false) return;
    if (_followRequested && accurate) {
      follow();
      return;
    }
    final double altitude = pose.forward.z;
    if (following) {
      camera = pose;
      invalidate();
    } else {
      if (altitude < 0.16 && preview == null) {
        _armed = true;
        _raised = null;
      }
      if (altitude >= 0.38 && _armed && accurate && _pointers.isEmpty) {
        final DateTime now = DateTime.now();
        _raised ??= now;
        if (now.difference(_raised!) >= const Duration(milliseconds: 180)) {
          follow();
        }
      } else if (altitude < 0.30 || !accurate || _pointers.isNotEmpty) {
        _raised = null;
      }
      if (pointing == Pointing.manual || pointing == Pointing.unavailable) {
        _setPointing(Pointing.ready);
      }
    }
  }

  void noPose() {
    _followRequested = following || _followRequested;
    _devicePose = null;
    _poseAccurate = false;
    _setPointing(Pointing.unavailable);
  }

  void follow() {
    final SkyCamera? pose = _devicePose;
    _followRequested = pose == null || !_poseAccurate;
    if (_followRequested) return;
    _lock = false;
    camera = pose!;
    _setPointing(Pointing.following);
    invalidate();
  }

  void leaveFollow() {
    _followRequested = false;
    _armed = false;
    _raised = null;
    _setPointing(_devicePose == null ? Pointing.manual : Pointing.ready);
  }

  void _setPointing(Pointing value) {
    if (value == pointing) return;
    pointing = value;
    controls();
  }

  void pointerDown(int pointer) {
    _pointers.add(pointer);
    if (_pointers.length > 1) _pinching = true;
  }

  void pointerUp(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.isEmpty) _pinching = false;
  }

  void startGesture(ui.Offset position) {
    if (size.isEmpty) return;
    _gestureCamera = camera;
    _gestureFov = fov;
    _gestureAnchor = SkyProjection(camera, size, fov).ray(position);
  }

  void moveGesture(ui.Offset position, double scale, int pointers) {
    final SkyCamera? original = _gestureCamera;
    final SkyVector? anchor = _gestureAnchor;
    if (original == null || anchor == null) return;
    if (pointers == 1 && _pinching) return;
    if (pointers > 1 && _pointers.isNotEmpty) _pinching = true;
    if (pointers != 1 && scale.isFinite && scale > 0) {
      fov = (_gestureFov / scale).clamp(0.08 * degrees, 115 * degrees);
    }
    if (pointers == 1) {
      if (following) leaveFollow();
      final bool refresh =
          preview != null && (_lock || guidedTargetName != null);
      _lock = false;
      if (refresh) {
        guidedTargetName = null;
        controls();
      }
    }
    if (!following) {
      final SkyVector current =
          SkyProjection(original, size, fov).ray(position);
      camera = original.align(current, anchor);
    }
    invalidate();
  }

  void setArt({required bool value}) {
    showArt = value;
    if (!value) {
      artReveal.clear();
      reveal.clear();
    }
    controls();
    invalidate();
  }

  bool matchesSelection(Object target) => switch (target) {
        final CelestialBody body => selectedBody == body,
        final SkyStar star => selected?.designation == star.designation,
        final SkyPattern pattern => selectedPattern == pattern.code,
        _ => false,
      };

  bool get tracking => _lock || guidedTargetName != null;

  /// Returns whether the tapped target should open an object sheet.
  bool select(Object target, {SkyVector? patternCenter}) {
    if (matchesSelection(target)) {
      clearSelection();
      return false;
    }
    guidedTargetName = null;
    _fixedTarget = patternCenter;
    _lock = false;
    stationSelected = false;
    selected = target is SkyStar ? target : null;
    selectedBody = target is CelestialBody ? target : null;
    selectedPattern = target is SkyPattern ? target.code : null;
    controls();
    invalidate();
    return true;
  }

  void guideTo({
    required String name,
    CelestialBody? body,
    SkyStar? star,
    SkyPattern? pattern,
    SkyVector? direction,
  }) {
    _lock = false;
    stationSelected = false;
    guidedTargetName = name;
    selectedBody = body;
    selected = star;
    selectedPattern = pattern?.code;
    _fixedTarget = direction;
    if (body == CelestialBody.sun) {
      leaveFollow();
      _lock = true;
      centerSelection();
    } else if (!following) {
      follow();
    }
    controls();
    invalidate();
  }

  void clearSelection() {
    preview = null;
    stationSelected = false;
    guidedTargetName = null;
    _fixedTarget = null;
    selected = null;
    selectedBody = null;
    selectedPattern = null;
    _lock = false;
    controls();
    invalidate();
  }

  void centerSelection() {
    final SkyVector? target = targetDirection;
    if (target == null) return;
    leaveFollow();
    _lock = true;
    _center(target);
    invalidate();
  }

  void _center(SkyVector target) {
    final SkyFrame? current = frame;
    if (current == null) return;
    camera = SkyCamera.level(SkyVector(current.east.dot(target),
        current.north.dot(target), current.zenith.dot(target)));
  }

  void invalidate() {
    if (_disposed || _frameCallback != null) return;
    _frameCallback = SchedulerBinding.instance.scheduleFrameCallback(_update);
  }

  void _update(Duration stamp) {
    _frameCallback = null;
    final SkyProjection? view = projection;
    if (view == null) {
      notifyListeners();
      return;
    }

    final SkyVector direction = camera.forward;
    if (direction.x * direction.x + direction.y * direction.y > 0.01) {
      heading = math.atan2(direction.x, direction.y);
    }
    final String? code = showArt ? _focusAt(view) : null;
    if (code != _nextFocus) {
      _nextFocus = code;
      _nextSince = stamp;
    }
    if (!animate ||
        stamp - (_nextSince ?? stamp) >= const Duration(milliseconds: 90)) {
      focus = _nextFocus;
    }

    final int elapsed = (stamp - (_previousFrame ?? stamp))
        .inMicroseconds
        .clamp(0, AstrTime.f13.inMicroseconds);
    final double step = animate ? elapsed / AstrTime.f55.inMicroseconds : 1;
    final double artStep = animate ? elapsed / AstrTime.f89.inMicroseconds : 1;
    _previousFrame = stamp;
    final Set<String> active = <String>{
      if (showArt && focus != null) focus!,
      if (showArt && selectedPattern != null) selectedPattern!,
    };
    if (active.contains('Pup') || active.contains('Vel')) active.add('Car');
    if (active.contains('Ser')) active.add('Oph');
    for (final String key in active) {
      reveal.putIfAbsent(key, () => 0);
    }
    bool animating = focus != _nextFocus;
    reveal
      ..updateAll((String key, double opacity) {
        final bool visible = active.contains(key);
        final double next = (opacity + (visible ? step : -step)).clamp(0, 1);
        if (next > 0 && next < 1 || visible && next == 0) animating = true;
        if (visible && showArt) _loadArt(key);
        final double priorArt = artReveal[key] ?? 0;
        final bool lineStarted = next >= 0.24;
        final bool artReady = images.containsKey(key);
        if (visible && lineStarted && artReady) {
          // A newly available image starts transparent, even after an idle frame.
          final double nextArt = animate && !artReveal.containsKey(key)
              ? 0
              : (priorArt + artStep).clamp(0, 1);
          artReveal[key] = nextArt;
          if (nextArt < 1) animating = true;
        } else if (!visible && priorArt > 0) {
          final double nextArt = (priorArt - step).clamp(0, 1);
          artReveal[key] = nextArt;
        }
        return next;
      })
      ..removeWhere(
          (String code, double alpha) => alpha == 0 && !active.contains(code));
    artReveal.removeWhere((String code, double alpha) =>
        !reveal.containsKey(code) || !images.containsKey(code));
    _requestTiles(view);
    _planGaia(view);
    notifyListeners();
    if (animating) invalidate();
  }

  String? _focusAt(SkyProjection view) {
    final Set<String> codes = <String>{};
    for (final double x in <double>[-5, 5]) {
      for (final double y in <double>[-5, 5]) {
        final String? code =
            catalogue.constellation(view.ray(view.center + ui.Offset(x, y)));
        if (code != null) codes.add(code);
      }
    }
    if (codes.contains(focus)) return focus;
    return catalogue.constellation(view.camera.forward);
  }

  void _requestTiles(SkyProjection view) {
    if (magnitudeLimit <= 6.5 || _loading.length >= 4) return;
    final List<SkyTile> wanted = catalogue.tiles
        .where((SkyTile tile) =>
            !_loading.contains(tile.index) &&
            !_unreadable.contains(tile.index) &&
            tile.inView(view))
        .toList()
      ..sort((SkyTile a, SkyTile b) => b.center
          .dot(view.camera.forward)
          .compareTo(a.center.dot(view.camera.forward)));
    for (final SkyTile tile in wanted.take(48)) {
      final List<SkyStar>? retained = _tiles.remove(tile.index);
      if (retained != null) {
        _tiles[tile.index] = retained;
      } else if (_loading.length < 4) {
        _loading.add(tile.index);
        unawaited(_loadTile(tile));
      }
    }
  }

  void _planGaia(SkyProjection view) {
    if (_gaia == null) return;
    if (fov > GaiaSkyTiles.activationFov) {
      _gaiaTimer?.cancel();
      _gaiaWanted = <int>{};
      return;
    }
    final Set<int> cells = <int>{};
    void add(SkyVector ray) => cells.add(GaiaSkyTiles.tileFor(ray));

    add(view.camera.forward);
    for (int y = 0; y <= 4; y++) {
      for (int x = 0; x <= 4; x++) {
        add(view
            .ray(ui.Offset(view.size.width * x / 4, view.size.height * y / 4)));
      }
    }
    if (setEquals(cells, _gaiaWanted)) return;
    _gaiaWanted = cells;
    _scheduleGaia();
  }

  void _scheduleGaia() {
    if (_gaiaWanted.isEmpty || _disposed || (_gaiaTimer?.isActive ?? false)) {
      return;
    }
    _gaiaTimer = Timer(const Duration(milliseconds: 550), () {
      if (!_gaiaLoading) unawaited(_loadGaia());
    });
  }

  Future<void> _loadGaia() async {
    final DateTime now = DateTime.now().toUtc();
    for (final int tile in _gaiaWanted) {
      final List<SkyStar>? cached = _gaiaCache.remove(tile);
      if (cached != null) {
        _gaiaCache[tile] = cached;
        continue;
      }
      if (_gaiaRetry[tile]?.isAfter(now) ?? false) continue;
      _gaiaLoading = true;
      try {
        final List<SkyStar> stars = await _gaia!.load(tile, now);
        if (_disposed) return;
        _gaiaRetry.remove(tile);
        _gaiaCache[tile] = stars;
        while (_gaiaCache.length > 48) {
          _gaiaCache.remove(_gaiaCache.keys.first);
        }
      } on Exception {
        _gaiaRetry[tile] = now.add(const Duration(minutes: 2));
      } finally {
        _gaiaLoading = false;
        invalidate();
        _scheduleGaia();
      }
      return;
    }
  }

  Future<void> _loadTile(SkyTile tile) async {
    try {
      final List<SkyStar> rows = await catalogue.loadTile(bundle, tile);
      if (_disposed) return;
      _tiles[tile.index] = rows;
      while (_tiles.length > 64) {
        _tiles.remove(_tiles.keys.first);
      }
      // AssetBundle reports a missing bundled resource as FlutterError.
      // ignore: avoid_catching_errors
    } on FlutterError catch (error) {
      _unreadable.add(tile.index);
      debugPrint('Sky map tile ${tile.index}: $error');
    } finally {
      _loading.remove(tile.index);
      invalidate();
    }
  }

  void _loadArt(String code) {
    final SkyArtwork? art = artwork[code];
    if (art == null) return;
    final ui.Image? existing = images.remove(code);
    if (existing != null) {
      images[code] = existing;
      return;
    }
    if (_imageRequests.add(code)) unawaited(_decodeArt(code, art));
  }

  Future<void> _decodeArt(String code, SkyArtwork art) async {
    try {
      final ui.Image image = await catalogue.loadImage(bundle, art.file);
      if (_disposed) {
        image.dispose();
        return;
      }
      images[code] = image;
      while (images.length > 6) {
        images.remove(images.keys.first)?.dispose();
      }
      _imageRequests.remove(code);
      invalidate();
    } on Exception catch (error) {
      debugPrint('Sky map illustration ${art.file}: $error');
      // AssetBundle reports a missing bundled resource as FlutterError.
      // ignore: avoid_catching_errors
    } on FlutterError catch (error) {
      debugPrint('Sky map illustration ${art.file}: $error');
    }
  }

  Future<void> loadSkyTextures() async {
    await Future.wait(<Future<void>>[
      _loadTexture(
          'milky_way.jpg', (ui.Image image) => milkyWayTexture = image),
      _loadTexture('moon_disc.webp', (ui.Image image) => moonTexture = image),
    ]);
  }

  Future<void> _loadTexture(
      String filename, void Function(ui.Image image) assign) async {
    try {
      final ui.Image image = await SkyCatalogue.loadTexture(bundle, filename);
      if (_disposed) {
        image.dispose();
        return;
      }
      assign(image);
      invalidate();
    } on Exception catch (error) {
      debugPrint('Sky map texture $filename: $error');
      // AssetBundle reports missing resources as FlutterError.
      // ignore: avoid_catching_errors
    } on FlutterError catch (error) {
      debugPrint('Sky map texture $filename: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _gaiaTimer?.cancel();
    _gaia?.dispose();
    if (_frameCallback case final int id) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    for (final ui.Image image in images.values) {
      image.dispose();
    }
    moonTexture?.dispose();
    milkyWayTexture?.dispose();
    super.dispose();
  }
}
