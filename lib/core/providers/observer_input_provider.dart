import 'package:equatable/equatable.dart';

import '../../features/context/domain/entities/astr_context.dart';

/// Only inputs relevant to a calculation belong here. Generation and display
/// names are deliberately excluded: neither changes the scientific answer.
class ObserverInputKey extends Equatable {
  const ObserverInputKey({
    required this.latitude,
    required this.longitude,
    required this.model,
    this.instant,
    this.intervalEnd,
    this.identity,
  });

  factory ObserverInputKey.fromContext(
    AstrContext context, {
    required String model,
    DateTime? instant,
    DateTime? intervalEnd,
    String? identity,
  }) =>
      ObserverInputKey(
        latitude: context.location.latitude,
        longitude: context.location.longitude,
        model: model,
        instant: instant?.toUtc(),
        intervalEnd: intervalEnd?.toUtc(),
        identity: identity,
      );

  final double latitude;
  final double longitude;
  final String model;
  final DateTime? instant;
  final DateTime? intervalEnd;
  final String? identity;

  @override
  List<Object?> get props => <Object?>[
        latitude,
        longitude,
        model,
        instant,
        intervalEnd,
        identity,
      ];
}

/// A payload may be retained only for the exact scientific input it describes.
/// This presentation projection does not replace repository data envelopes.
class CurrentInput<T> {
  const CurrentInput.pending(this.key)
      : value = null,
        error = null,
        isLoading = true;
  const CurrentInput.ready(this.key, this.value)
      : error = null,
        isLoading = false;
  const CurrentInput.failed(this.key, this.error)
      : value = null,
        isLoading = false;

  final ObserverInputKey? key;
  final T? value;
  final Object? error;
  final bool isLoading;
  bool get hasValue => value != null;
  bool get hasError => error != null;

  CurrentInput<T> forKey(ObserverInputKey? current) =>
      current != null && current == key
          ? this
          : CurrentInput<T>.pending(current);
}
