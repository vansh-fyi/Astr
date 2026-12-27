import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_guidance.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart' show observerIsToday;
import '../../../dashboard/presentation/widgets/conditions_card.dart';
import '../../data/repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import '../../data/repositories/celestrak_orbit_client.dart' show CelestrakDataset, CelestrakSolution;
import '../../data/services/satellite_observing.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/identity/identity_record.dart' show IdentityAlias;
import '../../domain/identity/catalog_lookup.dart' show CatalogResolved;
import '../../domain/identity/catalog_object.dart';
import '../providers/catalog_lookup_provider.dart' show CatalogueRouteProblem;
import '../providers/catalogue_detail_sections_provider.dart';
import '../providers/catalogue_observing_provider.dart' show IssObserving;
import '../providers/catalogue_recents_provider.dart';
import '../providers/catalogue_visibility_provider.dart';
import '../providers/object_detail_notifier.dart';
import '../providers/rise_set_provider.dart';
import '../providers/satellite_detail_position_provider.dart';
import '../../../sky_map/sky_search.dart' show skyMapHolds;
import '../widgets/family_placeholder.dart';
import '../widgets/iss_tracking_section.dart';
import '../widgets/satellite_day_section.dart';
import '../widgets/visibility_graph_widget.dart';

/// An object's identity facts, then the rise and set that depend on the
/// current observer. Identity facts stay while the place or date changes; the
/// events are loading for the new selection in the same frame. A confirmed
/// absence comes only from a complete typed day; an indeterminate slot, an
/// unsupported date, a height requirement and a failure are `--:--` with
/// their own words under the cells, never "never rises".
///
/// Entering this route is the one explicit visit the Recents store counts
/// (docs/catalogue-spec.md, "Cache lifecycle"): the route claims its place in
/// the order when it is entered and records the visit when the object is first
/// identified. A rebuild, Retry or reload does not record again, and leaving
/// before the object resolves records nothing.
///
/// The International Space Station has no sky position to rise or set from; its
/// route leads with the observer-relative tracking of [IssTrackingSection]
/// instead, which starts only once the visit is recorded so that the station's
/// orbit is kept under the visit's own place in Recents.
class ObjectDetailScreen extends ConsumerStatefulWidget {
  const ObjectDetailScreen({super.key, required this.objectId});
  final String objectId;

  @override
  ConsumerState<ObjectDetailScreen> createState() => _ObjectDetailScreenState();

  /// The RISES and SETS cells for [object]'s current [events], or null while
  /// they load. A certified crossing is its local time; a confirmed answer is
  /// `--:--` heard as the answer ("No set today"); anything else is `--:--`
  /// with its gap for the note. An object with no sky position is two
  /// unavailable cells: it is not a calculation outcome.
  static BodyEvents? eventCells(CurrentInput<ObjectEvents> events,
      {required CelestialObject object,
      required bool today,
      required String? Function(DateTime) local}) {
    if (events.isLoading) return null;
    final ObjectEvents? value = events.value;
    if (value == null) {
      return const BodyEvents(EventCell.missing(EventGap.unavailable),
          EventCell.missing(EventGap.unavailable));
    }
    final bool sunOrMoon =
        <String>{'sun', 'moon'}.contains(object.name.toLowerCase());
    return ConditionsCard.eventCells(value.day,
        body: object.name,
        subject: sunOrMoon ? null : object.name,
        today: today,
        local: local);
  }

  /// The one pill under the cells: the cells with no time and why, then the
  /// object's confirmed answer ("Sirius doesn't set today"), or why nothing
  /// could be calculated. Null when both cells have a time.
  static String? eventsNote(CurrentInput<ObjectEvents> events, BodyEvents cells,
      {required bool today}) {
    if (events.error is ObjectInputUnsupported) {
      return 'Rise and set times need a sky position';
    }
    return ConditionsCard.eventsNote(
        <String, EventCell>{'Rise': cells.rise, 'Set': cells.set},
        facts: <String?>[cells.fact],
        today: today);
  }

