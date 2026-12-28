import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:get_storage/get_storage.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/error/failure.dart';
import '../../../../core/services/i_location_service.dart';
import '../../../../core/services/location_service_provider.dart';
import '../../data/last_location_store.dart';
import '../../domain/entities/astr_context.dart';
import '../../domain/entities/geo_location.dart';
import '../../domain/entities/observer_timezone.dart';
import '../../domain/entities/observing_night_date.dart';
import '../../domain/repositories/i_geocoding_repository.dart';
import 'geocoding_provider.dart';
import 'gps_reminder_provider.dart';

export '../../data/last_location_store.dart' show LastLocation;

final Provider<DateTime Function()> observerClockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);
final Provider<LastLocationStore> lastLocationStoreProvider =
    Provider<LastLocationStore>((Ref ref) => StoredLastLocation(GetStorage()));

class LocationSelectionRequired implements Exception {
  const LocationSelectionRequired(this.failure, this.lastKnown,
      {this.previousContext, this.previousRecordedAt});
  final Failure failure;
  final LastLocation? lastKnown;
  final AstrContext? previousContext;
  final DateTime? previousRecordedAt;
  @override
  String toString() => 'Choose a location: ${failure.message}';
}

enum ObserverAcquisitionPhase {
  unresolved,
  acquiring,
  resolved,
  fallbackChoiceRequired
}

enum LocationAttemptOrigin { automatic, explicitCurrent }

/// Acquisition metadata never promotes an older selection to a current fix.
class ObserverAcquisitionState {
  const ObserverAcquisitionState({
    required this.phase,
    required this.attemptOrigin,
    required this.generation,
    this.failure,
    this.lastKnown,
    this.deviceFix,
    this.previousContext,
    this.previousRecordedAt,
  });
  final ObserverAcquisitionPhase phase;
  final LocationAttemptOrigin attemptOrigin;
  final int generation;
  final Failure? failure;
  final LastLocation? lastKnown;
  final GeoLocation? deviceFix;
  final AstrContext? previousContext;
  final DateTime? previousRecordedAt;
}

class AstrContextNotifier extends AsyncNotifier<AstrContext> {
  int _generation = 0;

  /// Identifies the place being resolved and persisted. It moves when a new
  /// place or acquisition begins and on disposal, never on a date change, so
  /// choosing another night keeps the same place's name lookup and its
  /// queued last-location write.
  int _placeGeneration = 0;
  bool _disposed = false;
  bool _acquiring = false;
  bool _foreground = true;

  void setForeground(bool value) {
    _foreground = value;
  }

  AstrContext? _selection;
  GeoLocation? _deviceFix;
  Completer<AstrContext>? _initial;
  Timer? _clockTimer;
  Future<void> _writes = Future<void>.value();
  bool persistenceFailed = false;
  DateTime? _recordedAt;
  AstrContext? _previousContext;
  DateTime? _previousRecordedAt;
  LocationAttemptOrigin _attemptOrigin = LocationAttemptOrigin.automatic;

  /// Set by a genuine return: the next resolved selection uses the current
  /// clock even if acquisition fails and the user then picks a place manually.
  bool _resetToCurrentTime = false;

  bool get isAcquiring => _acquiring;
  LastLocation? get lastKnown {
    try {
      return ref.read(lastLocationStoreProvider).read();
    } on Exception {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<AstrContext> build() {
    _disposed = false;
    final Completer<AstrContext> initial = Completer<AstrContext>();
    _initial = initial;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
      _placeGeneration++;
      _clockTimer?.cancel();
    });
    _clockTimer =
        Timer.periodic(const Duration(minutes: 1), (_) => advanceClock());
    unawaited(_acquire());
    return initial.future;
  }

  void _publish(AstrContext value) {
    if (_disposed) return;
    _selection = value;
    if (_initial case final Completer<AstrContext> initial
        when !initial.isCompleted) {
      initial.complete(value);
    }
    state = AsyncValue<AstrContext>.data(value);
  }

  /// D-13: moves an explicitly selected night that is outside the bounds of
  /// [observingNightBounds] to the nearest bound, judged against the place's
  /// own civil today. A current-time selection follows the clock and is never
  /// clamped. Returns [context] itself when nothing moves, so a caller can
  /// publish only on a real change.
  AstrContext _clampSelection(AstrContext context) {
    if (context.isCurrentTime) return context;
    final tz.TZDateTime today = observerTime(
        context.location, ref.read(observerClockProvider)());
    final DateTime clamped = clampObservingNight(context.selectedDate, today);
    if (identical(clamped, context.selectedDate)) return context;
    return context.copyWith(
        selectedDate: tz.TZDateTime(observerTimezone(context.location),
            clamped.year, clamped.month, clamped.day, clamped.hour,
            clamped.minute, clamped.second));
  }

