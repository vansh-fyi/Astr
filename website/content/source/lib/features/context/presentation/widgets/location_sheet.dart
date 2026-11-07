import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';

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

/// The location sheet: a scrollable list of saved places over a fixed footer of
/// two equal buttons (website/content/components/sheet.mdx, UAT G-10-8).
///
/// Nothing else lives here. A failed device lookup is the shell's place-recovery
/// dialog (`LocationRecoveryHost`), not a block in this sheet, and the device
/// fix has no row: an explicit current-location attempt comes from Home
/// pull-to-refresh and that dialog's Try again. **Choose last known Location**
/// exists only while a stored fix exists, with a caption naming its place and
/// recorded age.
class LocationSheet extends ConsumerWidget {
  const LocationSheet({super.key});

  /// Existing 11-metre selection tolerance.
  static const double _coordinateTolerance = 0.0001;
  static bool _same(GeoLocation active, UserLocation saved) =>
      (active.latitude - saved.latitude).abs() < _coordinateTolerance &&
      (active.longitude - saved.longitude).abs() < _coordinateTolerance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AstrContext> observer = ref.watch(astrContextProvider);
    final ObserverAcquisitionState acquisition =
        ref.watch(observerAcquisitionProvider);
    final AstrContext? current =
        observer.hasError || observer.isLoading ? null : observer.valueOrNull;
    final bool activeFix = current?.isCurrentLocation ?? false;
    final LastLocation? last = acquisition.lastKnown;

    void enterManually() {
      final GoRouter router = GoRouter.of(context);
      Navigator.pop(context);
      router.push('/settings/locations/add');
    }

    return AstrSheet(
        title: 'Location',
        subtitle: 'Saved places',
        onClose: () => Navigator.pop(context),
        closeIcon: Ionicons.close,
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