  /// One local Retry: the same key's typed day runs again, and only it. A
  /// press while it reloads does nothing.
  static void retryEvents(WidgetRef ref, CelestialObject object) {
    final result = objectEventsResultProvider(ObjectEventsKey(object));
    if (ref.read(result).isLoading) return;
    ref.invalidate(result);
  }
}

class _ObjectDetailScreenState extends ConsumerState<ObjectDetailScreen> {
  CatalogueVisitRecorder? _recorder;
  CatalogueVisitIntent? _intent;
  ProviderSubscription<ObjectDetailState>? _identified;

  /// Set when the visit of the station's route has been recorded. Until then
  /// the tracking is not started.
  bool _visitRecorded = false;

  /// Calculates a live position again every half minute: the same key, so the
  /// value on screen stays until the new one arrives. Cancelled with the route.
  Timer? _livePosition;
  DateTime? _satelliteRefreshDue;

  String get objectId => widget.objectId;

  @override
  void initState() {
    super.initState();
    _enter();
    _livePosition = Timer.periodic(kLivePositionRefresh, (Timer _) => _refreshLivePosition());
  }

  void _refreshLivePosition() {
    if (!mounted) return;
    final ObjectDetailState detail = ref.read(objectDetailNotifierProvider(objectId));
    final AstrContext? observer = ref.read(astrContextProvider).valueOrNull;
    if (observer == null || !observer.isCurrentTime) return;
    final CatalogueDetailIdentity? identity = detail.shownIdentity;
    if (identity?.family == ObjectFamily.artificialSatellite) {
      final String? norad = identity?.noradNumber;
      if (norad != null && detail.object?.id != kIssObjectId && (ModalRoute.of(context)?.isCurrent ?? true)) {
        final DateTime now = ref.read(observerClockProvider)().toUtc();
        final DateTime due = _satelliteRefreshDue ??= now.add(CelestrakDataset.gp.cadence);
        if (!now.isBefore(due)) {
          _satelliteRefreshDue = now.add(CelestrakDataset.gp.cadence);
          ref.invalidate(satelliteDetailOrbitProvider((norad: norad, savedOnly: false)));
        }
      }
      return;
    }
    final CelestialObject? object = detail.object;
    if (object == null) return;
    final CatalogueObjectKey key = CatalogueObjectKey(object);
    if (ref.read(catalogueObjectPositionResultProvider(key)).isLoading) return;
    ref.invalidate(catalogueObjectPositionResultProvider(key));
  }

  @override
  void didUpdateWidget(ObjectDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The router can reuse this route for another object: that is a new visit.
    if (oldWidget.objectId != widget.objectId) {
      _leave();
      _enter();
    }
  }

  @override
  void dispose() {
    _livePosition?.cancel();
    _leave();
    super.dispose();
  }

  void _enter() {
    final CatalogueVisitRecorder recorder = ref.read(catalogueVisitRecorderProvider);
    final CatalogueVisitIntent intent = recorder.begin(widget.objectId);
    _recorder = recorder;
    _intent = intent;
    _identified = ref.listenManual<ObjectDetailState>(
      objectDetailNotifierProvider(widget.objectId),
      (ObjectDetailState? _, ObjectDetailState next) => _settle(recorder, intent, next),
      fireImmediately: true,
    );
  }

  void _leave() {
    _identified?.close();
    _identified = null;
    // `ref` cannot be read in dispose, so the recorder this route began with is kept.
    final CatalogueVisitIntent? intent = _intent;
    if (intent != null) _recorder?.cancel(intent);
    _intent = null;
    _recorder = null;
    _visitRecorded = false;
    _satelliteRefreshDue = null;
  }

