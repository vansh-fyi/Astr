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
import '../../domain/entities/celestial_object.dart';
import '../../domain/identity/catalog_lookup.dart' show CatalogResolved;
import '../../domain/identity/catalog_object.dart';
import '../providers/catalog_lookup_provider.dart' show CatalogueRouteProblem;
import '../providers/catalogue_detail_sections_provider.dart';
import '../providers/catalogue_observing_provider.dart' show IssObserving;
import '../providers/catalogue_recents_provider.dart';
import '../providers/catalogue_visibility_provider.dart';
import '../providers/object_detail_notifier.dart';
import '../providers/rise_set_provider.dart';
import '../widgets/iss_tracking_section.dart';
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

  String get objectId => widget.objectId;

  @override
  void initState() {
    super.initState();
    _enter();
    _livePosition = Timer.periodic(kLivePositionRefresh, (Timer _) => _refreshLivePosition());
  }

  void _refreshLivePosition() {
    if (!mounted) return;
    final CelestialObject? object = ref.read(objectDetailNotifierProvider(objectId)).object;
    final AstrContext? observer = ref.read(astrContextProvider).valueOrNull;
    if (object == null || observer == null || !observer.isCurrentTime || object.id == kIssObjectId) return;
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

  /// The page: identity at once, then the sections that depend on the observer,
  /// each with its own Loading, unavailable and value state in the same frame
  /// the route opens (UI-SPEC section 12). One section failing never hides
  /// another, and a change of place or date returns sections 2 to 5 to Loading
  /// for the new key while the identity stays.
  Widget _detail(BuildContext context, ObjectDetailState state, CatalogueDetailIdentity identity) {
    final CelestialObject? object = state.object;
    final bool station = object?.id == kIssObjectId;
    final CatalogueDetailSections? sections = station
        ? null
        : object != null
            ? ref.watch(catalogueDetailSectionsProvider(CatalogueObjectKey(object)))
            : CatalogueDetailSections.identityOnly(
                CataloguePositionLimit.forIdentity(identity.family, subtype: identity.subtype));
    final String fallback = _iconFor(identity);
    return SingleChildScrollView(
        padding: AstrScreen.scrollPadding(context),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f21,
            children: <Widget>[
              if (station)
                IssTrackingSection(objectId: IssObserving.objectId, active: _visitRecorded),
              ..._identity(object, identity, fallback, station: station),
              // The station has no sky position to rise, set or graph from, and its
              // own section carries its brightness: no second Position or Guidance.
              if (sections != null) ...<Widget>[
                _guidance(sections, object),
                _position(sections, identity, object),
                if (object != null) _events(object) else _noEvents(),
                if (object != null) VisibilityGraphWidget(objectId: objectId),
              ],
            ]));
  }

  /// Identity (shown at once, never gated): the family image, the family pill,
  /// the other names the record holds and the facts it states. An unknown
  /// brightness is `--:--` with one pill; nothing is invented.
  List<Widget> _identity(CelestialObject? object, CatalogueDetailIdentity identity, String fallback,
      {required bool station}) {
    final String icon = object == null || object.iconPath.isEmpty ? fallback : object.iconPath;
    final double? magnitude = identity.magnitude ?? object?.magnitude;
    final String kind = object?.type.singularName ?? identity.kind;
    final String? source = identity.sourceLabel;
    return <Widget>[
      Center(
          child: Image.asset(icon,
              width: AstrSpace.f144,
              height: AstrSpace.f144,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  Image.asset(fallback, width: AstrSpace.f144, height: AstrSpace.f144))),
      Align(alignment: Alignment.centerLeft, child: AstrPill(kind)),
      if (identity.aliases.isNotEmpty)
        Text('Also known as ${identity.aliases.join(', ')}', style: AstrText.body),
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(label: 'Family', value: kind, wrap: true),
        // The station's own section carries its brightness line, so it has no
        // second, unknown one here.
        if (magnitude != null)
          AstrReadout(label: 'Magnitude', value: magnitude.toStringAsFixed(1))
        else if (!station)
          const AstrReadout(label: 'Magnitude', state: AstrDataState.unavailable, placeholder: _kPlaceholder),
        if (source != null) AstrReadout(label: 'Source', value: source, wrap: true),
      ]),
      if (magnitude == null && !station) const Center(child: AstrPill('Brightness unknown', quiet: true, info: true)),
    ];
  }

  /// The values of a region that is loading or cannot be had: `--:--` in every
  /// cell, the Loading variant while it loads.
  List<Widget> _blank(List<String> labels, {required bool loading}) => <Widget>[
        for (final String label in labels)
          AstrReadout(
              label: label,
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
          const AstrSectionHeader('Observing guidance'),
          body,
        ]);
  }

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

  /// Position for the current observer: Altitude and Azimuth, or `--:--` with the
  /// one pill that says why. A satellite the app cannot verify adds the labelled
  /// Map action, which opens the Map's own provisional position.
  Widget _position(CatalogueDetailSections sections, CatalogueDetailIdentity identity, CelestialObject? object) {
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
    final String? noradNumber = object == null ? identity.noradNumber : null;
    final Widget header = AstrSectionHeader(title);
    if (position.isLoading) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: true)),
        _said('Loading position'),
      ]);
    }
    if (value == null) {
      final CataloguePositionLimit limit = sections.limit ?? CataloguePositionLimit.unavailable;
      final bool retryable = position.retryable && object != null;
      final bool busy = retryable && ref.watch(catalogueObjectPositionResultProvider(CatalogueObjectKey(object))).isLoading;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
        header,
        AstrReadoutGrid(children: _blank(labels, loading: busy)),
        if (!busy) _said(limit.pill, onRetry: retryable ? () => retryCataloguePosition(ref, object) : null),
        if (noradNumber != null && limit == CataloguePositionLimit.orbitNotVerified)
          AstrGlassButton(
              icon: TablerIcons.map,
              label: 'Show on Sky Map',
              variant: AstrButtonVariant.glass,
              wrapLabel: true,
              onPressed: () => context.push<void>(skyMapSatelliteLocation(noradNumber))),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
      header,
      AstrReadoutGrid(children: <Widget>[
        AstrReadout(
            label: 'Altitude',
            value: IssWords.degrees(value.altitudeDegrees),
            spokenValue: IssWords.degreesSpoken(value.altitudeDegrees)),
        AstrReadout(
            label: 'Azimuth',
            value: IssWords.degrees(value.azimuthDegrees),
            detail: IssWords.compass(value.azimuthDegrees),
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
    final String? offset = ref.watch(locationOffsetLabelProvider);
    final bool today = observer != null &&
        observerIsToday(observer, ref.watch(observerClockProvider)());
    final BodyEvents? cells = ObjectDetailScreen.eventCells(events,
        object: object,
        today: today,
        local: (DateTime t) =>
            observer == null ? null : observerClock(observer.location, t));
    final bool retryable = events.value?.recoverable ?? false;
    return Column(spacing: AstrSpace.f8, children: <Widget>[
      AstrEventTimes(
        events: <AstrEventTime>[
          AstrEventTime('RISES', cells?.rise.value),
          AstrEventTime('SETS', cells?.set.value),
        ],
        state: cells == null ? AstrDataState.loading : AstrDataState.data,
        note: cells == null ? null : ObjectDetailScreen.eventsNote(events, cells, today: today),
        onRetry: retryable ? () => ObjectDetailScreen.retryEvents(ref, object) : null,
        retryBusy: retryable &&
            ref.watch(objectEventsResultProvider(key)).isLoading,
      ),
      // Before the place resolves there is no honest offset to show.
      if (offset != null) AstrPill(offset, quiet: true),
    ]);
  }

  /// The family image an identity falls back to when no image is bundled.
  String _iconFor(CatalogueDetailIdentity identity) => switch (identity.family) {
        ObjectFamily.star => 'assets/icons/stars/star.webp',
        ObjectFamily.deepSky => 'assets/icons/placeholders/galaxy.webp',
        ObjectFamily.solarSystem =>
          identity.subtype == 'naturalSatellite' ? 'assets/icons/placeholders/moon.webp' : 'assets/icons/placeholders/dwarf_planet.webp',
        ObjectFamily.smallBody => 'assets/icons/placeholders/asteroid.webp',
        ObjectFamily.artificialSatellite => 'assets/icons/placeholders/satellite.webp',
        ObjectFamily.constellation => 'assets/icons/constellations/orion.webp',
      };
}

/// The one `--:--` every unavailable cell shows.
const String _kPlaceholder = '--:--';

/// The Sky Map location that selects one satellite by its exact NORAD number.
/// The number is URI-encoded, and the Map reads it back only as digits.
String skyMapSatelliteLocation(String noradNumber) =>
    Uri(path: '/sky-map', queryParameters: <String, String>{'satellite': noradNumber}).toString();
