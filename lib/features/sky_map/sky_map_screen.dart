import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_graph.dart';
import '../../core/design/astr_layout.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/design/astr_time.dart';
import '../../core/providers/astronomy_observer_site_provider.dart';
import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../astronomy/domain/entities/celestial_position.dart';
import '../astronomy/domain/repositories/i_astro_engine.dart';
import '../astronomy/presentation/providers/astro_engine_provider.dart';
import '../catalog/data/repositories/catalog_repository_impl.dart'
    show kIssObjectId;
import '../catalog/domain/entities/celestial_object.dart';
import '../catalog/presentation/providers/catalog_repository_provider.dart';
import '../catalog/presentation/providers/catalogue_observing_provider.dart';
import '../catalog/presentation/providers/iss_tracking_provider.dart';
import '../catalog/presentation/widgets/iss_tracking_section.dart';
import '../context/domain/entities/astr_context.dart';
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
import 'sky_search.dart';

class SkyMapScreen extends ConsumerStatefulWidget {
  const SkyMapScreen({super.key, this.showIss = false, this.passId});
  final bool showIss;
  final int? passId;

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
  IssSkySession? _iss;
  ProviderSubscription<IssTracking>? _issSubscription;
  bool _centerWhenReady = false;
  final GlobalKey _bottomControls = GlobalKey();

