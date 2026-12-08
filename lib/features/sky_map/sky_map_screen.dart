import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/providers/astronomy_observer_site_provider.dart';
import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../astronomy/domain/entities/celestial_position.dart';
import '../astronomy/domain/repositories/i_astro_engine.dart';
import '../astronomy/presentation/providers/astro_engine_provider.dart';
import '../context/domain/entities/astr_context.dart';
import '../context/presentation/providers/astr_context_provider.dart';
import 'gaia_sky_tiles.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_map_controller.dart';
import 'sky_map_painter.dart';
import 'sky_object_sheet.dart';

class SkyMapScreen extends ConsumerStatefulWidget {
  const SkyMapScreen({super.key});

  @override
  ConsumerState<SkyMapScreen> createState() => _SkyMapScreenState();
}

class _SkyMapScreenState extends ConsumerState<SkyMapScreen>
    with WidgetsBindingObserver {
  static const EventChannel _orientation = EventChannel('astr/sky_orientation');
  AssetBundle? _bundle;
  SkyMapController? _map;
  SkyMapPainter? _painter;
  Timer? _clock;
  StreamSubscription<dynamic>? _sensor;
  bool _foreground = true;
  int _sensorGeneration = 0;
  bool _failed = false;
  bool _accurate = true;
  AstronomyObserverSite? _bodySite;
  DateTime? _lastBodyRequest;
  bool _bodyRequestPending = false;
  int _bodyGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(seconds: 3), (_) => _syncFrame());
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
    final DateTime now = DateTime.now().toUtc();
    final SkyFrame? frame = site == null
        ? null
        : SkyFrame.at(now, site.latitudeDegrees, site.longitudeDegrees);
    final bool availabilityChanged = (map.frame == null) != (frame == null);
    map.updateFrame(frame);
    if (availabilityChanged) setState(() {});
    if (_bodySite != site || frame == null) {
      _bodySite = site;
      _lastBodyRequest = null;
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
        CelestialBody.values
            .where((CelestialBody body) => body != CelestialBody.pluto)
            .map((CelestialBody body) async {
          return (await engine.getPositionForSite(
                  body: body, time: time, site: site))
              .fold<CelestialPosition?>(
                  (_) => null, (CelestialPosition value) => value);
        }),
      );
      if (!mounted || generation != _bodyGeneration) return;
      final Map<CelestialBody, SkyVector> directions =
          <CelestialBody, SkyVector>{};
      for (final CelestialPosition? position in positions) {
        final CelestialBody? body = position?.body;
        if (position == null ||
            body == null ||
            !position.altitude.isFinite ||
            !position.azimuth.isFinite) {
          continue;
        }
        directions[body] =
            frame.horizontalDirection(position.altitude, position.azimuth);
      }
      _map?.updateBodies(directions);
    } finally {
      if (mounted && generation == _bodyGeneration) _bodyRequestPending = false;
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
    _sensor = _orientation.receiveBroadcastStream(<double>[
      site.latitudeDegrees,
      site.longitudeDegrees
    ]).listen((dynamic sample) {
      if (!mounted ||
          generation != _sensorGeneration ||
          sample is! List<Object?> ||
          sample.length != 7) {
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
        _map?.updatePose(SkyCamera(forward, tangent.normalized),
            accurate: accurate);
      }
    }, onError: (Object _) {
      if (mounted && generation == _sensorGeneration) _map?.noPose();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (foreground) _syncFrame();
    unawaited(_syncSensors());
  }

  void _openObject(SkyMapController map, Offset point) {
    map.select(point);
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
    unawaited(showAstrSheet<void>(
        context: context,
        builder: (BuildContext context) => SkyObjectSheet(
              title: title,
              subtitle: star?.designation ??
                  (body == CelestialBody.sun
                      ? 'Star'
                      : body == CelestialBody.moon
                          ? 'Natural satellite'
                          : body != null
                              ? 'Planet'
                              : 'Constellation'),
              facts: facts.join(' · '),
              articleTitles: articles,
              onTrack: direction == null ? null : map.centerSelection,
            )));
  }

  void _close() => context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    final AstronomyObserverSite? site =
        ref.watch(astronomyObserverSiteProvider);
    ref.listen(astronomyObserverSiteProvider, (_, __) {
      _syncFrame();
      unawaited(_syncSensors());
    });
    final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
    final String? place =
        observer?.location.placeName ?? observer?.location.name;
    final SkyMapController? map = _map;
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
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (ScaleStartDetails event) =>
                    map.startGesture(event.localFocalPoint),
                onScaleUpdate: (ScaleUpdateDetails event) => map.moveGesture(
                    event.localFocalPoint, event.scale, event.pointerCount),
                onTapUp: (TapUpDetails event) =>
                    _openObject(map, event.localPosition),
                child: RepaintBoundary(child: CustomPaint(painter: _painter)),
              );
            }),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AstrSpace.f13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(children: <Widget>[
                    AstrGlassTile(
                        icon: Ionicons.close,
                        label: 'Close sky map',
                        round: true,
                        onPressed: _close),
                    const SizedBox(width: AstrSpace.f13),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                          Text('Sky map', style: AstrText.title),
                          if (place != null)
                            Text(place,
                                style: AstrText.labelSm,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                        ])),
                    AstrGlassTile(
                        icon: Ionicons.compass,
                        label: 'Follow phone',
                        round: true,
                        selected: map?.following ?? false,
                        onPressed:
                            map == null || map.pointing == Pointing.unavailable
                                ? null
                                : map.following
                                    ? map.leaveFollow
                                    : map.follow),
                    const SizedBox(width: AstrSpace.f8),
                    AstrGlassTile(
                        icon: Ionicons.image,
                        label: 'Constellation art',
                        round: true,
                        selected: map?.showArt ?? false,
                        onPressed: map == null
                            ? null
                            : () => map.setArt(value: !map.showArt)),
                  ]),
                  if (map?.pointing == Pointing.ready || !_accurate)
                    Padding(
                      padding: const EdgeInsets.only(top: AstrSpace.f8),
                      child: Text(
                          _accurate
                              ? 'Raise your phone to follow the sky'
                              : 'Compass accuracy is low. Move the phone in a figure eight.',
                          style: AstrText.labelSm,
                          textAlign: TextAlign.center),
                    ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: AstrGlassTile(
                        icon: Ionicons.information_circle,
                        label: 'Sky map credits',
                        round: true,
                        size: AstrTileSize.sm,
                        onPressed: _credits),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _credits() {
    showLicensePage(context: context, applicationName: 'Astr');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    unawaited(_sensor?.cancel());
    _map?.dispose();
    super.dispose();
  }
}