  Future<void> _acquire(
      {LocationAttemptOrigin origin = LocationAttemptOrigin.automatic,
      AstrContext? keepOnFailure}) async {
    final int generation = ++_generation;
    final int placeGeneration = ++_placeGeneration;
    _attemptOrigin = origin;
    _acquiring = true;
    // D-06: only an explicit current-location attempt may clear a durable GPS
    // Ignore. Automatic opens, resumes and genuine-return resets never do. The
    // app keeps the reminder controller alive, so it exists here in use.
    if (origin == LocationAttemptOrigin.explicitCurrent &&
        ref.exists(gpsReminderProvider)) {
      ref.read(gpsReminderProvider).explicitCurrentAttempt();
    }
    final ILocationService service = ref.read(locationServiceProvider);
    void fail(Failure failure, StackTrace stack) {
      _deviceFix = null;
      if (keepOnFailure != null) {
        _previousContext = null;
        _previousRecordedAt = null;
        _publish(keepOnFailure);
        return;
      }
      final LocationSelectionRequired error = LocationSelectionRequired(
          failure, lastKnown,
          previousContext: _previousContext,
          previousRecordedAt: _previousRecordedAt);
      _selection = null;
      if (_initial case final Completer<AstrContext> initial
          when !initial.isCompleted) {
        initial.completeError(error, stack);
      }
      state = AsyncValue<AstrContext>.error(error, stack);
    }

    try {
      final Either<Failure, GeoLocation> result =
          await service.getCurrentLocation();
      if (_disposed || generation != _generation) return;
      _acquiring = false;
      result.fold((Failure failure) => fail(failure, StackTrace.current),
          (GeoLocation location) {
        _deviceFix = location;
        final AstrContext? previous = _selection ?? _previousContext;
        final bool currentTime =
            _resetToCurrentTime || (previous?.isCurrentTime ?? true);
        _resetToCurrentTime = false;
        _publish(_clampSelection(AstrContext(
            selectedDate: observerTime(
                location,
                currentTime
                    ? ref.read(observerClockProvider)()
                    : previous!.selectedDate),
            location: location,
            generation: generation,
            isCurrentTime: currentTime)));
        _previousContext = null;
        _previousRecordedAt = null;
        _persist(location, placeGeneration,
            ref.read(observerClockProvider)().toUtc());
        unawaited(_resolveName(location, placeGeneration));
      });
    } catch (error, stack) {
      if (_disposed || generation != _generation) return;
      _acquiring = false;
      fail(const LocationFailure('Current location is unavailable.'), stack);
    } finally {
      if (generation == _generation) _acquiring = false;
    }
  }

  Future<void> refreshLocation(
          {LocationAttemptOrigin origin = LocationAttemptOrigin.automatic}) =>
      _refreshLocation(origin: origin);

  /// A failed attempt from the location picker lets the user keep observing
  /// from the place they already selected while the picker offers a retry.
  Future<void> selectCurrentLocation() async {
    if (_acquiring) return;
    await _refreshLocation(
        origin: LocationAttemptOrigin.explicitCurrent,
        keepOnFailure: _selection);
  }

  Future<void> _refreshLocation(
      {required LocationAttemptOrigin origin,
      AstrContext? keepOnFailure}) async {
    // Old data is not a newly selected current fix.
    _previousContext = _selection ?? _previousContext;
    _previousRecordedAt = _recordedAt ?? _previousRecordedAt;
    if (_previousContext case final AstrContext previous) {
      // Riverpod retains data through loading/error transitions. Retained GPS
      // coordinates are an older fix, never a newly acquired current location.
      state = AsyncValue<AstrContext>.data(previous.copyWith(
          origin: previous.origin == SelectionOrigin.currentFix
              ? SelectionOrigin.lastKnown
              : previous.origin));
    }
    state = const AsyncValue<AstrContext>.loading();
    await _acquire(origin: origin, keepOnFailure: keepOnFailure);
  }

  /// D-01 genuine return: reset both place and time to current. The attempt
  /// stays automatic, so it can never clear a durable GPS Ignore, and an
  /// acquisition that is already running is not restarted.
  Future<void> resetToCurrentSelection() async {
    if (_acquiring) return;
    _resetToCurrentTime = true;
    await refreshLocation();
  }

  void updateDate(DateTime date) {
    final AstrContext? selected = _selection;
    if (selected == null) return;
    _acquiring = false;
    _resetToCurrentTime = false;
    _previousContext = null;
    _previousRecordedAt = null;
    _publish(_clampSelection(selected.copyWith(
        selectedDate: tz.TZDateTime(
            observerTimezone(selected.location),
            date.year,
            date.month,
            date.day,
            date.hour,
            date.minute,
            date.second),
        isCurrentTime: false,
        generation: ++_generation)));
  }

