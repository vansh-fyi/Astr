import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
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
import '../../domain/entities/celestial_type.dart';
import '../providers/catalogue_observing_provider.dart' show IssObserving;
import '../providers/catalogue_recents_provider.dart';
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
    if (ref.read(objectEventsResultProvider(object)).isLoading) return;
    ref.invalidate(objectEventsResultProvider(object));
  }
}

class _ObjectDetailScreenState extends ConsumerState<ObjectDetailScreen> {
  CatalogueVisitRecorder? _recorder;
  CatalogueVisitIntent? _intent;
  ProviderSubscription<ObjectDetailState>? _identified;

  /// Set when the visit of the station's route has been recorded. Until then
  /// the tracking is not started.
  bool _visitRecorded = false;

  String get objectId => widget.objectId;

  @override
  void initState() {
    super.initState();
    _enter();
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
    final CelestialObject? object = state.object;
    if (object == null || intent.closed) return;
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
    Widget body;
    if (object != null) {
      body = _detail(context, object);
    } else if (state.isLoading && state.envelope == null) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading object');
    } else {
      body = _lookupStatus(state);
    }
    return AstrScreen(
        header: AstrScreenHeader(
            title: object?.name ?? '',
            subtitle: object?.id == kIssObjectId ? 'NORAD $kIssNoradNumber' : null,
            wrapTitle: object?.id == kIssObjectId,
            onBack: () => context.pop(),
            backIcon: TablerIcons.chevronLeft),
        body: body);
  }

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

  Widget _detail(BuildContext context, CelestialObject object) {
    final String fallback = _getDefaultIconForType(object.type);
    final bool station = object.id == kIssObjectId;
    return SingleChildScrollView(
        padding: AstrScreen.scrollPadding(context),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f21,
            children: <Widget>[
              if (station)
                IssTrackingSection(objectId: IssObserving.objectId, active: _visitRecorded),
              Center(
                  child: Image.asset(
                      object.iconPath.isEmpty ? fallback : object.iconPath,
                      width: AstrSpace.f144,
                      height: AstrSpace.f144,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Image.asset(fallback,
                          width: AstrSpace.f144, height: AstrSpace.f144))),
              Align(
                  alignment: Alignment.centerLeft,
                  child: AstrPill(object.type.singularName)),
              const AstrSectionHeader('Details'),
              AstrReadoutGrid(children: <Widget>[
                if (object.magnitude != null)
                  AstrReadout(
                      label: 'Magnitude',
                      value: object.magnitude!.toStringAsFixed(2)),
                AstrReadout(
                    label: 'Distance',
                    value: object.type == CelestialType.planet
                        ? 'Variable'
                        : 'N/A'),
              ]),
              // The station has no sky position to rise, set or graph from.
              if (!station) ...<Widget>[
                _events(object),
                VisibilityGraphWidget(objectId: objectId),
              ],
            ]));
  }

  /// Rise and set for the current observer, in the observed place's time
  /// zone: the object's typed day in the shared [AstrEventTimes], with the
  /// conditions card's cells and words, so the two never disagree (D-01 to
  /// D-03, D-10). Each cell is a certified time or `--:--`; one pill under the
  /// cells says why, and Retry sits beside it only for a recoverable failure.
  Widget _events(CelestialObject object) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObjectEvents> events =
        ref.watch(objectEventsStateProvider(object));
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
            ref.watch(objectEventsResultProvider(object)).isLoading,
      ),
      // Before the place resolves there is no honest offset to show.
      if (offset != null) AstrPill(offset, quiet: true),
    ]);
  }

  String _getDefaultIconForType(CelestialType type) => switch (type) {
        CelestialType.planet ||
        CelestialType.satellite ||
        CelestialType.star ||
        CelestialType.constellation =>
          'assets/icons/stars/star.webp',
        CelestialType.galaxy => 'assets/icons/galaxy/andromeda.webp',
        CelestialType.nebula => 'assets/icons/nebula/orion_nebula.webp',
        CelestialType.cluster => 'assets/icons/cluster/pleidas.webp',
      };
}
