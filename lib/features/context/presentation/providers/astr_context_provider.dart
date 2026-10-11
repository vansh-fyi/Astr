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
import '../../domain/repositories/i_geocoding_repository.dart';
import 'geocoding_provider.dart';

export '../../data/last_location_store.dart' show LastLocation;

final Provider<DateTime Function()> observerClockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);
final Provider<LastLocationStore> lastLocationStoreProvider =
    Provider<LastLocationStore>((Ref ref) => StoredLastLocation(GetStorage()));

class LocationSelectionRequired implements Exception {
  const LocationSelectionRequired(this.failure, this.lastKnown);
  final Failure failure;
  final LastLocation? lastKnown;
  @override
  String toString() => 'Choose a location: ${failure.message}';
}

class AstrContextNotifier extends AsyncNotifier<AstrContext> {
  int _generation = 0;
  bool _disposed = false;
  bool _acquiring = false;
  bool _foreground = true;

  void setForeground(bool value) { _foreground = value; }
  AstrContext? _selection;
  Completer<AstrContext>? _initial;
  Timer? _clockTimer;
  Future<void> _writes = Future<void>.value();
  bool persistenceFailed = false;
  DateTime? _recordedAt;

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
      _clockTimer?.cancel();
    });
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) => advanceClock());
    unawaited(_acquire());
    return initial.future;
  }

  void _publish(AstrContext value) {
    if (_disposed) return;
    _selection = value;
    if (_initial case final Completer<AstrContext> initial when !initial.isCompleted) {
      initial.complete(value);
    }
    state = AsyncValue<AstrContext>.data(value);
  }

  Future<void> _acquire() async {
    final int generation = ++_generation;
    _acquiring = true;
    final ILocationService service = ref.read(locationServiceProvider);
    try {
      final Either<Failure, GeoLocation> result = await service.getCurrentLocation();
      if (_disposed || generation != _generation) return;
      result.fold((Failure failure) {
        final LocationSelectionRequired error = LocationSelectionRequired(failure, lastKnown);
        _selection = null;
        if (_initial case final Completer<AstrContext> initial when !initial.isCompleted) {
          initial.completeError(error, StackTrace.current);
        }
        state = AsyncValue<AstrContext>.error(error, StackTrace.current);
      }, (GeoLocation location) {
        _publish(AstrContext(selectedDate: observerTime(location, ref.read(observerClockProvider)()),
          location: location, generation: generation));
        _persist(location, generation, ref.read(observerClockProvider)().toUtc());
        unawaited(_resolveName(location, generation));
      });
    } on Exception catch (error, stack) {
      if (_disposed || generation != _generation) return;
      final LocationSelectionRequired failure = LocationSelectionRequired(
        const LocationFailure('Current location is unavailable.'), lastKnown);
      _selection = null;
      if (_initial case final Completer<AstrContext> initial when !initial.isCompleted) {
        initial.completeError(failure, stack);
      }
      state = AsyncValue<AstrContext>.error(failure, stack);
    } finally {
      if (generation == _generation) _acquiring = false;
    }
  }

  Future<void> refreshLocation() async {
    // Old data is not a newly selected current fix.
    state = const AsyncValue<AstrContext>.loading();
    await _acquire();
  }

  void updateDate(DateTime date) {
    final AstrContext? selected = _selection;
    if (selected == null) return;
    _acquiring = false;
    _publish(selected.copyWith(selectedDate: tz.TZDateTime(observerTimezone(selected.location),
      date.year, date.month, date.day, date.hour, date.minute, date.second), isCurrentTime: false,
      generation: ++_generation));
  }

  /// [recordedAt] is when the coordinates were originally recorded; it defaults
  /// to now and must be passed when reusing an older stored location.
  Future<void> updateLocation(GeoLocation location, {DateTime? recordedAt,
      SelectionOrigin origin = SelectionOrigin.manual}) async {
    if (!location.latitude.isFinite || !location.longitude.isFinite ||
        location.latitude.abs() > 90 || location.longitude.abs() > 180) {
      throw ArgumentError('Invalid location coordinates');
    }
    final int generation = ++_generation;
    _acquiring = false;
    _publish(AstrContext(
      location: location,
      selectedDate: observerTime(location, _selection?.selectedDate ?? ref.read(observerClockProvider)()),
      origin: origin,
      isCurrentTime: _selection?.isCurrentTime ?? true,
      generation: generation,
    ));
    _persist(location, generation, recordedAt?.toUtc() ?? ref.read(observerClockProvider)().toUtc());
    await _resolveName(location, generation);
  }

  Future<void> useLastKnownLocation() async {
    final LastLocation? value = lastKnown;
    // Keep the original age: choosing a stored place must not make it look fresh.
    if (value != null) {
      await updateLocation(value.location, recordedAt: value.recordedAt, origin: SelectionOrigin.lastKnown);
    }
  }

  void advanceClock() {
    final AstrContext? selected = _selection;
    if (!_disposed && _foreground && !_acquiring && selected != null && selected.isCurrentTime) {
      _publish(selected.copyWith(selectedDate: observerTime(selected.location, ref.read(observerClockProvider)())));
    }
  }

  Future<void> _resolveName(GeoLocation location, int generation) async {
    if (location.placeName != null || location.name != null) return;
    final IGeocodingRepository repository = ref.read(geocodingRepositoryProvider);
    try {
      final Either<Failure, String> result = await repository.getPlaceName(location.latitude, location.longitude);
      if (_disposed || generation != _generation || _selection == null) return;
      result.fold((Failure failure) {}, (String name) {
        final GeoLocation resolved = location.copyWith(placeName: name);
        _publish(_selection!.copyWith(location: resolved));
        _persist(resolved, generation, _recordedAt);
      });
    } on Exception {
      // Coordinates remain usable if reverse geocoding is unavailable.
    }
  }

  void _persist(GeoLocation location, int generation, DateTime? recordedAt) {
    final LastLocationStore store = ref.read(lastLocationStoreProvider);
    _recordedAt = recordedAt;
    _writes = _writes.then((_) async {
      if (_disposed || generation != _generation) return;
      try {
        await store.write(LastLocation(location, recordedAt));
        persistenceFailed = false;
      } on Exception {
        persistenceFailed = true;
      }
    });
  }
}

/// Shortest background time that counts as a genuine resume. Shorter pauses
/// (permission dialogs, pickers, notification shade) keep the active selection.
const Duration kResumeReacquireThreshold = Duration(seconds: 30);

/// Whether returning to the foreground should discard the selection and
/// acquire a fresh current location.
bool shouldReacquireOnResume({
  required Duration? pausedFor,
  required bool acquiringAtPause,
  required bool acquiringNow,
}) =>
    pausedFor != null &&
    pausedFor >= kResumeReacquireThreshold &&
    !acquiringAtPause &&
    !acquiringNow;

final AsyncNotifierProvider<AstrContextNotifier, AstrContext> astrContextProvider =
    AsyncNotifierProvider<AstrContextNotifier, AstrContext>(AstrContextNotifier.new);
