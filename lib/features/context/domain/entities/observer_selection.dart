import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import 'astr_context.dart';
import 'geo_location.dart';
import 'observer_elevation.dart';

/// The resolved observer shared by Home, Forecast and object detail: place,
/// origin, time mode, instant, timezone, observing night and elevation.
/// See docs/runtime-contracts.md, "Observer selection and asynchronous work".
class ObserverSelection extends Equatable {
  const ObserverSelection({required this.context, required this.night, this.elevation});

  final AstrContext context;

  /// The observing night for [instant]; its civil date is the observing date.
  final ObservingNight night;

  /// Elevation with provenance, or null while it is still being resolved for
  /// this place. A previous place's elevation is never carried over.
  final DataEnvelope<ObserverElevation>? elevation;

  GeoLocation get location => context.location;
  SelectionOrigin get origin => context.origin;
  bool get isCurrentTime => context.isCurrentTime;
  int get generation => context.generation;

  /// IANA timezone of the observer.
  String get timezone => context.timezone;

  /// The selected instant in UTC.
  DateTime get instant => context.selectedDate.toUtc();

  /// Local calendar date on which the observing night begins.
  DateTime get observingDate => night.civilDate;

  @override
  List<Object?> get props => <Object?>[context, night, elevation];
}