  void _settle(CatalogueVisitRecorder recorder, CatalogueVisitIntent intent, ObjectDetailState state) {
    if (intent.closed) return;
    final CelestialObject? object = state.object;
    final CatalogResolved? resolved = state.resolved;
    if (object == null) {
      // An identity the catalogue holds no object for settles from its resolved
      // record; a route with no identity yet, or a refusal, records nothing.
      if (resolved != null) unawaited(recorder.settleResolved(intent, resolved, snapshot: state.snapshot));
      return;
    }
    final Future<Object?> settled = recorder.settle(intent, object);
    if (object.id == kIssObjectId) {
      // The projection takes the visit's ownership when it is created, so it
      // is created after the visit is recorded, whatever the outcome.
      unawaited(settled.whenComplete(() {
        if (mounted && identical(_recorder, recorder)) setState(() => _visitRecorded = true);
      }));
    } else {
      unawaited(settled);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ObjectDetailState state =
        ref.watch(objectDetailNotifierProvider(objectId));
    final CelestialObject? object = state.object;
    final CatalogueDetailIdentity? identity = state.shownIdentity;
    Widget body;
    if (state.routeProblem != null) {
      body = _routeStatus(state.routeProblem!);
    } else if (identity != null) {
      body = _detail(context, state, identity);
    } else if (state.isLoading && state.envelope == null) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading object');
    } else {
      body = _lookupStatus(state);
    }
    return AstrScreen(
        header: AstrScreenHeader(
            title: state.routeProblem != null ? '' : (identity?.name ?? ''),
            subtitle: object?.id == kIssObjectId ? 'NORAD $kIssNoradNumber' : null,
            wrapTitle: object?.id == kIssObjectId,
            onBack: () => context.pop(),
            backIcon: TablerIcons.chevronLeft),
        body: body);
  }

