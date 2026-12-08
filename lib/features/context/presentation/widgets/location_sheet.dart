import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_layout.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/error/failure.dart';
import '../../../profile/domain/entities/user_location.dart';
import '../../../profile/presentation/providers/user_locations_provider.dart';
import '../../../profile/presentation/widgets/location_options_sheet.dart';
import '../../domain/entities/astr_context.dart';
import '../../domain/entities/geo_location.dart';
import '../providers/astr_context_provider.dart';

/// The device location and saved places above the manual and last-known actions.
class LocationSheet extends ConsumerWidget {
  const LocationSheet({super.key});

  static bool _same(GeoLocation active, UserLocation saved) =>
      active.matchesCoordinates(saved.latitude, saved.longitude);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AstrContext> observer = ref.watch(astrContextProvider);
    final ObserverAcquisitionState acquisition =
        ref.watch(observerAcquisitionProvider);
    final AstrContext? current =
        observer.hasError || observer.isLoading ? null : observer.valueOrNull;
    final bool activeFix = current?.isCurrentLocation ?? false;
    final bool acquiring =
        acquisition.phase == ObserverAcquisitionPhase.acquiring;
    final GeoLocation? deviceFix =
        activeFix ? current!.location : acquisition.deviceFix;
    final LastLocation? last = acquisition.lastKnown;

    Future<void> selectCurrentLocation() async {
      if (!activeFix) {
        await ref.read(astrContextProvider.notifier).selectCurrentLocation();
        if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
        final AsyncValue<AstrContext> result = ref.read(astrContextProvider);
        if (result.isLoading ||
            result.hasError ||
            result.valueOrNull?.isCurrentLocation != true) {
          return;
        }
      }
      Navigator.pop(context);
    }

    void enterManually() {
      final GoRouter router = GoRouter.of(context);
      Navigator.pop(context);
      // The shell's recovery dialogs wait while Add Location covers it.
      router.push('/add-location');
    }

    return AstrSheet(
        title: 'Location',
        onClose: () => Navigator.pop(context),
        closeIcon: TablerIcons.x,
        // The footer keeps its own height. Past the minor share of the screen
        // (very large text with a long place name, or a short screen) it
        // scrolls inside itself, so the header and list never overflow.
        // Clip.none keeps the buttons' glow.
        footer: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.sizeOf(context).height * AstrLayout.minor),
            child: SingleChildScrollView(
                clipBehavior: Clip.none,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AstrSpace.f8,
                    children: <Widget>[
                      if (last != null)
                        Text(
                            '${locationIdentity(last.location)} · ${recordedLocationAge(last.recordedAt, ref.read(observerClockProvider)())}',
                            style: AstrText.labelSm),
                      AstrGlassButton(
                          label: 'Enter location manually',
                          wrapLabel: true,
                          onPressed: enterManually),
                      if (last != null)
                        AstrGlassButton(
                            label: 'Choose last known Location',
                            variant: AstrButtonVariant.glass,
                            wrapLabel: true,
                            onPressed: () async {
                              final NavigatorState navigator =
                                  Navigator.of(context);
                              await ref
                                  .read(astrContextProvider.notifier)
                                  .useLastKnownLocation();
                              if (context.mounted) navigator.pop();
                            }),
                    ]))),
        children: <Widget>[
          AstrListRow(
            title: 'Current Location',
            subtitle: acquiring
                ? 'Finding your location…'
                : deviceFix == null
                    ? 'Location Unavailable'
                    : '${deviceFix.latitude.toStringAsFixed(4)}, ${deviceFix.longitude.toStringAsFixed(4)}',
            icon: TablerIcons.currentLocation,
            trailingIcon:
                !acquiring && deviceFix == null ? TablerIcons.refresh : null,
            selected: activeFix,
            onPressed: acquiring ? null : selectCurrentLocation,
          ),
          ref.watch(userLocationsNotifierProvider).when(
              data: (List<UserLocation> locations) => locations.isEmpty
                  ? const AstrStatus(
                      kind: AstrStatusKind.empty, title: 'No saved locations')
                  : Column(spacing: AstrSpace.f8, children: <Widget>[
                      for (final UserLocation place in locations)
                        AstrListRow(
                            title: place.name,
                            subtitle:
                                '${place.latitude.toStringAsFixed(4)}, ${place.longitude.toStringAsFixed(4)}',
                            icon: TablerIcons.mapPin,
                            selected: !activeFix &&
                                current != null &&
                                _same(current.location, place),
                            trailing: Column(
                                mainAxisSize: MainAxisSize.min,
                                spacing: AstrSpace.f5,
                                children: <Widget>[
                                  if (place.isPinned) const AstrPill('Pinned')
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
  String ago(int count, String unit) =>
      'Recorded $count $unit${count == 1 ? '' : 's'} ago';
  if (age.inDays > 0) return ago(age.inDays, 'day');
  if (age.inHours > 0) return ago(age.inHours, 'hour');
  if (age.inMinutes > 0) return ago(age.inMinutes, 'minute');
  return 'Recorded just now';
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
