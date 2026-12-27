import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../app/router/night_picker_sheet.dart';
import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_graph.dart';
import '../../core/design/astr_layout.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/design/astr_time.dart';
import '../../core/providers/astronomy_observer_site_provider.dart';
import '../../core/providers/iss_observer_site_provider.dart';
import '../../core/providers/observer_input_provider.dart';
import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../astronomy/domain/entities/astronomy_outcome.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../astronomy/domain/entities/celestial_position.dart';
import '../astronomy/domain/entities/observing_night.dart';
import '../astronomy/domain/repositories/i_astro_engine.dart';
import '../astronomy/presentation/providers/astro_engine_provider.dart';
import '../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../catalog/data/repositories/catalog_repository_impl.dart'
    show kIssNoradNumber, kIssObjectId;
import '../catalog/data/repositories/celestrak_orbit_client.dart';
import '../catalog/data/repositories/orbit_provider_transport.dart';
import '../catalog/data/repositories/orbit_solution_repository.dart';
import '../catalog/domain/entities/celestial_object.dart';
import '../catalog/presentation/providers/catalog_repository_provider.dart';
import '../catalog/presentation/providers/catalogue_observing_provider.dart';
import '../catalog/presentation/providers/iss_tracking_provider.dart';
import '../catalog/presentation/screens/catalog_screen.dart' show CatalogueHandoff;
import '../catalog/presentation/widgets/iss_tracking_section.dart';
import '../context/domain/entities/astr_context.dart';
import '../context/domain/entities/observing_night_date.dart';
import '../context/presentation/providers/astr_context_provider.dart';
import '../dashboard/presentation/providers/home_facts_provider.dart';
import '../dashboard/presentation/widgets/celestial_detail_sheet.dart';
import 'gaia_sky_tiles.dart';
import 'iss_sky_track.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_map_controller.dart';
import 'sky_map_painter.dart';
import 'sky_motion.dart';
import 'sky_object_sheet.dart';
import 'sky_path.dart';
import 'sky_path_panel.dart';
import 'sky_satellites.dart';
import 'sky_search.dart';

class SkyMapScreen extends ConsumerStatefulWidget {
  const SkyMapScreen({super.key, this.showIss = false, this.passId, this.satellite, this.find});
  final bool showIss;
  final int? passId;

  /// The exact NORAD catalogue number of one satellite the Objects detail page
  /// handed over. The Map shows its own satellite layer and selects that
  /// satellite where its provisional position is usable.
  final String? satellite;

  /// The name of an object an Objects page handed over: the Map's own search finds it and points at it, as
  /// if it had been picked there. Nothing is remembered, and an unknown name says so.
  final String? find;

  @override
  ConsumerState<SkyMapScreen> createState() => _SkyMapScreenState();
}