  /// [recordedAt] is when the coordinates were originally recorded; it defaults
  /// to now and must be passed when reusing an older stored location.
  Future<void> updateLocation(GeoLocation location,
      {DateTime? recordedAt,
      SelectionOrigin origin = SelectionOrigin.manual}) async {
    if (!location.latitude.isFinite ||
        !location.longitude.isFinite ||
        location.latitude.abs() > 90 ||
        location.longitude.abs() > 180) {
      throw ArgumentError('Invalid location coordinates');
    }
    final int generation = ++_generation;
    final int placeGeneration = ++_placeGeneration;
    _acquiring = false;
    // After a genuine return the manual place starts from the current time.
    final bool resetTime = _resetToCurrentTime;
    _resetToCurrentTime = false;
    final AstrContext? previous =
        resetTime ? null : _selection ?? _previousContext;
    _publish(_clampSelection(AstrContext(
      location: location,
      selectedDate: observerTime(location,
          previous?.selectedDate ?? ref.read(observerClockProvider)()),
      origin: origin,
      isCurrentTime: previous?.isCurrentTime ?? true,
      generation: generation,
    )));
    _previousContext = null;
    _previousRecordedAt = null;
    _persist(
        location,
        placeGeneration,
        origin == SelectionOrigin.lastKnown
            ? recordedAt?.toUtc()
            : recordedAt?.toUtc() ?? ref.read(observerClockProvider)().toUtc());
    await _resolveName(location, placeGeneration);
  }

  Future<void> useLastKnownLocation() async {
    final LastLocation? value = lastKnown;
    // Keep the original age: choosing a stored place must not make it look fresh.
    if (value != null) {
      await updateLocation(value.location,
          recordedAt: value.recordedAt, origin: SelectionOrigin.lastKnown);
    }
  }

  void advanceClock() {
    final AstrContext? selected = _selection;
    if (_disposed || !_foreground || _acquiring || selected == null) return;
    if (selected.isCurrentTime) {
      _publish(selected.copyWith(
          selectedDate: observerTime(
              selected.location, ref.read(observerClockProvider)())));
      return;
    }
    // D-13: a chosen night is re-checked as the day rolls over, and published
    // only when it really moved so a minute tick never republishes.
    final AstrContext clamped = _clampSelection(selected);
    if (!identical(clamped, selected)) _publish(clamped);
  }

  Future<void> _resolveName(GeoLocation location, int placeGeneration) async {
    if (location.placeName != null || location.name != null) return;
    final IGeocodingRepository repository =
        ref.read(geocodingRepositoryProvider);
    try {
      final Either<Failure, String> result =
          await repository.getPlaceName(location.latitude, location.longitude);
      if (_disposed ||
          placeGeneration != _placeGeneration ||
          _selection == null) {
        return;
      }
      result.fold((Failure failure) {}, (String name) {
        final GeoLocation resolved = location.copyWith(placeName: name);
        _publish(_selection!.copyWith(location: resolved));
        _persist(resolved, placeGeneration, _recordedAt);
      });
    } on Exception {
      // Coordinates remain usable if reverse geocoding is unavailable.
    }
  }

  void _persist(
      GeoLocation location, int placeGeneration, DateTime? recordedAt) {
    final LastLocationStore store = ref.read(lastLocationStoreProvider);
    _recordedAt = recordedAt;
    _writes = _writes.then((_) async {
      if (_disposed || placeGeneration != _placeGeneration) return;
      try {
        await store.write(LastLocation(location, recordedAt));
        persistenceFailed = false;
      } on Exception {
        persistenceFailed = true;
      }
    });
  }
}

final AsyncNotifierProvider<AstrContextNotifier, AstrContext>
    astrContextProvider =
    AsyncNotifierProvider<AstrContextNotifier, AstrContext>(
        AstrContextNotifier.new);

final Provider<ObserverAcquisitionState> observerAcquisitionProvider =
    Provider<ObserverAcquisitionState>((Ref ref) {
  final AsyncValue<AstrContext> observer = ref.watch(astrContextProvider);
  final AstrContextNotifier owner = ref.read(astrContextProvider.notifier);
  final LocationSelectionRequired? error = switch (observer.error) {
    final LocationSelectionRequired value => value,
    _ => null,
  };
  return ObserverAcquisitionState(
    phase: observer.isLoading || owner.isAcquiring
        ? ObserverAcquisitionPhase.acquiring
        : error != null || observer.hasError
            ? ObserverAcquisitionPhase.fallbackChoiceRequired
            : observer.hasValue
                ? ObserverAcquisitionPhase.resolved
                : ObserverAcquisitionPhase.unresolved,
    attemptOrigin: owner._attemptOrigin,
    generation: owner._generation,
    failure: error?.failure,
    lastKnown: error?.lastKnown ?? owner.lastKnown,
    deviceFix: owner._deviceFix,
    previousContext: error?.previousContext ?? owner._previousContext,
    previousRecordedAt: error?.previousRecordedAt ?? owner._previousRecordedAt,
  );
});