  // The card can wrap at larger text sizes. Keep the pointing arrow above it.
  void _measureControls(Duration _) {
    if (!mounted || _painter == null) return;
    final double height = _bottomControls.currentContext?.size?.height ?? 0;
    final double inset = height == 0
        ? 0
        : height + MediaQuery.paddingOf(context).bottom + AstrSpace.f34;
    if (_painter!.controlsInset == inset) return;
    _painter!.controlsInset = inset;
    _map?.invalidate();
  }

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
      if (widget.showIss) _enableIss(map, passId: widget.passId);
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
    final DateTime now = map.station?.instantUtc ?? DateTime.now().toUtc();
    final SkyFrame? frame = site == null
        ? null
        : SkyFrame.at(now, site.latitudeDegrees, site.longitudeDegrees);
    final bool availabilityChanged = (map.frame == null) != (frame == null);
    map.updateFrame(frame);
    if (availabilityChanged) setState(() {});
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
        CelestialBody.values
            .where((CelestialBody body) => body != CelestialBody.pluto)
            .map((CelestialBody body) async {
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
    if (foreground) _syncFrame();
    unawaited(_syncSensors());
  }

  void _openObject(SkyMapController map, Offset point) {
    final SkyMapPainter? painter = _painter;
    if (painter?.hitsStation(point) ?? false) {
      _stationActions(map);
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
      if (_iss?.previewing ?? false) return;
      setState(() {
        _controlsVisible = !_controlsVisible;
        _showRaisePrompt = false;
        painter?.showGuidance = _controlsVisible;
      });
      map.invalidate();
      return;
    }
    if (target == kIssObjectId) {
      _stationActions(map);
      return;
    }
    if (_iss?.previewing ?? false) return;
    if (!map.select(target)) return;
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
          null => 'Constellation',
          _ => 'Planet',
        };
    final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
    final bool showVisibility = _iss?.position == null &&
        body != null &&
        observer != null &&
        observerIsToday(observer, DateTime.now());
    unawaited(showAstrSheet<void>(
      context: context,
      builder: (BuildContext context) {
        if (showVisibility) {
          return CelestialDetailSheet(
            objectId: body.name,
            title: title,
            subtitle: subtitle,
            details: Text(detail, style: AstrText.body),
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
        );
      },
    ));
  }

  Future<SkySearchIndex> _buildSearch(SkyCatalogue catalogue) async {
    final List<CelestialObject> objects =
        (await ref.read(catalogRepositoryProvider).getAllObjects())
            .getOrElse((_) => const <CelestialObject>[]);
    return SkySearchIndex(catalogue, deepSky: objects);
  }

  Future<void> _searchSky(SkyMapController map) async {
    if (_searchOpen) return;
    _searchOpen = true;
    try {
      final SkySearchIndex index =
          await (_search ??= _buildSearch(map.catalogue));
      if (!mounted) return;
      final SkySearchTarget? target = await showAstrSheet<SkySearchTarget>(
        context: context,
        builder: (BuildContext context) => SkySearchSheet(index: index),
      );
      if (!mounted || target == null) return;
      if (target.id == kIssObjectId) {
        _enableIss(map);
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

  void _toggleIss(SkyMapController map) {
    if (_iss == null) {
      _enableIss(map);
    } else {
      _disableIss(map);
    }
  }

  void _enableIss(SkyMapController map, {int? passId}) {
    _showRaisePrompt = false;
    _centerWhenReady = true;
    if (_iss != null) {
      _iss!.exitPreview();
      _refreshStation(map);
      return;
    }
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

  void _stationActions(SkyMapController map) {
    final IssSkySession? session = _iss;
    if (session == null || session.position == null) return;
    unawaited(showAstrSheet<void>(
      context: context,
      builder: (BuildContext sheet) => Consumer(
        builder: (BuildContext context, WidgetRef ref, _) {
          final IssTracking tracking =
              ref.watch(issTrackingProvider(IssObserving.objectId));
          final IssPositionReading? p = session.position;
          final IssPredictionWindow? window = session.window;
          final IssNextPass? next = p == null || window == null
              ? null
              : issNextPass(
                  window.passes, tracking.instantUtc ?? window.fromUtc);
          void select({required bool guide}) {
            Navigator.of(sheet).pop();
            map.selectStation(guide: guide);
          }

          return AstrSheet(
            title: 'International Space Station',
            subtitle: 'NORAD 25544',
            expand: false,
            closeIcon: TablerIcons.x,
            onClose: () => Navigator.of(sheet).pop(),
            children: <Widget>[
              if (p != null) ...<Widget>[
                Text(
                    '${IssWords.degrees(p.altitudeDegrees)} altitude · '
                    '${IssWords.compass(p.azimuthDegrees)} · ${IssWords.kilometres(p.rangeKm)}',
                    style: AstrText.body),
                AstrGlassButton(
                  label: 'Center and track',
                  wrapLabel: true,
                  onPressed: () => select(guide: false),
                ),
                if (map.pointing != Pointing.unavailable)
                  AstrGlassButton(
                    label: 'Guide with phone',
                    wrapLabel: true,
                    variant: AstrButtonVariant.outline,
                    onPressed: () => select(guide: true),
                  ),
                if (!session.previewing && session.track != null)
                  AstrGlassButton(
                    label: 'Preview this pass',
                    wrapLabel: true,
                    variant: AstrButtonVariant.outline,
                    onPressed: () {
                      Navigator.of(sheet).pop();
                      session.scrub(session.track!.peakIndex);
                      _centerWhenReady = true;
                      _refreshStation(map);
                    },
                  ),
                if (!session.previewing &&
                    next is IssNextPassFound &&
                    next.pass.id != session.track?.id)
                  AstrGlassButton(
                    label: 'Preview next likely visible pass',
                    wrapLabel: true,
                    variant: AstrButtonVariant.outline,
                    onPressed: () {
                      Navigator.of(sheet).pop();
                      session.preview(next.pass.id);
                      _centerWhenReady = true;
                      _refreshStation(map);
                    },
                  ),
                if (next is IssNextPassNone)
                  Text('No likely visible pass in this prediction window',
                      style: AstrText.labelMd),
                if (next is IssNextPassUnchecked)
                  Text('Visibility could not be checked',
                      style: AstrText.labelMd),
              ] else
                Text(_stationStatus(session), style: AstrText.body),
            ],
          );
        },
      ),
    ));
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
                  label: session.tracking.isLive ? 'Now' : 'Exit preview',
                  wrapLabel: true,
                  onPressed: () {
                    session.exitPreview();
                    _centerWhenReady = true;
                    _refreshStation(map);
                  },
                )),
              ]),
            ] else if (p != null)
              AstrGlassButton(
                label: label,
                wrapLabel: true,
                variant: AstrButtonVariant.glass,
                onPressed: () => _stationActions(map),
              ),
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
      _syncFrame();
      if (previous?.latitudeDegrees != next?.latitudeDegrees ||
          previous?.longitudeDegrees != next?.longitudeDegrees) {
        unawaited(_syncSensors());
      }
    });
    final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
    final String? place =
        observer?.location.placeName ?? observer?.location.name;
    final SkyMapController? map = _map;
    if (_iss != null || (_painter?.controlsInset ?? 0) > 0) {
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
                padding: const EdgeInsets.all(AstrSpace.f13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(children: <Widget>[
                      AstrGlassTile(
                        icon: TablerIcons.chevronLeft,
                        label: 'Back to previous screen',
                        size: AstrTileSize.sm,
                        onPressed: _close,
                      ),
                      if (map != null)
                        AstrHitTarget(
                          onPressed: () => _toggleIss(map),
                          child: AstrGlassTile(
                            icon: TablerIcons.satellite,
                            label: 'Show ISS',
                            size: AstrTileSize.sm,
                            selected: _iss != null,
                            onPressed: () => _toggleIss(map),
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
                              Text('Sky Map', style: AstrText.title),
                              if (place != null)
                                Text(place,
                                    style: AstrText.labelSm,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                            ]),
                          ),
                        ),
                      ),
                      SizedBox(
                          width: map == null ? AstrSpace.f13 : AstrSpace.f55),
                      AstrGlassTile(
                        icon: TablerIcons.hierarchy,
                        label: 'Show constellations',
                        size: AstrTileSize.sm,
                        selected: map?.showArt ?? false,
                        onPressed: map == null
                            ? null
                            : () => map.setArt(value: !map.showArt),
                      ),
                    ]),
                    if (map != null && site != null)
                      Expanded(
                          child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                            key: _iss != null ? _bottomControls : null,
                            constraints: BoxConstraints(
                              maxHeight: _iss == null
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
                                    if (!(_iss?.previewing ?? false))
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
    _issSubscription?.close();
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
