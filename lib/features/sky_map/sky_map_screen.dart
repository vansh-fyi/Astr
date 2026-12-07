import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:ionicons/ionicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/providers/astronomy_observer_site_provider.dart';
import '../astronomy/domain/entities/astronomy_observer_site.dart';
import '../context/domain/entities/astr_context.dart';
import '../context/presentation/providers/astr_context_provider.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';
import 'sky_map_controller.dart';
import 'sky_map_painter.dart';

class SkyMapScreen extends ConsumerStatefulWidget {
  const SkyMapScreen({super.key});

  @override
  ConsumerState<SkyMapScreen> createState() => _SkyMapScreenState();
}

class _SkyMapScreenState extends ConsumerState<SkyMapScreen>
    with WidgetsBindingObserver {
  static const EventChannel _orientation = EventChannel('astr/sky_orientation');
  static final Map<String, ({String text, Uri source})> _summaries =
      <String, ({String text, Uri source})>{};

  AssetBundle? _bundle;
  SkyMapController? _map;
  SkyMapPainter? _painter;
  Timer? _clock;
  StreamSubscription<dynamic>? _sensor;
  bool _foreground = true;
  int _sensorGeneration = 0;
  bool _failed = false;
  bool _accurate = true;
  String? _wikiCode;
  bool _wikiLoading = false;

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
      })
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
    final SkyFrame? frame = site == null
        ? null
        : SkyFrame.at(DateTime.now().toUtc(), site.latitudeDegrees,
            site.longitudeDegrees);
    final bool availabilityChanged = (map.frame == null) != (frame == null);
    map.updateFrame(frame);
    if (availabilityChanged) setState(() {});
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

  Future<void> _readAbout(SkyPattern pattern) async {
    if (_wikiLoading) return;
    setState(() {
      _wikiCode = pattern.code;
      _wikiLoading = !_summaries.containsKey(pattern.code);
    });
    if (!_wikiLoading) return;
    final String title = '${pattern.name} (constellation)';
    final Uri query =
        Uri.https('en.wikipedia.org', '/w/api.php', <String, String>{
      'action': 'query',
      'prop': 'extracts|info',
      'inprop': 'url',
      'exintro': '1',
      'explaintext': '1',
      'exsentences': '2',
      'redirects': '1',
      'format': 'json',
      'formatversion': '2',
      'titles': title,
    });
    try {
      final http.Response response =
          await http.get(query, headers: <String, String>{
        'User-Agent': 'Astr/1.0 (https://github.com/vansh-fyi/Astr)',
      }).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw const FormatException('Wikipedia response');
      }
      final Map<String, dynamic> json =
          jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> result = json['query'] as Map<String, dynamic>;
      final Map<String, dynamic> page =
          (result['pages'] as List<dynamic>).single as Map<String, dynamic>;
      final String? text = page['extract'] as String?;
      final Uri? source = Uri.tryParse(page['fullurl'] as String? ?? '');
      if (text != null &&
          text.trim().isNotEmpty &&
          source?.host == 'en.wikipedia.org') {
        _summaries[pattern.code] = (text: text.trim(), source: source!);
      }
    } on Exception catch (error) {
      debugPrint('Wikipedia constellation summary: $error');
    } finally {
      if (mounted) setState(() => _wikiLoading = false);
    }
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
    final SkyPattern? pattern = map?.catalogue.patterns[map.selectedPattern];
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
                onTapUp: (TapUpDetails event) {
                  _wikiCode = null;
                  map.select(event.localPosition);
                },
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
                  if (map != null && (map.selected != null || pattern != null))
                    _selection(map, pattern),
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

  Widget _selection(SkyMapController map, SkyPattern? pattern) {
    final SkyStar? star = map.selected;
    final bool showWiki = pattern != null && _wikiCode == pattern.code;
    final ({String text, Uri source})? summary =
        showWiki ? _summaries[pattern.code] : null;
    return AstrGlassCard(
      child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Row(children: <Widget>[
          Expanded(
              child: Text(star == null ? pattern!.name : 'HIP ${star.hip}',
                  style: AstrText.heading)),
          if (star != null)
            AstrGlassTile(
                icon: Ionicons.locate,
                label: 'Center and track star',
                onPressed: map.centerSelection)
          else
            AstrGlassTile(
                icon: Ionicons.book,
                label: 'Read Wikipedia summary',
                onPressed: () => _readAbout(pattern!)),
          AstrGlassTile(
              icon: Ionicons.close,
              label: 'Clear selection',
              onPressed: map.clearSelection),
        ]),
        if (showWiki)
          if (_wikiLoading)
            Text('Loading Wikipedia summary', style: AstrText.labelSm)
          else if (summary == null)
            Text('Wikipedia summary unavailable', style: AstrText.labelSm)
          else ...<Widget>[
            Text(summary.text,
                style: AstrText.body,
                maxLines: 6,
                overflow: TextOverflow.ellipsis),
            AstrGlassButton(
                label: 'Wikipedia · CC BY-SA 4.0',
                onPressed: () => launchUrl(summary.source)),
          ],
      ]),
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
