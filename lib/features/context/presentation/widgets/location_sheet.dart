import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ionicons/ionicons.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/error/failure.dart';
import '../../../profile/domain/entities/user_location.dart';
import '../../../profile/presentation/providers/user_locations_provider.dart';
import '../../../profile/presentation/widgets/location_options_sheet.dart';
import '../../domain/entities/astr_context.dart';
import '../../domain/entities/geo_location.dart';
import '../providers/astr_context_provider.dart';

class LocationSheet extends ConsumerStatefulWidget {
  const LocationSheet({super.key});
  @override
  ConsumerState<LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends ConsumerState<LocationSheet> {
  bool _isLoadingGPS = false;
  static const double _coordinateTolerance =
      0.0001; // Existing 11-metre selection tolerance.
  bool _same(GeoLocation active, UserLocation saved) =>
      (active.latitude - saved.latitude).abs() < _coordinateTolerance &&
      (active.longitude - saved.longitude).abs() < _coordinateTolerance;
  @override
  Widget build(BuildContext context) {
    final AsyncValue<AstrContext> observer = ref.watch(astrContextProvider);
    final ObserverAcquisitionState acquisition =
        ref.watch(observerAcquisitionProvider);
    final AstrContext? current =
        observer.hasError || observer.isLoading ? null : observer.valueOrNull;
    final bool activeFix = current?.isCurrentLocation ?? false;
    final bool acquiring = _isLoadingGPS ||
        acquisition.phase == ObserverAcquisitionPhase.acquiring;
    void chooseLocation() {
      final GoRouter router = GoRouter.of(context);
      Navigator.pop(context);
      router.push('/settings/locations/add');
    }

    return AstrSheet(
        title: 'Location',
        onClose: () => Navigator.pop(context),
        closeIcon: Ionicons.close,
        children: <Widget>[
          AstrListRow(
              title: 'Current Location',
              subtitle: activeFix
                  ? current!.location.placeName
                  : 'Use device location',
              icon: Ionicons.navigate,
              selected: activeFix,
              enabled: !acquiring,
              onPressed: () async {
                if (activeFix) {
                  Navigator.pop(context);
                  return;
                }
                setState(() => _isLoadingGPS = true);
                try {
                  await ref.read(astrContextProvider.notifier).refreshLocation(
                      origin: LocationAttemptOrigin.explicitCurrent);
                  if (context.mounted &&
                      ref.read(astrContextProvider).hasValue) {
                    Navigator.pop(context);
                  }
                } finally {
                  if (mounted) setState(() => _isLoadingGPS = false);
                }
              }),
          if (acquiring)
            AstrStatus(
                kind: AstrStatusKind.loading,
                title: 'Finding your location',
                actionLabel: 'Choose location',
                onAction: chooseLocation),
          if (acquisition.failure case final Failure failure)
            AstrStatus(
                kind: AstrStatusKind.unavailable,
                title: locationRecoveryTitle(failure),
                detail: locationRecoveryDetail(failure),
                actionLabel: 'Choose location',
                onAction: chooseLocation),
          if (acquisition.previousContext case final AstrContext previous)
            AstrStatus(
                kind: AstrStatusKind.unavailable,
                title: 'Previous selection',
                detail:
                    '${locationIdentity(previous.location)}\n${DateFormat('d MMM y, HH:mm').format(previous.localTime)} · ${previous.timezone}'),
          if (observer.hasError || acquiring) ...<Widget>[
            if (acquisition.lastKnown case final LastLocation last) ...<Widget>[
              AstrStatus(
                  kind: AstrStatusKind.unavailable,
                  title: 'Last-known location',
                  detail:
                      '${locationIdentity(last.location)}\n${recordedLocationAge(last.recordedAt, ref.read(observerClockProvider)())}'),
              AstrGlassButton(
                  label: 'Use last-known location',
                  wrapLabel: true,
                  onPressed: () async {
                    await ref
                        .read(astrContextProvider.notifier)
                        .useLastKnownLocation();
                    if (context.mounted) Navigator.pop(context);
                  }),
            ],
          ],
          const AstrSectionHeader('SAVED LOCATIONS'),
          ref.watch(userLocationsNotifierProvider).when(
              data: (List<UserLocation> locations) =>
                  Column(spacing: AstrSpace.f8, children: <Widget>[
                    for (final UserLocation place in locations)
                      AstrListRow(
                          title: place.name,
                          subtitle:
                              '${place.latitude.toStringAsFixed(4)}, ${place.longitude.toStringAsFixed(4)}',
                          icon: Ionicons.location,
                          selected: !activeFix &&
                              current != null &&
                              _same(current.location, place),
                          trailing: Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: AstrSpace.f5,
                              children: <Widget>[
                                if (place.isPinned) const AstrPill('Pinned'),
                                if (UserLocationsNotifier.isStale(place))
                                  const AstrPill('Stale', quiet: true)
                              ]),
                          onLongPress: () => showLocationOptions(
                              context, ref, place,
                              showPin: false),
                          onPressed: () {
                            if (!activeFix &&
                                current != null &&
                                _same(current.location, place)) {
                              Navigator.pop(context);
                              return;
                            }
                            ref
                                .read(astrContextProvider.notifier)
                                .updateLocation(GeoLocation(
                                    latitude: place.latitude,
                                    longitude: place.longitude,
                                    name: place.name));
                            Navigator.pop(context);
                          }),
                  ]),
              loading: () => const AstrStatus(
                  kind: AstrStatusKind.loading,
                  title: 'Loading saved locations'),
              error: (_, __) => const AstrStatus(
                  kind: AstrStatusKind.unavailable,
                  title: 'Saved locations unavailable')),
          AstrListRow(
              title: 'Add location manually',
              icon: Ionicons.add,
              trailingIcon: Ionicons.chevron_forward,
              onPressed: chooseLocation),
        ]);
  }
}

String locationIdentity(GeoLocation location) =>
    location.placeName ??
    location.name ??
    '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}';

String recordedLocationAge(DateTime? recordedAt, DateTime now) {
  if (recordedAt == null) return 'Age unknown';
  final Duration age = now.toUtc().difference(recordedAt.toUtc());
  if (age.isNegative) return 'Recorded ${recordedAt.toUtc().toIso8601String()}';
  if (age.inDays > 0) return 'Recorded ${age.inDays} days ago';
  if (age.inHours > 0) return 'Recorded ${age.inHours} hours ago';
  return 'Recorded ${age.inMinutes} minutes ago';
}

String locationRecoveryTitle(Failure failure) => switch (failure) {
      LocationServicesDisabledFailure() => 'Location services are off',
      PermissionFailure() => 'Location access is off for Astr',
      TimeoutFailure() => 'Couldn’t find your location',
      _ => 'Current location unavailable',
    };

String locationRecoveryDetail(Failure failure) => switch (failure) {
      LocationServicesDisabledFailure() =>
        'Turn on location services in your device settings to use your current location. You can also choose a place manually.',
      PermissionFailure() =>
        'Choose a place manually, or allow access in your device settings.',
      _ => 'Choose a place manually or try again.',
    };