class _SkyMapScreenState extends ConsumerState<SkyMapScreen>
    with WidgetsBindingObserver {
  static const EventChannel _orientation = EventChannel('astr/sky_orientation');
  static const double _auInKm = 149597870.7;
  static const Map<CelestialBody, double> _bodyRadiiKm =
      <CelestialBody, double>{
    CelestialBody.sun: 695700,
    CelestialBody.moon: 1737.4,
    CelestialBody.mercury: 2439.7,
    CelestialBody.venus: 6051.8,
    CelestialBody.mars: 3389.5,
    CelestialBody.jupiter: 69911,
    CelestialBody.saturn: 58232,
    CelestialBody.uranus: 25362,
    CelestialBody.neptune: 24622,
  };
  AssetBundle? _bundle;
  SkyMapController? _map;
  SkyMapPainter? _painter;
  Future<SkySearchIndex>? _search;
  bool _searchOpen = false;
  bool _showRaisePrompt = true;
  bool _controlsVisible = true;
  Timer? _clock;
  StreamSubscription<dynamic>? _sensor;
  bool _foreground = true;
  int _sensorGeneration = 0;
  bool _failed = false;
  bool _accurate = true;
  final SkyMotion _motion = SkyMotion();
  AstronomyObserverSite? _bodySite;
  DateTime? _lastBodyRequest;
  bool _bodyRequestPending = false;
  int _bodyGeneration = 0;
  SkySatellites? _satellites;
  CelestrakActiveCopy? _satelliteCopy;
  bool _satelliteWorkerStarted = false;
  bool _satelliteRefreshing = false;
  SatelliteFrame? _satelliteFrame;
  String? _satelliteStatus;
  DateTime? _satelliteRetry;
  NightInterval? _night;
  DateTime? get _calendarUtc => _night?.start.toUtc();
  int _nightRequest = 0;
  int _relative = 0;
  IssSkySession? _iss;
  SkyPathTarget? _pathTarget;
  IssLocalTime? _pathTime;
  bool _pathFailed = false;
  int _pathRequest = 0;
  DateTime get _now => ref.read(observerClockProvider)().toUtc();
  ProviderSubscription<IssTracking>? _issSubscription;
  bool _centerWhenReady = false;

  /// The NORAD number handed over from Objects and not yet found on the Map.
  String? _handoff;
  final GlobalKey _headerControls = GlobalKey();
  final GlobalKey _bottomControls = GlobalKey();

  // The card can wrap at larger text sizes. Keep the pointing arrow above it.
  void _measureControls(Duration _) {
    if (!mounted || _painter == null) return;
    final double height = _bottomControls.currentContext?.size?.height ?? 0;
    final double inset = height == 0
        ? 0
        : height + MediaQuery.paddingOf(context).bottom + AstrSpace.f34;
    final double header = (_headerControls.currentContext?.size?.height ?? 0) +
        MediaQuery.paddingOf(context).top +
        AstrSpace.f21;
    if (_painter!.controlsInset == inset && _painter!.headerInset == header) {
      return;
    }
    _painter!
      ..headerInset = header
      ..controlsInset = inset;
    _map?.invalidate();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_keepAwake(true));
    _clock = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_foreground && (_satellites != null || timer.tick % 3 == 0)) {
        _syncFrame();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _map?.animate = !MediaQuery.disableAnimationsOf(context);
    if (_bundle == null) {
      _bundle = DefaultAssetBundle.of(context);
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final SkyCatalogue catalogue =
          await SkyCatalogue.open(_bundle!, DateTime.now().toUtc());
      if (!mounted) return;
      final SkyMapController map = SkyMapController(catalogue, _bundle!, () {
        if (mounted) setState(() {});
      }, gaia: GaiaSkyTiles())
        ..animate = !MediaQuery.disableAnimationsOf(context);
      setState(() {
        _map = map;
        _painter = SkyMapPainter(map);
      });
      _syncFrame();
      if (widget.showIss) _enableIss(map, passId: widget.passId);
      if (widget.satellite case final String norad) _beginSatelliteHandoff(map, norad);
      if (widget.find case final String text) unawaited(_findAndGuide(map, text));
      unawaited(map.loadSkyTextures());
      unawaited(_syncSensors());
    } on Object catch (error) {
      if (!mounted) return;
      debugPrint('Sky catalogue: $error');
      setState(() => _failed = true);
    }
  }

  void _syncFrame() {
    final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
    final SkyMapController? map = _map;
    if (map == null) return;
    final IssSkySession? session = _iss;
    final IssPositionReading? reading = session?.position;
    final bool matches = site != null &&
        session?.tracking.key?.latitude == site.latitudeDegrees &&
        session?.tracking.key?.longitude == site.longitudeDegrees;
    map.station = matches ? reading : null;
    final IssSkyTrack? track =
        matches && reading != null ? session?.track : null;
    if (track != map.passTrack) {
      final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
      final Map<int, String> labels = <int, String>{};
      if (track != null && observer != null) {
        final IssLocalTime local = IssLocalTime(observer.location,
            reference: track.samples.first.instantUtc);
        for (int i = 1; i < track.samples.length; i++) {
          final DateTime at = track.samples[i].instantUtc;
          if (at.minute != track.samples[i - 1].instantUtc.minute) {
            labels[i] = local.clock(at);
          }
        }
      }
      map
        ..passTrack = track
        ..passLabels = labels;
    }
    final SkyPathPreview? preview = map.preview;
    final DateTime live = _now;
    if (preview != null) {
      final int? current = preview.path.current(live);
      if (current == null) preview.following = false;
      if (current != preview.nowIndex ||
          (preview.following && current != preview.index)) {
        setState(() {
          preview.nowIndex = current;
          if (preview.following && current != null) preview.index = current;
        });
      }
    }
    preview?.liveUtc = live;
    // A following preview shows the live moment itself; a scrubbed one holds its chosen sample.
    final DateTime now = (preview != null && !preview.following ? preview.selected.utc : null) ??
        map.station?.instantUtc ??
        _calendarUtc ??
        live;
    final SkyFrame? frame = site == null
        ? null
        : SkyFrame.at(now, site.latitudeDegrees, site.longitudeDegrees);
    final bool availabilityChanged = (map.frame == null) != (frame == null);
    final int relative = _previewUtc?.compareTo(live) ?? 0;
    final bool crossedNow = relative != _relative;
    _relative = relative;
    map.updateFrame(frame);
    _updateSatellites(frame == null ? null : site, now);
    if (availabilityChanged || crossedNow) setState(() {});
    final bool jumped = _lastBodyRequest != null &&
        now.difference(_lastBodyRequest!).abs() > const Duration(seconds: 15);
    if (_bodySite != site || frame == null || jumped) {
      _bodySite = site;
      _lastBodyRequest = null;
      // Let an in-flight batch finish before requesting the latest scrub time.
      if (_bodyRequestPending && jumped && frame != null) {
        map.updateBodies(<CelestialBody, SkyVector>{});
        return;
      }
      _bodyRequestPending = false;
      _bodyGeneration++;
      map.updateBodies(<CelestialBody, SkyVector>{});
    }
    final DateTime? prior = _lastBodyRequest;
    if (_foreground &&
        site != null &&
        frame != null &&
        !_bodyRequestPending &&
        (prior == null ||
            now.difference(prior).abs() >= const Duration(seconds: 9))) {
      _lastBodyRequest = now;
      _bodyRequestPending = true;
      unawaited(_loadBodies(site, now, frame, _bodyGeneration));
    }
  }

  Future<void> _loadBodies(AstronomyObserverSite site, DateTime time,
      SkyFrame frame, int generation) async {
    final IQualifiedAstroEngine engine = ref.read(qualifiedAstroEngineProvider);
    try {
      final List<CelestialPosition?> positions = await Future.wait(
        CelestialBody.values.map((CelestialBody body) async {
          return (await engine.getPositionForSite(
                  body: body, time: time, site: site))
              .fold<CelestialPosition?>(
                  (_) => null, (CelestialPosition value) => value);
        }),
      );
      if (!mounted ||
          generation != _bodyGeneration ||
          _lastBodyRequest == null) {
        return;
      }
      final Map<CelestialBody, SkyVector> directions =
          <CelestialBody, SkyVector>{};
      final Map<CelestialBody, double> radii = <CelestialBody, double>{};
      SkyVector? sunPosition;
      SkyVector? moonPosition;
      for (final CelestialPosition? position in positions) {
        final CelestialBody? body = position?.body;
        if (position == null ||
            body == null ||
            !position.altitude.isFinite ||
            !position.azimuth.isFinite) {
          continue;
        }
        final SkyVector direction =
            frame.horizontalDirection(position.altitude, position.azimuth);
        directions[body] = direction;
        final double? radius = _bodyRadiiKm[body];
        if (radius == null ||
            !position.distance.isFinite ||
            position.distance <= 0) {
          continue;
        }
        radii[body] = math.atan(radius / (position.distance * _auInKm));
        if (body == CelestialBody.sun) {
          sunPosition = direction * position.distance;
        }
        if (body == CelestialBody.moon) {
          moonPosition = direction * position.distance;
        }
      }
      double? illumination;
      if (sunPosition != null && moonPosition != null) {
        final double phaseCosine = (sunPosition - moonPosition)
            .normalized
            .dot(moonPosition.normalized * -1);
        illumination = ((1 + phaseCosine) / 2).clamp(0, 1);
      }
      _map?.updateBodies(directions,
          angularRadii: radii, illumination: illumination);
    } finally {
      if (mounted && generation == _bodyGeneration) {
        _bodyRequestPending = false;
        if (_lastBodyRequest == null) _syncFrame();
      }
    }
  }

  Future<void> _syncSensors() async {
    final int generation = ++_sensorGeneration;
    final StreamSubscription<dynamic>? previous = _sensor;
    _sensor = null;
    await previous?.cancel();
    if (!mounted ||
        !_foreground ||
        generation != _sensorGeneration ||
        _map == null) {
      return;
    }
    final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
    if (site == null) return;
    _motion.restartStream();
    _sensor = _orientation.receiveBroadcastStream(<double>[
      site.latitudeDegrees,
      site.longitudeDegrees
    ]).listen((dynamic sample) {
      if (!mounted ||
          generation != _sensorGeneration ||
          sample is! List<Object?> ||
          sample.length != 12) {
        return;
      }
      final List<double> parts =
          sample.take(6).whereType<num>().map((num n) => n.toDouble()).toList();
      if (parts.length != 6 || parts.any((double v) => !v.isFinite)) return;
      final bool accurate = sample[6] == true;
      if (_accurate != accurate) setState(() => _accurate = accurate);
      final SkyVector forward =
          SkyVector(parts[0], parts[1], parts[2]).normalized;
      final SkyVector up = SkyVector(parts[3], parts[4], parts[5]);
      final SkyVector tangent = up - forward * up.dot(forward);
      if (tangent.dot(tangent) > 0.5) {
        final Object? time = sample[10];
        final Object? screen = sample[11];
        if (time is! num || !time.isFinite || screen is! int) return;
        final Object? x = sample[7];
        final Object? y = sample[8];
        final Object? z = sample[9];
        final SkyVector? rate = x is num &&
                y is num &&
                z is num &&
                x.isFinite &&
                y.isFinite &&
                z.isFinite
            ? SkyVector(x.toDouble(), y.toDouble(), z.toDouble())
            : null;
        final SkyCamera pose = _motion.update(
          SkyCamera(forward, tangent.normalized),
          rate: rate,
          time: time.toDouble(),
          screen: screen,
          reliable: accurate,
          following: _map?.following ?? false,
        );
        _map?.updatePose(pose, accurate: accurate);
      }
    }, onError: (Object _) {
      if (mounted && generation == _sensorGeneration) _map?.noPose();
    }, onDone: () {
      if (mounted && generation == _sensorGeneration) _map?.noPose();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    unawaited(_keepAwake(foreground));
    if (foreground) _syncFrame();
    unawaited(_syncSensors());
  }

  /// Looking at the sky is hands-off: the screen stays on while the Map is open and in the foreground, so the phone
  /// does not sleep mid-view. It is released when the Map closes or the app goes to the background.
  Future<void> _keepAwake(bool on) async {
    if (kIsWeb) return;
    try {
      await (on ? WakelockPlus.enable() : WakelockPlus.disable());
    } on Object catch (error) {
      debugPrint('[SkyMap] Screen wake lock unavailable: $error');
    }
  }

  void _openObject(SkyMapController map, Offset point) {
    final SkyMapPainter? painter = _painter;
    if (_satellites != null && _satelliteFrame != null) {
      final SatelliteMarker? marker = painter?.satelliteAt(point);
      if (marker != null && painter!.satellites.contains(marker)) {
        unawaited(_showPath(
            map, SkyPathTarget.satellite(marker.orbit), _satelliteFrame!.utc));
        return;
      }
    }
    if (_pathTarget != null) {
      if (map.preview == null) return;
      if (painter?.hitsGuidance(point) ?? false) {
        map.alignPreview(aim: false);
        return;
      }
      final int? index = painter?.passIndexAt(point);
      if (index != null) _scrubPath(map, index);
      return;
    }
    if (painter?.hitsStation(point) ?? false) {
      _openPass(map);
      return;
    }
    if (map.passTrack != null) {
      final int? index = painter?.passIndexAt(point);
      if (index != null) {
        if (!_iss!.previewing) _centerWhenReady = true;
        _iss!.scrub(index);
        _refreshStation(map);
        return;
      }
    }
    if (painter?.hitsGuidance(point) ?? false) {
      if (map.stationSelected) {
        map.selectStation(guide: false);
        return;
      }
      map.clearSelection();
      return;
    }
    final Object? target = painter?.objectAt(point);
    if (target == null) {
      if (_previewUtc != null) return;
      setState(() {
        _controlsVisible = !_controlsVisible;
        _showRaisePrompt = false;
        painter?.showGuidance = _controlsVisible;
      });
      map.invalidate();
      return;
    }
    if (target == kIssObjectId) {
      _openPass(map);
      return;
    }
    if (_iss?.previewing ?? false) return;
    if (!map.select(target,
        patternCenter: target is SkyPattern
            ? SkySearchIndex.patternDirection(map.catalogue, target)
            : null)) {
      return;
    }
    final SkyStar? star = map.selected;
    final CelestialBody? body = map.selectedBody;
    final SkyPattern? pattern = map.catalogue.patterns[map.selectedPattern];
    if (star == null && body == null && pattern == null) return;

    final String? properName = star == null ? null : map.catalogue.nameOf(star);
    final String title =
        body?.displayName ?? pattern?.name ?? properName ?? star!.designation;
    final String? knownArticle =
        star == null ? null : map.catalogue.articleOf(star);
    final List<String> articles = <String>[
      if (body != null)
        switch (body) {
          CelestialBody.mercury => 'Mercury (planet)',
          CelestialBody.saturn => 'Saturn',
          _ => body.displayName,
        },
      if (pattern != null) '${pattern.name} (constellation)',
      if (knownArticle != null) knownArticle,
      if (star != null) star.designation,
      if (properName != null) '$properName (star)',
    ];
    final SkyFrame? frame = map.frame;
    final SkyVector? direction = map.targetDirection;
    final List<String> facts = <String>[
      if (frame != null && direction != null) ...<String>[
        'Altitude ${(math.asin(frame.zenith.dot(direction).clamp(-1.0, 1.0)) / degrees).toStringAsFixed(1)}°',
        'Azimuth ${((math.atan2(frame.east.dot(direction), frame.north.dot(direction)) / degrees) % 360).toStringAsFixed(1)}°',
      ],
      if (star != null)
        '${star.gaiaId == null ? 'V' : 'G'} magnitude ${star.magnitude.toStringAsFixed(2)}',
      if (pattern != null) 'IAU abbreviation ${pattern.code}',
    ];
    final String detail = facts.join(' · ');
    final String subtitle = star?.designation ??
        switch (body) {
          CelestialBody.sun => 'Star',
          CelestialBody.moon => 'Natural satellite',
          CelestialBody.pluto => 'Dwarf planet',
          null => 'Constellation',
          _ => 'Planet',
        };
    final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
    final bool showVisibility = _night == null &&
        _iss?.position == null &&
        body != null &&
        observer != null &&
        observerIsToday(observer, DateTime.now());
    unawaited(showAstrSheet<void>(
      context: context,
      builder: (BuildContext context) {
        final SkyPathTarget? path = _selectedTarget(map);
        final Widget? action =
            path == null ? null : _pathAction(map, path, sheet: context);
        if (showVisibility) {
          return CelestialDetailSheet(
            objectId: body.name,
            title: title,
            subtitle: subtitle,
            details: Column(spacing: AstrSpace.f8, children: <Widget>[
              Text(detail, style: AstrText.body),
              if (action != null) action,
            ]),
            expandTrivia: true,
            footer: AstrGlassButton(
              icon: TablerIcons.currentLocation,
              label: 'Center and track',
              onPressed: () {
                map.centerSelection();
                Navigator.of(context).pop();
              },
            ),
          );
        }
        return SkyObjectSheet(
          title: title,
          subtitle: subtitle,
          facts: detail,
          articleTitles: articles,
          onTrack: direction == null ? null : map.centerSelection,
          pathAction: action,
        );
      },
    ));
  }

  SkyPathTarget? _selectedTarget(SkyMapController map) {
    if (map.stationSelected) return null;
    if (map.selectedBody case final CelestialBody body) {
      return SkyPathTarget.moving(body.displayName, body);
    }
    final SkyVector? direction = map.targetDirection;
    if (direction == null) return null;
    final SkyStar? star = map.selected;
    final SkyPattern? pattern = map.catalogue.patterns[map.selectedPattern];
    final String? name = pattern != null
        ? '${pattern.name} centre'
        : star == null
            ? map.guidedTargetName
            : map.catalogue.nameOf(star) ?? star.designation;
    return name == null ? null : SkyPathTarget.fixed(name, direction);
  }

  Widget _pathAction(SkyMapController map, SkyPathTarget target,
          {BuildContext? sheet}) =>
      AstrGlassButton(
        label: 'Show path',
        icon: TablerIcons.route,
        compact: sheet == null,
        variant: AstrButtonVariant.glass,
        onPressed: () {
          if (sheet != null) Navigator.of(sheet).pop();
          unawaited(_showPath(map, target, _calendarUtc ?? _now));
        },
      );

  Future<void> _showPath(
      SkyMapController map, SkyPathTarget target, DateTime anchor) async {
    final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
    final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
    if (site == null || observer == null) return;
    if (_iss != null) _disableIss(map);
    final int request = ++_pathRequest;
    bool cancelled() =>
        !mounted ||
        request != _pathRequest ||
        site != ref.read(astronomyObserverSiteProvider);
    setState(() {
      _pathTarget = target;
      _pathFailed = false;
      _showRaisePrompt = false;
      _controlsVisible = true;
      _painter?.showGuidance = true;
      map.preview = null;
    });
    _syncFrame();
    SkyPath? path;
    try {
      path = await SkyPath.calculate(
          target: target,
          site: target.orbit == null ? site : _satelliteSite(site),
          anchor: anchor,
          engine: ref.read(qualifiedAstroEngineProvider),
          cancelled: cancelled);
    } on Exception catch (error) {
      debugPrint('Sky path unavailable: $error');
    }
    if (cancelled()) return;
    if (path == null) {
      setState(() => _pathFailed = true);
      return;
    }
    final IssLocalTime time =
        IssLocalTime(observer.location, reference: path.samples.first.utc);
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    final Map<int, String> labels = <int, String>{};
    for (int i = 0; i < path.samples.length; i++) {
      final DateTime utc = path.samples[i].utc;
      if (tz.TZDateTime.from(utc, zone).minute == 0) {
        labels[i] = time.clock(utc);
      }
    }
    _pathTime = time;
    map.preview = SkyPathPreview(path, anchor, _now, labels);
    _syncFrame();
    map.alignPreview(aim: map.following && target.canAim);
  }

  void _scrubPath(SkyMapController map, int index) {
    final SkyPathPreview? view = map.preview;
    if (view == null || index < 0 || index >= view.path.samples.length) return;
    setState(() {
      view.index = index;
      view.following = false;
    });
    _syncFrame();
  }

  void _shiftPath(SkyMapController map, int days) {
    final SkyPathPreview? view = map.preview;
    if (view == null) return;
    final tz.Location zone = tz.getLocation(view.path.site.timeZoneId);
    final tz.TZDateTime local = tz.TZDateTime.from(view.selected.utc, zone);
    final DateTime next = tz.TZDateTime(zone, local.year, local.month,
            local.day + days, local.hour, local.minute)
        .toUtc();
    // The right endpoint belongs to the displayed window for navigation.
    final DateTime anchor = view.index == view.path.samples.length - 1
        ? next.subtract(SkyPath.step)
        : next;
    unawaited(_showPath(map, view.path.target, anchor));
  }

  void _exitPath(SkyMapController map) {
    _pathRequest++;
    _pathTarget = null;
    _pathTime = null;
    map.clearSelection();
    _syncFrame();
  }

  Future<SkySearchIndex> _buildSearch(SkyCatalogue catalogue) async {
    final List<CelestialObject> objects =
        (await ref.read(catalogRepositoryProvider).getAllObjects())
            .getOrElse((_) => const <CelestialObject>[]);
    return SkySearchIndex(catalogue, deepSky: objects);
  }

  /// Points the Map at the object an Objects page named, through the same index the Map's search uses.
  Future<void> _findAndGuide(SkyMapController map, String text) async {
    final SkySearchIndex index = await (_search ??= _buildSearch(map.catalogue));
    if (!mounted) return;
    final List<SkySearchTarget> hits = index.search(text);
    SkySearchTarget? target;
    for (final SkySearchTarget hit in hits) {
      if (hit.name.toLowerCase() == text.toLowerCase()) target = hit;
    }
    target ??= hits.isEmpty ? null : hits.first;
    if (target == null) {
      _toast('Not on the Sky Map');
      return;
    }
    if (target.id == kIssObjectId) {
      await _searchStation(map);
      return;
    }
    map.guideTo(
      name: target.name,
      body: target.body,
      star: target.star,
      pattern: target.pattern,
      direction: target.direction,
    );
    if (map.pointing == Pointing.unavailable) unawaited(_syncSensors());
  }

  Future<void> _searchSky(SkyMapController map) async {
    if (_searchOpen) return;
    _searchOpen = true;
    try {
      final SkySearchIndex index =
          await (_search ??= _buildSearch(map.catalogue));
      if (!mounted) return;
      final SkySearchOutcome? outcome = await showAstrSheet<SkySearchOutcome>(
        context: context,
        builder: (BuildContext context) => SkySearchSheet(index: index),
      );
      if (!mounted || outcome == null) return;
      final SkySearchTarget target;
      switch (outcome) {
        case SkySearchCatalogue(:final String text):
          // The hand-over comes first, before any history, selection or camera change: the Map's own
          // results, its ten-entry history and the preview stay as they were. The text goes as the URI-encoded
          // `q`, with a mark that is new for each hand-over so the same text still prefills again.
          context.go(CatalogueHandoff.location(text,
              token: DateTime.now().microsecondsSinceEpoch.toRadixString(36)));
          return;
        case SkySearchTarget():
          target = outcome;
      }
      if (target.id == kIssObjectId) {
        await _searchStation(map);
        await index.remember(target);
        return;
      }
      if (_iss != null) _disableIss(map);
      final Object? object = target.body ?? target.star ?? target.pattern;
      if (map.tracking &&
          (object == null
              ? map.guidedTargetName == target.name
              : map.matchesSelection(object))) {
        map.clearSelection();
        return;
      }
      map.guideTo(
        name: target.name,
        body: target.body,
        star: target.star,
        pattern: target.pattern,
        direction: target.direction,
      );
      if (map.pointing == Pointing.unavailable) unawaited(_syncSensors());
      try {
        await index.remember(target);
      } on Exception catch (error) {
        debugPrint('Sky map search history: $error');
      }
    } finally {
      _searchOpen = false;
    }
  }

  void _toast(String text) =>
      showAstrToast(context, text, duration: const Duration(seconds: 2));

  void _toggleArt(SkyMapController map) {
    map.setArt(value: !map.showArt);
    _toast(map.showArt
        ? 'Turning on constellation art'
        : 'Turning off Constellation art');
  }

  AstronomyObserverSite _satelliteSite(AstronomyObserverSite base) =>
      satellitePositionSite(base, ref.read(issObserverSiteProvider).value);

  void _toggleSatellites(SkyMapController map) {
    final bool enable = _satellites == null;
    _toast(enable ? 'Showing Satellites' : 'Hiding Satellites');
    _satellites?.dispose();
    _satellites = null;
    _satelliteCopy = null;
    _satelliteWorkerStarted = false;
    _satelliteRefreshing = false;
    _satelliteRetry = null;
    _satelliteFrame = null;
    _painter!.satellites = const <SatelliteMarker>[];
    setState(() => _satelliteStatus = enable ? 'Loading satellites…' : null);
    map.invalidate();
    if (!enable) return;
    final SkySatellites layer = _newSatelliteLayer(map);
    _satellites = layer;
    _syncFrame();
    unawaited(_loadSatellites(layer));
  }

  SkySatellites _newSatelliteLayer(SkyMapController map) {
    late final SkySatellites layer;
    return layer = SkySatellites((SatellitePositions positions) {
      if (!mounted || !identical(_satellites, layer) || _satelliteFrame != positions.frame) return;
      _painter!.satellites = positions.markers;
      final String? status =
          positions.hasData ? null : 'No satellite positions for this time';
      if (_satelliteStatus != status) setState(() => _satelliteStatus = status);
      map.invalidate();
      _resolveSatelliteHandoff(map, positions);
    }, () {
      if (!mounted || !identical(_satellites, layer)) return;
      _satelliteCopy = null;
      _painter!.satellites = const <SatelliteMarker>[];
      setState(() => _satelliteStatus = 'Could not read satellite positions');
      map.invalidate();
      if (!_satelliteRefreshing) _failSatelliteHandoff();
    });
  }

  SkySatellites _useSatelliteCopy(SkySatellites layer, CelestrakActiveCopy copy) {
    if (_satelliteCopy?.requestedAt == copy.requestedAt) return layer;
    final SkySatellites worker;
    if (_satelliteWorkerStarted) {
      layer.dispose();
      worker = _newSatelliteLayer(_map!);
      _satellites = worker;
    } else {
      worker = layer;
    }
    _satelliteCopy = copy;
    _satelliteWorkerStarted = true;
    if (_satelliteFrame case final SatelliteFrame frame) worker.update(frame);
    unawaited(worker.start(copy.body, fetchedAt: copy.requestedAt));
    return worker;
  }

  /// Starts a hand-over from Objects: the Map's own satellite layer is shown and
  /// the one satellite is selected once its position is on the Map. The station
  /// keeps its own route. Nothing is fetched here that the layer would not fetch
  /// for a person who turned it on.
  void _beginSatelliteHandoff(SkyMapController map, String norad) {
    _handoff = norad;
    if (_satellites == null) _toggleSatellites(map);
  }

  /// Selects a usable handed-over position on either side of the horizon.
  void _resolveSatelliteHandoff(SkyMapController map, SatellitePositions positions) {
    final String? norad = _handoff;
    if (norad == null) return;
    for (final SatelliteMarker target in positions.markers) {
      if (target.orbit.identity.providerId == norad) {
        _handoff = null;
        unawaited(_showPath(map, SkyPathTarget.satellite(target.orbit), positions.frame.utc));
        return;
      }
    }
    if (!_satelliteRefreshing) _failSatelliteHandoff();
  }

  /// The layer could not give positions at all: the hand-over ends with the
  /// same plain words, and the layer's own status says why.
  void _failSatelliteHandoff() {
    if (_handoff == null) return;
    _handoff = null;
    _toast('Satellite position unavailable right now');
  }

  Future<void> _loadSatellites(SkySatellites initialLayer) async {
    SkySatellites layer = initialLayer;
    bool current() => mounted && identical(layer, _satellites);
    _satelliteRefreshing = true;
    try {
      final OrbitProviderClients clients =
          await ref.read(orbitProviderClientsProvider.future);
      if (!current()) return;
      final CelestrakOrbitClient client = clients.celestrak;
      final CelestrakActiveCopy? saved = await client.latestActiveGroup();
      if (!current()) return;
      if (saved != null) layer = _useSatelliteCopy(layer, saved);
      final CelestrakResponse response = await client.activeGroup();
      if (!mounted || !current()) return;
      if (response.body != null) {
        final CelestrakActiveCopy? refreshed = await client.latestActiveGroup();
        if (!current() || refreshed == null) return;
        layer = _useSatelliteCopy(layer, refreshed);
        _satelliteRetry = refreshed.requestedAt.add(CelestrakDataset.gp.cadence);
        return;
      }
      final OrbitNotFetched failure = response.failure!;
      String status;
      if (failure.failure == OrbitFetchFailure.cadenceWait &&
          failure.retryAt != null) {
        _satelliteRetry = failure.retryAt;
        // Round up to the first full minute when a request is allowed.
        final DateTime local = failure.retryAt!.toLocal().add(
            const Duration(microseconds: Duration.microsecondsPerMinute - 1));
        final String time = TimeOfDay.fromDateTime(local).format(context);
        status = 'Satellite update due at $time (device time)';
      } else {
        status = switch (failure.failure) {
          OrbitFetchFailure.providerStopped =>
            'Satellite updates paused by provider',
          OrbitFetchFailure.offline => 'Offline · No saved satellite data',
          OrbitFetchFailure.timeout => 'Satellite download timed out',
          OrbitFetchFailure.backingOff => 'Satellite connection interrupted',
          OrbitFetchFailure.policyStateUnavailable =>
            'Cannot read satellite request history',
          OrbitFetchFailure.unsupportedPlatform ||
          OrbitFetchFailure.notApproved =>
            'Satellite updates unavailable on this device',
          _ => 'Could not read satellite data',
        };
      }
      if (_satelliteCopy == null) {
        setState(() => _satelliteStatus = status);
        _failSatelliteHandoff();
      }
    } on Object {
      if (current() && _satelliteCopy == null) {
        setState(() => _satelliteStatus = 'Could not load satellite data');
        _failSatelliteHandoff();
      }
    } finally {
      if (current()) {
        _satelliteRefreshing = false;
        // The worker may already have answered while the refresh was pending.
        // Recheck on the next position frame before closing the hand-off.
        if (_satelliteFrame case final SatelliteFrame frame when _handoff != null) {
          layer.update(frame, force: true);
        }
      }
    }
  }

  void _updateSatellites(AstronomyObserverSite? site, DateTime instant) {
    final SkySatellites? layer = _satellites;
    if (layer == null || !_foreground) return;
    // A restart without a copy can leave a request pending. Only finish
    // that request while the layer is visible, using the real provider clock.
    final DateTime? retry = _satelliteRetry;
    if (retry != null &&
        site != null &&
        !ref.read(orbitClockProvider)().isBefore(retry) &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _satelliteRetry = null;
      if (_satelliteCopy == null) setState(() => _satelliteStatus = 'Loading satellites…');
      unawaited(_loadSatellites(layer));
    }
    final SatelliteFrame? frame =
        site == null ? null : (site: _satelliteSite(site), utc: instant);
    final SatelliteFrame? prior = _satelliteFrame;
    if (frame == prior) return;
    final bool cleared = frame == null ||
        frame.site != prior?.site ||
        _previewUtc != null ||
        frame.utc.difference(prior!.utc).abs() > const Duration(seconds: 2);
    if (cleared) {
      _painter!.satellites = const <SatelliteMarker>[];
      _map!.invalidate();
    }
    _satelliteFrame = frame;
    // Markers just cleared must be placed again, even for the very frame the layer last answered (a preview's
    // five-minute sample can be exactly that frame).
    if (frame != null) layer.update(frame, force: cleared);
  }

  Future<void> _searchStation(SkyMapController map) async {
    final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
    if (site == null) return;
    final int request = ++_pathRequest;
    bool current() =>
        mounted &&
        request == _pathRequest &&
        site == ref.read(astronomyObserverSiteProvider);
    final DateTime? selected = _calendarUtc ?? map.station?.instantUtc;
    try {
      final OrbitLookup result = await ref
          .read(issObservingProvider)
          .resolveOrbit(IssTrackingController.stationAlias,
              inputsCurrent: current);
      if (!current()) return;
      if (result
          case OrbitSolutionFound(orbit: final CelestrakSolution orbit)) {
        await ref.read(issObserverSiteResultProvider.future);
        if (!current()) return;
        await _showPath(map, SkyPathTarget.satellite(orbit), selected ?? _now);
        return;
      }
    } on Object catch (error) {
      debugPrint('ISS orbit unavailable: $error');
    }
    if (current()) _toast('ISS orbit unavailable');
  }

  DateTime? get _previewUtc =>
      (_map?.preview?.following ?? true ? null : _map!.preview!.selected.utc) ??
      ((_iss?.previewing ?? false) || !(_iss?.tracking.isLive ?? true)
          ? _map?.station?.instantUtc
          : null) ??
      _calendarUtc;

  /// Back to the live moment without closing the preview: it follows the clock again from the present.
  void _resumeLive(SkyMapController map) {
    final SkyPathPreview? view = map.preview;
    if (view == null) return;
    _nightRequest++;
    if (_night != null) setState(() => _night = null);
    final int? current = view.path.current(_now);
    if (current == null) {
      unawaited(_showPath(map, view.path.target, _now));
      return;
    }
    setState(() {
      view.following = true;
      view.index = current;
      view.nowIndex = current;
    });
    _syncFrame();
  }

  void _live(SkyMapController map) {
    _nightRequest++;
    _night = null;
    if (_iss != null) _disableIss(map);
    _exitPath(map);
  }

  Future<void> _chooseNight(
      SkyMapController map, AstronomyObserverSite site) async {
    final tz.Location zone = tz.getLocation(site.timeZoneId);
    final DateTime today = tz.TZDateTime.from(_now, zone);
    final DateTime selected =
        observingFrameOf(tz.TZDateTime.from(_previewUtc ?? _now, zone));
    final DateTime? picked = await showAstrSheet<DateTime>(
      context: context,
      builder: (BuildContext sheet) => NightPickerSheet(
        selected: selected,
        first: DateTime(today.year, today.month, today.day - 10),
        last: DateTime(today.year, today.month, today.day + 10),
        today: today,
        closeIcon: TablerIcons.x,
        onSelect: (DateTime day) => Navigator.pop(sheet, day),
      ),
    );
    if (!mounted ||
        picked == null ||
        site != ref.read(astronomyObserverSiteProvider)) {
      return;
    }
    final int request = ++_nightRequest;
    AstronomyOutcome<ObservingNight>? result;
    try {
      result = await ref
          .read(qualifiedObservingEphemerisProvider)
          .observingNightForSite(
              civilDate: observingFrameOf(picked), site: site);
    } on Exception catch (error) {
      debugPrint('Night unavailable: $error');
    }
    if (!mounted ||
        request != _nightRequest ||
        site != ref.read(astronomyObserverSiteProvider)) {
      return;
    }
    if (result
        case AstronomyComputed<ObservingNight>(
          value: final NightInterval night
        )) {
      final SkyPathTarget? target = _pathTarget;
      if (_iss != null) _disableIss(map);
      setState(() {
        _night = night;
        _showRaisePrompt = false;
        _controlsVisible = true;
      });
      if (target != null && target.orbit == null) {
        await _showPath(map, target, night.start.toUtc());
      } else {
        _exitPath(map);
      }
    } else {
      _toast(result is AstronomyComputed<ObservingNight>
          ? 'The sun does not set on this date'
          : 'Night unavailable for this date');
    }
  }

  void _enableIss(SkyMapController map, {int? passId}) {
    _showRaisePrompt = false;
    _centerWhenReady = true;
    final IssSkySession session = IssSkySession(passId: passId);
    _iss = session;
    _issSubscription = ref.listenManual<IssTracking>(
      issTrackingProvider(IssObserving.objectId),
      (_, IssTracking next) {
        if (!mounted || session != _iss) return;
        session.update(next);
        _refreshStation(map);
      },
      fireImmediately: true,
    );
  }

  void _disableIss(SkyMapController map) {
    _issSubscription?.close();
    _issSubscription = null;
    _iss = null;
    _centerWhenReady = false;
    if (map.stationSelected) map.clearSelection();
    _refreshStation(map);
  }

  void _refreshStation(SkyMapController map) {
    _syncFrame();
    if (_centerWhenReady && map.station != null) {
      _centerWhenReady = false;
      map.selectStation(guide: map.following);
    }
    setState(() {});
  }

  void _openPass(SkyMapController map) {
    final IssSkySession? session = _iss;
    final IssSkyTrack? track = session?.track;
    if (session == null || session.previewing) return;
    if (track == null) {
      unawaited(_searchStation(map));
      return;
    }
    session.scrub(track.peakIndex);
    _refreshStation(map);
  }

  String _stationStatus(IssSkySession session) {
    if (session.tracking.position
        case IssUnavailable<IssPositionReading>(:final IssRefusal refusal)) {
      return issRefusalWords(refusal).text;
    }
    if (session.position == null) return 'Loading ISS data';
    return <String>[
      if (session.previewUnavailable) 'Pass preview unavailable',
      if (session.tracking.orbit?.provisionalLimit ?? false)
        'Provisional orbit · Times approximate',
      if (session.tracking.orbit?.notice == IssOrbitNotice.offline)
        'Offline · Saved orbit',
      if (session.tracking.orbit?.notice == IssOrbitNotice.paused)
        'Orbit updates paused',
    ].join(' · ');
  }

  Widget _stationPanel(
      SkyMapController map, IssSkySession session, AstrContext? observer) {
    final IssPositionReading? p = map.station;
    final String status = _stationStatus(session);
    final IssSkyTrack? path = session.previewing ? session.track : null;
    final IssLocalTime? time = observer == null || p == null
        ? null
        : IssLocalTime(observer.location,
            reference: path?.samples.first.instantUtc ?? p.instantUtc);
    final String mode = path != null
        ? 'Preview'
        : session.tracking.isLive
            ? 'Live'
            : 'Selected time';
    final String label = p == null || time == null
        ? 'ISS'
        : 'ISS · $mode · ${time.day(p.instantUtc)} · ${time.preciseClock(p.instantUtc)} · ${IssWords.degrees(p.altitudeDegrees)} '
            '${IssWords.compass(p.azimuthDegrees)}${p.altitudeDegrees < 0 ? ' · Below horizon' : ''}';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
      child: AstrGlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f5,
          children: <Widget>[
            if (path != null && time != null) ...<Widget>[
              Text(label, textAlign: TextAlign.center, style: AstrText.labelMd),
              AstrPassGraph(
                altitudes: path.altitudes,
                index: session.index,
                labelForIndex: (int i) {
                  final IssPositionReading step = path.samples[i];
                  return '${time.preciseClock(step.instantUtc)} · '
                      '${IssWords.degrees(step.altitudeDegrees)} altitude';
                },
                onChanged: (int i) {
                  session.scrub(i);
                  _refreshStation(map);
                },
              ),
              AstrGraphAxis(labels: <String>[
                time.clock(path.samples.first.instantUtc),
                'Altitude',
                time.clock(path.samples.last.instantUtc),
              ]),
              Row(spacing: AstrSpace.f8, children: <Widget>[
                Expanded(
                    child: AstrGlassButton(
                  label: map.following || map.pointing == Pointing.unavailable
                      ? 'Center'
                      : 'Aim phone',
                  wrapLabel: true,
                  variant: AstrButtonVariant.glass,
                  onPressed: () => map.selectStation(
                      guide: !map.following &&
                          map.pointing != Pointing.unavailable),
                )),
                Expanded(
                    child: AstrGlassButton(
                  label: 'Now',
                  wrapLabel: true,
                  onPressed: () {
                    _live(map);
                  },
                )),
              ]),
            ] else ...<Widget>[
              if (p != null)
                Text(label,
                    style: AstrText.labelMd, textAlign: TextAlign.center),
              AstrGlassButton(label: 'Now', onPressed: () => _live(map)),
            ],
            if (status.isNotEmpty)
              Text(status,
                  textAlign: TextAlign.center, style: AstrText.labelSm),
          ],
        ),
      ),
    );
  }

  void _close() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    final AstronomyObserverSite? site =
        ref.watch(astronomyObserverSiteProvider);
    ref.listen<AstronomyObserverSite?>(astronomyObserverSiteProvider,
        (AstronomyObserverSite? previous, AstronomyObserverSite? next) {
      if (previous != next) {
        _nightRequest++;
        _night = null;
      }
      if (_pathTarget != null && previous != next && _map != null) {
        _exitPath(_map!);
      } else {
        _syncFrame();
      }
      if (previous?.latitudeDegrees != next?.latitudeDegrees ||
          previous?.longitudeDegrees != next?.longitudeDegrees) {
        unawaited(_syncSensors());
      }
    });
    final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
    final SkyMapController? map = _map;
    if (_satellites != null) {
      ref.listen(issObserverSiteProvider,
          (_, CurrentInput<IssObserverSite> next) => _syncFrame());
    }
    final DateTime? shown = _previewUtc;
    final Duration tolerance =
        map?.preview == null ? Duration.zero : map!.preview!.path.interval ~/ 2;
    final Duration offset = shown?.difference(_now) ?? Duration.zero;
    final bool future = offset > tolerance;
    final bool past = offset < -tolerance;
    final bool narrow = MediaQuery.sizeOf(context).width < AstrLayout.w377;
    String? place = observer?.location.placeName ?? observer?.location.name;
    if (shown != null && observer != null) {
      final IssLocalTime local =
          IssLocalTime(observer.location, reference: shown);
      final NightInterval? night = _night;
      if (night != null && map?.preview == null) {
        final String range = !night.hasSunset && !night.hasSunrise
            ? 'Polar night'
            : '${local.clock(night.start)}–${local.clock(night.end)}';
        final String separator = narrow ? '\n' : ' · ';
        place = '${local.day(night.frameStart)}$separator$range';
      } else {
        place = local.dayClock(shown);
      }
    }
    final bool hasPanel = _iss != null || _pathTarget != null;
    if (map != null) {
      WidgetsBinding.instance.addPostFrameCallback(_measureControls);
    }
    return Scaffold(
      backgroundColor: AstrRoles.ink,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (site == null)
            const AstrStatus(
                kind: AstrStatusKind.unavailable,
                title: 'Choose an observing location')
          else if (_failed)
            AstrStatus(
                kind: AstrStatusKind.error,
                title: 'Sky catalogue unavailable',
                actionLabel: 'Retry',
                onAction: _load)
          else if (map == null)
            const AstrStatus(
                kind: AstrStatusKind.loading, title: 'Loading sky map')
          else if (map.frame == null)
            const AstrStatus(
                kind: AstrStatusKind.unavailable,
                title: 'Sky positions unavailable for this date')
          else
            LayoutBuilder(builder: (BuildContext context, BoxConstraints box) {
              map.resize(box.biggest);
              return Listener(
                onPointerDown: (PointerDownEvent event) =>
                    map.pointerDown(event.pointer),
                onPointerUp: (PointerUpEvent event) =>
                    map.pointerUp(event.pointer),
                onPointerCancel: (PointerCancelEvent event) =>
                    map.pointerUp(event.pointer),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (ScaleStartDetails event) =>
                      map.startGesture(event.localFocalPoint),
                  onScaleUpdate: (ScaleUpdateDetails event) => map.moveGesture(
                      event.localFocalPoint, event.scale, event.pointerCount),
                  onTapUp: (TapUpDetails event) =>
                      _openObject(map, event.localPosition),
                  child: RepaintBoundary(child: CustomPaint(painter: _painter)),
                ),
              );
            }),
          if (_controlsVisible || map?.frame == null)
            SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: narrow ? AstrSpace.f5 : AstrSpace.f13,
                    vertical: AstrSpace.f13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Column(key: _headerControls, children: <Widget>[
                      Row(children: <Widget>[
                        AstrHitTarget(
                          onPressed: _close,
                          child: AstrGlassTile(
                            icon: TablerIcons.chevronLeft,
                            label: 'Back to previous screen',
                            size: AstrTileSize.sm,
                            onPressed: _close,
                          ),
                        ),
                        if (map != null && site != null)
                          AstrHitTarget(
                            onPressed: () => _chooseNight(map, site),
                            child: AstrGlassTile(
                              icon: future
                                  ? TablerIcons.calendarFilled
                                  : TablerIcons.calendar,
                              label: 'Choose a night',
                              size: AstrTileSize.sm,
                              onPressed: () => _chooseNight(map, site),
                            ),
                          ),
                        Expanded(
                          child: Semantics(
                            customSemanticsActions: <CustomSemanticsAction,
                                VoidCallback>{
                              const CustomSemanticsAction(
                                  label: 'Sky map credits'): _credits,
                            },
                            child: GestureDetector(
                              onLongPress: _credits,
                              child: Column(children: <Widget>[
                                Text('Sky Map',
                                    style: AstrText.title,
                                    textAlign: TextAlign.center),
                                if (place != null)
                                  Text(place,
                                      style: AstrText.labelSm,
                                      textAlign: TextAlign.center,
                                      maxLines: shown == null ? 1 : 2,
                                      overflow: TextOverflow.ellipsis),
                              ]),
                            ),
                          ),
                        ),
                        if (map != null) ...<Widget>[
                          AstrHitTarget(
                            onPressed: () => _toggleSatellites(map),
                            child: AstrGlassTile(
                              icon: TablerIcons.satellite,
                              label: _satellites == null
                                  ? 'Show satellites'
                                  : 'Hide satellites',
                              size: AstrTileSize.sm,
                              selected: _satellites != null,
                              onPressed: () => _toggleSatellites(map),
                            ),
                          ),
                          AstrHitTarget(
                            onPressed: () => _toggleArt(map),
                            child: AstrGlassTile(
                              icon: TablerIcons.hierarchy,
                              label: 'Show constellations',
                              size: AstrTileSize.sm,
                              selected: map.showArt,
                              onPressed: () => _toggleArt(map),
                            ),
                          ),
                        ],
                      ]),
                      if (map != null && (future || past))
                        Center(
                            child: Semantics(
                                button: true,
                                hint: 'Return to now',
                                child: AstrToast(
                                    message: future
                                        ? 'Showing Future'
                                        : 'Showing Past',
                                    onDismiss: () => _live(map)))),
                      if (_satelliteStatus case final String status)
                        Text(status,
                            style: AstrText.labelSm,
                            textAlign: TextAlign.center),
                    ]),
                    if (map != null && site != null)
                      Expanded(
                          child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                            key: hasPanel ? _bottomControls : null,
                            constraints: BoxConstraints(
                              maxHeight: !hasPanel
                                  ? double.infinity
                                  : math.max(
                                      AstrSpace.f89,
                                      MediaQuery.sizeOf(context).height / 2 -
                                          MediaQuery.paddingOf(context).bottom -
                                          AstrSpace.f55),
                            ),
                            child: SingleChildScrollView(
                              reverse: true,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    if (_pathTarget
                                        case final SkyPathTarget target)
                                      SkyPathPanel(
                                        target: target,
                                        preview: map.preview,
                                        time: _pathTime,
                                        failed: _pathFailed,
                                        onShift: (int days) =>
                                            _shiftPath(map, days),
                                        onScrub: (int index) =>
                                            _scrubPath(map, index),
                                        onNow: () => _resumeLive(map),
                                        onClose: () => _live(map),
                                      )
                                    else if (_iss == null &&
                                        map.guidedTargetName != null &&
                                        _selectedTarget(map) != null)
                                      _pathAction(map, _selectedTarget(map)!),
                                    if (_iss case final IssSkySession session)
                                      _stationPanel(map, session, observer),
                                    if (_pointingHint(map)
                                        case final String hint)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                            bottom: AstrSpace.f8),
                                        child: Semantics(
                                          liveRegion: true,
                                          child: Text(hint,
                                              style: AstrText.labelSm,
                                              textAlign: TextAlign.center),
                                        ),
                                      ),
                                    if (_pathTarget == null &&
                                        !(_iss?.previewing ?? false))
                                      Center(
                                        child: _SkySearchCompass(
                                          map: map,
                                          onPressed: () =>
                                              unawaited(_searchSky(map)),
                                        ),
                                      ),
                                  ]),
                            )),
                      )),
                  ],
                ),
              ),
            ),
          if (_showRaisePrompt && map?.frame != null && site != null)
            _RaisePhonePrompt(
              onDone: () => setState(() => _showRaisePrompt = false),
            ),
        ],
      ),
    );
  }

  String? _pointingHint(SkyMapController map) {
    if (_pathTarget != null &&
        (map.preview == null || map.guidedTargetName == null)) {
      return null;
    }
    if (map.selectedBody == CelestialBody.sun) return null;
    if (map.stationSelected && map.guidedTargetName == null) return null;
    if (map.pointing == Pointing.unavailable) {
      final String? target = map.guidedTargetName;
      return target == null ? 'Phone tracking unavailable' : 'Target: $target';
    }
    if (!_accurate) return 'Move your phone in a figure eight to calibrate';
    if (map.guidedTargetName case final String name) {
      return map.following
          ? 'Tracking $name'
          : 'Raise your phone to find $name';
    }
    return null;
  }

  void _credits() {
    showLicensePage(context: context, applicationName: 'Astr');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_keepAwake(false));
    _issSubscription?.close();
    _satellites?.dispose();
    _clock?.cancel();
    unawaited(_sensor?.cancel());
    _map?.dispose();
    super.dispose();
  }
}

