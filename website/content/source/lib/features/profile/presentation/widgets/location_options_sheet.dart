import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/user_location.dart';
import '../providers/user_locations_provider.dart';

Future<void> showLocationOptions(
        BuildContext context, WidgetRef ref, UserLocation location,
        {bool showPin = true}) =>
    showAstrSheet<void>(
        context: context,
        builder: (BuildContext sheetContext) => AstrSheet(
                expand: false,
                title: location.name,
                subtitle:
                    '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                onClose: () => Navigator.pop(sheetContext),
                closeIcon: Ionicons.close,
                children: <Widget>[
                  AstrListRow(
                      title: 'Edit',
                      icon: Ionicons.create,
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        context.push('/settings/locations/add',
                            extra: location);
                      }),
                  if (showPin)
                    AstrListRow(
                        title: location.isPinned ? 'Unpin' : 'Pin',
                        icon: location.isPinned
                            ? Ionicons.pin
                            : Ionicons.pin_outline,
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          try {
                            final bool pinned = await ref
                                .read(userLocationsNotifierProvider.notifier)
                                .togglePinned(location.id);
                            if (context.mounted) {
                              showAstrToast(
                                  context,
                                  pinned
                                      ? 'Location pinned'
                                      : 'Location unpinned');
                            }
                          } catch (_) {
                            if (context.mounted) {
                              showAstrToast(
                                  context, 'Failed to update pin status',
                                  kind: AstrToastKind.error);
                            }
                          }
                        }),
                  AstrListRow(
                      title: 'Delete',
                      icon: Ionicons.trash,
                      tone: AstrTone.oxygenAirglow,
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        final bool confirmed = await showAstrDialog(
                            context: context,
                            title: 'Delete ${location.name}?',
                            message: 'This action cannot be undone.',
                            confirmLabel: 'Delete',
                            confirmTone: AstrTone.oxygenAirglow);
                        if (confirmed && context.mounted) {
                          await deleteLocationWithFeedback(
                              context, ref, location);
                        }
                      }),
                ]));

Future<void> deleteLocationWithFeedback(
    BuildContext context, WidgetRef ref, UserLocation location) async {
  try {
    await ref
        .read(userLocationsNotifierProvider.notifier)
        .deleteLocation(location.id);
  } catch (_) {
    if (context.mounted) {
      showAstrToast(context, 'Failed to delete location',
          kind: AstrToastKind.error);
    }
    return;
  }
  if (!context.mounted) return;
  final AstrContext? current = ref.read(astrContextProvider).valueOrNull;
  final bool selected = current != null &&
      !current.isCurrentLocation &&
      current.location.matchesCoordinates(location.latitude, location.longitude);
  if (selected) {
    await ref.read(astrContextProvider.notifier).refreshLocation(
        origin: LocationAttemptOrigin.explicitCurrent);
  }
  if (!context.mounted) return;
  final bool resetToCurrent = selected &&
      (ref.read(astrContextProvider).valueOrNull?.isCurrentLocation ?? false);
  showAstrToast(
      context,
      resetToCurrent
          ? '${location.name} deleted. Reset to current location.'
          : '${location.name} deleted');
}