  /// A route that could not become one identity, in its own typed words. None
  /// of them is a miss in the catalogue, and none offers Retry: asking again
  /// would meet the same answer. No visit was written for any of them.
  Widget _routeStatus(CatalogueRouteProblem problem) => switch (problem) {
        CatalogueRouteProblem.notSavedHere || CatalogueRouteProblem.noNote => const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Not saved on this device',
            detail: 'This result came from an online search and is not saved here. Search for it again to open it.'),
        CatalogueRouteProblem.notBindable => const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: "This result can't be opened",
            detail: 'The app cannot open this kind of result yet.'),
        CatalogueRouteProblem.notKept => const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: "Couldn't keep this object",
            detail: "This device couldn't save the object, so it was not opened."),
        CatalogueRouteProblem.redirectUnreadable => const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Object unavailable',
            detail: 'The saved identity of this object could not be followed.'),
      };

  /// What the lookup established when it produced no object. A seed miss is
  /// not a confirmed absence, and unreadable data or a transport failure is
  /// never "not found"; Retry is offered only where it can help.
  Widget _lookupStatus(ObjectDetailState state) {
    void retry() => ref.read(objectDetailNotifierProvider(objectId).notifier).loadObject();
    switch (state.availability) {
      case Availability.missingCoverage:
        // An installed release that lists the object but lacks its pack knows the object
        // exists: say what is missing, not that the object may not be listed.
        final DataEnvelope<CelestialObject>? missing = state.envelope;
        if (missing?.provenance?.release != null) {
          return AstrStatus(
              kind: AstrStatusKind.unavailable,
              title: 'Detail not installed',
              detail: missing?.message ?? 'This object is listed, but its detail is not installed on this device.');
        }
        return const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Not in the bundled catalogue',
            detail:
                'The bundled catalogue is a small starter set. This object may exist; it is not listed here.');
      case Availability.confirmedAbsence:
        return const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Object not found',
            detail: 'The catalogue has no object with this id.');
      case Availability.corrupt:
        return AstrStatus(
            kind: AstrStatusKind.error,
            title: 'Object data unreadable',
            detail: 'The saved data for this object could not be read.',
            actionLabel: 'Retry',
            actionBusy: state.isLoading,
            onAction: retry);
      case Availability.available ||
            Availability.partial ||
            Availability.stale ||
            Availability.unavailable ||
            null:
        return AstrStatus(
            kind: AstrStatusKind.error,
            title: 'Object unavailable',
            detail: state.error,
            actionLabel: state.retryable ? 'Retry' : null,
            actionBusy: state.isLoading,
            onAction: state.retryable ? retry : null);
    }
  }

  /// A comet or asteroid opened from a search has no catalogue object, but its JPL designation lets the page ask
  /// JPL for the orbit and compute from it. Null for every other identity.
  SmallBodyIdentityKey? _smallBodyKey(CatalogueDetailIdentity identity) {
    final IdentityAlias? alias = identity.providerAlias;
    if (identity.family != ObjectFamily.smallBody || alias == null || alias.namespaceWire != 'sbdb') return null;
    final String? id = identity.id?.value;
    final String? designation = smallBodyProviderDesignation(aliasText: alias.text, name: identity.name);
    return id == null || designation == null ? null : SmallBodyIdentityKey(objectId: id, designation: designation, name: identity.name);
  }

  /// The page: identity at once, then the sections that depend on the observer,
  /// each with its own Loading, unavailable and value state in the same frame
  /// the route opens (UI-SPEC section 12). One section failing never hides
  /// another, and a change of place or date returns sections 2 to 5 to Loading
  /// for the new key while the identity stays.
  Widget _detail(BuildContext context, ObjectDetailState state, CatalogueDetailIdentity identity) {
    final CelestialObject? object = state.object;
    final bool station = object?.id == kIssObjectId;
    final bool satellite = station || identity.family == ObjectFamily.artificialSatellite;
    final SmallBodyIdentityKey? smallBody = object == null ? _smallBodyKey(identity) : null;
    final CatalogueDetailSections? sections = satellite
        ? null
        : object != null
            ? ref.watch(catalogueDetailSectionsProvider(CatalogueObjectKey(object)))
            : smallBody != null
                ? ref.watch(catalogueSmallBodySectionsProvider(smallBody))
                : CatalogueDetailSections.identityOnly(
                    CataloguePositionLimit.forIdentity(identity.family, subtype: identity.subtype));
    final String fallback = _iconFor(identity);
    return SingleChildScrollView(
        padding: AstrScreen.scrollPadding(context),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f21,
            children: <Widget>[
              // Identity opens every page; the station's tracking follows it.
              ..._identity(object, identity, fallback, station: station, satellite: satellite),
              if (station)
                IssTrackingSection(objectId: IssObserving.objectId, active: _visitRecorded)
              else if (satellite)
                _satellitePosition(identity.noradNumber),
              if (sections != null) ...<Widget>[
                _guidance(sections, object),
                _position(sections, object),
                if (object != null) _events(object) else _noEvents(),
                if (object != null) VisibilityGraphWidget(objectId: objectId),
              ],
            ]));
  }

  /// Identity (shown at once, never gated): the family image, the family pill,
  /// the other names the record holds and the facts it states. An unknown
  /// brightness is `--:--` with one pill; nothing is invented.
  List<Widget> _identity(CelestialObject? object, CatalogueDetailIdentity identity, String fallback,
      {required bool station, required bool satellite}) {
    final String icon = object == null || object.iconPath.isEmpty ? fallback : object.iconPath;
    final double? magnitude = identity.magnitude ?? object?.magnitude;
    final String kind = object?.type.singularName ?? identity.kind;
    // The same verdict a list row shows (Good, Poor, Too cloudy...), in the same colour, at the top right of the
    // Magnitude card. A state with no verdict, or one a row hides, shows nothing here.
    final CatalogueVisibilityTag? tag = object == null || satellite
        ? null
        : ref.watch(catalogueVisibilityProvider(catalogueDetailVisibilityRequest(ref, object))).tag;
    final CatalogueVisibilityTag? verdict =
        tag == null || tag.quiet || tag.label == kCatalogueBrightnessNotComparable ? null : tag;
    return <Widget>[
      Center(
          child: Image.asset(icon,
              width: AstrSpace.f144,
              height: AstrSpace.f144,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  Image.asset(fallback, width: AstrSpace.f144, height: AstrSpace.f144))),
      Center(child: AstrPill(kind)),
      if (identity.aliases.isNotEmpty)
        Text('Also known as ${identity.aliases.join(', ')}', style: AstrText.body, textAlign: TextAlign.center),
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(label: 'Family', value: kind, wrap: true, largeLabel: true),
        if (!satellite && magnitude != null)
            AstrReadout(
                label: 'Brightness',
                value: magnitude.toStringAsFixed(1),
                largeLabel: true,
                badge: verdict?.label,
                badgeTone: verdict?.tone)
          else
            AstrReadout(
                label: 'Brightness',
                state: AstrDataState.unavailable,
                placeholder: _kPlaceholder,
                largeLabel: true,
                onInfo: satellite ? _explainSatelliteBrightness : _explainBrightness,
                infoLabel: 'About brightness'),
      ]),
      // The map action follows the identity cards for every supported target.
      if (skyMapLocation(object, identity, station: station) case final String location)
        AstrGlassButton(
            icon: TablerIcons.map,
            label: 'Show on Sky Map',
            variant: AstrButtonVariant.glass,
            wrapLabel: true,
            onPressed: () => context.push<void>(location)),
    ];
  }

  /// Where "Show on Sky Map" goes for this page, or null when the Map holds nothing to show. An object the Map's
  /// search holds is found by name; a satellite is handed over by its exact NORAD number (the Map's own satellite
  /// layer selects it where its provisional position is usable); the station has its own Track action; anything
  /// else, such as a comet, is not on the Map. The station opens the Map's own station layer.
  String? skyMapLocation(CelestialObject? object, CatalogueDetailIdentity identity, {required bool station}) {
    if (station) return skyMapSatelliteLocation(kIssNoradNumber);
    if (object != null && skyMapHolds(object)) {
      return Uri(path: '/sky-map', queryParameters: <String, String>{'find': object.name}).toString();
    }
    final String? norad = identity.noradNumber;
    return norad != null && identity.family == ObjectFamily.artificialSatellite ? skyMapSatelliteLocation(norad) : null;
  }

  /// The values of a region that is loading or cannot be had: `--:--` in every
  /// cell, the Loading variant while it loads.
  List<Widget> _blank(List<String> labels, {required bool loading, bool largeLabel = false}) => <Widget>[
        for (final String label in labels)
          AstrReadout(
              label: label,
              largeLabel: largeLabel,
              centered: largeLabel,
              state: loading ? AstrDataState.loading : AstrDataState.unavailable,
              placeholder: _kPlaceholder,
              wrap: true),
      ];

  /// The one info pill of a region, centred, with the small Retry beside it
  /// only when asking again can help.
  Widget _said(String text, {VoidCallback? onRetry}) => Wrap(
        alignment: WrapAlignment.center,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AstrSpace.f13,
        runSpacing: AstrSpace.f13,
        children: <Widget>[
          AstrPill(text, quiet: true, info: true),
          if (onRetry != null) AstrBusyAction(label: 'Retry', icon: TablerIcons.rotate, onPressed: onRetry),
        ],
      );

  /// Observing guidance, directly under the identity (UI-SPEC sections 12 and
  /// 13). The verdict is the shared result the Objects row tags are read from
  /// ([catalogueVisibilityProvider]), worded in full here. A page with no
  /// position says nothing here, because its one pill is under Position.
  Widget _guidance(CatalogueDetailSections sections, CelestialObject? object) {
    final CatalogueGuidanceSection guidance = sections.guidance;
    final Widget body = switch (guidance.state) {
      CatalogueGuidanceState.loading =>
        const AstrGuidanceCard(state: AstrGuidanceState.loading),
      CatalogueGuidanceState.noPosition => AstrReadoutGrid(
          children: _blank(const <String>['Naked-eye verdict'], loading: false)),
      CatalogueGuidanceState.brightnessUnknown => AstrGuidanceCard(
          state: AstrGuidanceState.unknownBrightness,
          showWords: false,
          reason: _positionOnly(sections.position.value)),
      CatalogueGuidanceState.verdictPending => object == null
          ? AstrReadoutGrid(
              children: _blank(const <String>['Naked-eye verdict'], loading: false))
          : _verdict(object),
    };
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: <Widget>[
          body,
        ]);
  }

  /// What the "i" in the Magnitude card says.
  void _explainBrightness() => showAstrToast(context, 'Brightness unknown · No naked-eye verdict');

  void _explainSatelliteBrightness() => showAstrToast(context,
      'Satellite brightness changes with sunlight, distance and orientation. A single value would be misleading.');

  /// With no brightness the card gives position only: where the object is now.
  String? _positionOnly(CatalogueObjectPosition? position) {
    if (position == null) return null;
    if (position.altitudeDegrees <= 0) return 'Below the horizon.';
    return 'At ${IssWords.degrees(position.altitudeDegrees)} in the ${IssWords.compassSpoken(position.azimuthDegrees)}.';
  }

  /// The naked-eye verdict of [object]: the same result a row's tag shows, with
  /// its reason and its one pill. A Retry sits beside the pill only where asking
  /// again can help, and asks for that input alone.
  Widget _verdict(CelestialObject object) {
    final CatalogueVisibilityRequest request =
        catalogueDetailVisibilityRequest(ref, object);
    final CatalogueVisibilityRead read =
        ref.watch(catalogueVisibilityProvider(request));
    final CatalogueGuidanceWords words = read.guidance ??
        const CatalogueGuidanceWords(CatalogueGuidanceKind.loading);
    final bool retry = words.retry != CatalogueGuidanceRetry.none;
    return AstrGuidanceCard(
      state: switch (words.kind) {
        CatalogueGuidanceKind.loading => AstrGuidanceState.loading,
        CatalogueGuidanceKind.rated => AstrGuidanceState.rated,
        CatalogueGuidanceKind.noWindow => AstrGuidanceState.noWindow,
        CatalogueGuidanceKind.cloudOnly => AstrGuidanceState.cloudOnly,
        CatalogueGuidanceKind.unavailable => AstrGuidanceState.unavailable,
        CatalogueGuidanceKind.unknownBrightness =>
          AstrGuidanceState.unknownBrightness,
      },
      verdict: words.verdict,
      reason: words.reason,
      note: words.note,
      mark: words.mark == CatalogueGuidanceMark.clock
          ? AstrGuidanceMark.clock
          : AstrGuidanceMark.eye,
      onRetry: retry
          ? () => retryCatalogueVisibility(ref, request, words.retry)
          : null,
      retryLabel: words.retry == CatalogueGuidanceRetry.sky
          ? 'Retry cloud forecast'
          : 'Retry guidance',
    );
  }

  Widget _satellitePosition(String? norad) {
    const List<String> labels = <String>['Altitude', 'Azimuth', 'Distance from you'];
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final DateTime? selected = observer?.isCurrentTime == false ? observer!.selectedDate.toUtc() : null;
    final AsyncValue<SatelliteDetailOrbit>? input = norad == null || observer == null
        ? null
        : ref.watch(satelliteDetailOrbitProvider((norad: norad, savedOnly: false)));
    final CelestrakSolution? orbit = input?.valueOrNull?.orbit;
    final SatelliteElements? elements = orbit == null ? null : (epoch: orbit.epochUtc, elements: orbit.elements);
    if (orbit != null && selected == null) ref.watch(satelliteDetailTickProvider);
    final DateTime instant = selected ?? ref.watch(observerClockProvider)().toUtc();
    final SatelliteLook? look = elements == null ? null : ref.watch(satelliteDetailSamplerProvider(elements))?.call(instant);
    return SatelliteDaySection(orbit: elements, selected: selected,
      position: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
        AstrSectionHeader(observer == null || norad == null ? 'Position' :
            (selected == null ? 'Position now' : 'Position at selected time'), prominent: true),
        if (look != null) satellitePositionReadouts(look)
        else AstrReadoutGrid(children: _blank(labels, loading: false, largeLabel: true)),
      ]));
  }

  /// Position for the current observer: Altitude and Azimuth, or one reason they are unavailable.
  Widget _position(CatalogueDetailSections sections, CelestialObject? object) {
    const List<String> labels = <String>['Altitude', 'Azimuth'];
    final CurrentInput<CatalogueObjectPosition> position = sections.position;
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final bool live = observer != null &&
        observer.isCurrentTime &&
        observerIsToday(observer, ref.watch(observerClockProvider)());
    final String title = object == null || observer == null
        ? 'Position'
        : (live ? 'Position now' : 'Position at selected time');
    final CatalogueObjectPosition? value = position.value;
    final Widget header = AstrSectionHeader(title, prominent: true);
    if (position.isLoading) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: true, largeLabel: true)),
        _said('Loading position'),
      ]);
    }
    if (value == null) {
      final CataloguePositionLimit limit = sections.limit ?? CataloguePositionLimit.unavailable;
      final bool retryable = position.retryable && object != null;
      final bool busy = retryable && ref.watch(catalogueObjectPositionResultProvider(CatalogueObjectKey(object))).isLoading;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: busy, largeLabel: true)),
        if (!busy) _said(limit.pill, onRetry: retryable ? () => retryCataloguePosition(ref, object) : null),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
      header,
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(
            label: 'Altitude',
            largeLabel: true,
            centered: true,
            value: IssWords.degrees(value.altitudeDegrees),
            // A line under the number, as Azimuth has, so the two cards stand the same height.
            detail: IssWords.heightWords(value.altitudeDegrees),
            wrap: true,
            spokenValue: IssWords.degreesSpoken(value.altitudeDegrees)),
        AstrReadout(
            label: 'Azimuth',
            largeLabel: true,
            centered: true,
            value: IssWords.degrees(value.azimuthDegrees),
            detail: IssWords.compassFull(value.azimuthDegrees),
            wrap: true,
            spokenValue: IssWords.degreesSpoken(value.azimuthDegrees),
            spokenDetail: IssWords.compassSpoken(value.azimuthDegrees)),
      ]),
    ]);
  }

  /// Rise and set of an identity with no object to compute from: two `--:--`
  /// cells and no pill of their own, because the page's one pill is under
  /// Position.
  Widget _noEvents() => const AstrEventTimes(
        events: <AstrEventTime>[AstrEventTime('RISES', null), AstrEventTime('SETS', null)],
      );

  /// Rise and set for the current observer, in the observed place's time
  /// zone: the object's typed day in the shared [AstrEventTimes], with the
  /// conditions card's cells and words, so the two never disagree (D-01 to
  /// D-03, D-10). Each cell is a certified time or `--:--`; one pill under the
  /// cells says why, and Retry sits beside it only for a recoverable failure.
  Widget _events(CelestialObject object) {
    final ObjectEventsKey key = ObjectEventsKey(object);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObjectEvents> events =
        ref.watch(objectEventsStateProvider(key));
    final bool today = observer != null &&
        observerIsToday(observer, ref.watch(observerClockProvider)());
    final BodyEvents? cells = ObjectDetailScreen.eventCells(events,
        object: object,
        today: today,
        local: (DateTime t) =>
            observer == null ? null : observerClock(observer.location, t));
    final bool retryable = events.value?.recoverable ?? false;
    return AstrEventTimes(
      events: <AstrEventTime>[
        AstrEventTime('RISES', cells?.rise.value),
        AstrEventTime('SETS', cells?.set.value),
      ],
      state: cells == null ? AstrDataState.loading : AstrDataState.data,
      note: cells == null ? null : ObjectDetailScreen.eventsNote(events, cells, today: today),
      onRetry: retryable ? () => ObjectDetailScreen.retryEvents(ref, object) : null,
      retryBusy: retryable && ref.watch(objectEventsResultProvider(key)).isLoading,
    );
  }

  /// The family image an identity falls back to when no image is bundled.
  String _iconFor(CatalogueDetailIdentity identity) =>
      catalogueFamilyPlaceholder(identity.family, subtype: identity.subtype, name: identity.name);
}

/// The one `--:--` every unavailable cell shows.
const String _kPlaceholder = '--:--';

/// The Sky Map location that selects one satellite by its exact NORAD number.
/// The number is URI-encoded, and the Map reads it back only as digits.
String skyMapSatelliteLocation(String noradNumber) =>
    Uri(path: '/sky-map', queryParameters: <String, String>{'satellite': noradNumber}).toString();