class _SkySearchCompass extends StatelessWidget {
  const _SkySearchCompass({required this.map, required this.onPressed});

  final SkyMapController map;
  final VoidCallback onPressed;
  static const List<String> _directions = <String>['N', 'E', 'S', 'W'];

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: AstrSpace.f89,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ListenableBuilder(
                  listenable: map,
                  builder: (BuildContext context, Widget? child) {
                    return Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        for (int i = 0; i < 8; i++)
                          Transform.translate(
                            offset: Offset(
                                  math.sin(i * math.pi / 4 - map.heading),
                                  -math.cos(i * math.pi / 4 - map.heading),
                                ) *
                                AstrSpace.f34,
                            child: i.isEven
                                ? Text(_directions[i ~/ 2],
                                    style: AstrText.labelSm)
                                : DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AstrRoles.muted,
                                    ),
                                    child: const SizedBox.square(
                                        dimension: AstrSpace.f3),
                                  ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          AstrHitTarget(
            onPressed: onPressed,
            child: AstrGlassTile(
              icon: TablerIcons.search,
              label: 'Search sky map',
              round: true,
              size: AstrTileSize.sm,
              selected: map.following,
              onPressed: onPressed,
            ),
          ),
        ],
      ),
    );
  }
}

class _RaisePhonePrompt extends StatefulWidget {
  const _RaisePhonePrompt({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_RaisePhonePrompt> createState() => _RaisePhonePromptState();
}

class _RaisePhonePromptState extends State<_RaisePhonePrompt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: AstrTime.f144,
    animationBehavior: AnimationBehavior.preserve,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _animation.addStatusListener(_onStatus);
    unawaited(_animation.forward());
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) widget.onDone();
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reducedMotion = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
          child: AnimatedBuilder(
            animation: _animation,
            builder: (BuildContext context, Widget? child) {
              final double t = _animation.value;
              return Opacity(
                opacity: reducedMotion ? 1 : ((1 - t) / 0.14).clamp(0, 1),
                child: child,
              );
            },
            child: AstrGlassCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: AstrSpace.f89,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Icon(
                            TablerIcons.deviceMobile,
                            size: AstrSpace.f55,
                            color: AstrRoles.muted,
                          ),
                          AnimatedBuilder(
                            animation: _animation,
                            builder: (BuildContext context, Widget? child) {
                              const Interval rise = Interval(0, 0.86,
                                  curve: AstrCurves.orbitInOut);
                              final double progress =
                                  rise.transform(_animation.value);
                              return Transform.translate(
                                offset: Offset(
                                    0,
                                    reducedMotion
                                        ? 0
                                        : AstrSpace.f34 * (1 - 2 * progress)),
                                child: child,
                              );
                            },
                            child: Icon(
                              TablerIcons.arrowBigUpLines,
                              size: AstrSpace.f34,
                              color: AstrRoles.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Raise your phone to follow the sky',
                      style: AstrText.heading
                          .copyWith(fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
