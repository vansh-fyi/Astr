import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';

import '../../../../core/widgets/glass_panel.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_type.dart';
import '../../../../core/widgets/glass_toast.dart';
import '../../../profile/domain/entities/user_location.dart';
import '../../../profile/presentation/providers/user_locations_provider.dart';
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

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AstrContext> astrContextAsync = ref.watch(astrContextProvider);
    final AsyncValue<List<UserLocation>> savedLocationsAsync = ref.watch(userLocationsNotifierProvider);
    
    final AstrContext? currentContext = astrContextAsync.value;
    final bool isCurrentLocationActive = currentContext?.isCurrentLocation ?? false;

    return DecoratedBox(
      decoration: _buildBottomSheetDecoration(),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 24,
          bottom: 50.0 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildDragHandle(),
            const SizedBox(height: 24),
            const Text(
              'Select Location',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            
            if (astrContextAsync.error is LocationSelectionRequired) ...<Widget>[
              Text('Current location unavailable. Search for a place or choose a saved location.', style: AstrType.style(0)),
              if ((astrContextAsync.error! as LocationSelectionRequired).lastKnown case final LastLocation last) ...<Widget>[
                Text(last.recordedAt == null ? 'Last-known location · age unknown'
                  : 'Last-known location · ${DateTime.now().toUtc().difference(last.recordedAt!).inMinutes} minutes ago',
                  style: AstrType.style(-1)),
                AstrGlassButton(label: 'Use last-known location', onPressed: () async {
                  await ref.read(astrContextProvider.notifier).useLastKnownLocation();
                  if (mounted) Navigator.pop(context);
                }),
              ],
            ],

            // 1. Current Location (GPS) Option
            GlassPanel(
              onTap: () async {
                if (isCurrentLocationActive) {
                  Navigator.pop(context);
                  return;
                }

                setState(() => _isLoadingGPS = true);
                try {
                  await ref.read(astrContextProvider.notifier).refreshLocation();
                  if (mounted && ref.read(astrContextProvider).hasValue) Navigator.pop(context);
                } finally {
                  if (mounted) setState(() => _isLoadingGPS = false);
                }
              },
              padding: const EdgeInsets.all(16),
              border: isCurrentLocationActive 
                  ? Border.all(color: Colors.blueAccent)
                  : null,
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blueAccent.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: _isLoadingGPS 
                        ? const SizedBox(
                            width: 20, 
                            height: 20, 
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blueAccent)
                          )
                        : const Icon(Ionicons.navigate, color: Colors.blueAccent, size: 20),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Current Location',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // We don't show specific coords here unless active, or maybe just "GPS"
                        Text(
                          isCurrentLocationActive 
                              ? (currentContext?.location.placeName ?? 'Unknown')
                              : 'Use device location',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (isCurrentLocationActive)
                    const Icon(Icons.check_circle, color: Colors.blueAccent, size: 20),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 2. Saved Locations List
            savedLocationsAsync.when(
              data: (List<UserLocation> locations) {
                if (locations.isEmpty) return const SizedBox.shrink();
                
                return Column(
                  children: locations.map((UserLocation loc) {
                    final bool isActive = !isCurrentLocationActive && 
                        currentContext != null &&
                        _isSameLocation(currentContext.location, loc);
                    final bool isStale = UserLocationsNotifier.isStale(loc);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GlassPanel(
                        onTap: () {
                          if (isActive) {
                            Navigator.pop(context);
                            return;
                           }
                          
                          final GeoLocation geoLocation = GeoLocation(
                            latitude: loc.latitude,
                            longitude: loc.longitude,
                            name: loc.name,
                          );
                          
                          ref.read(astrContextProvider.notifier).updateLocation(geoLocation);
                          Navigator.pop(context);
                        },
                        onLongPress: () => _showLocationOptions(context, ref, loc),
                        padding: const EdgeInsets.all(16),
                        border: isActive 
                            ? Border.all(color: Colors.blueAccent) 
                            : null,
                        child: Row(
                          children: <Widget>[
                            // Location icon with pin badge overlay
                            Stack(
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Ionicons.location, 
                                    color: isStale ? Colors.white.withValues(alpha: 0.5) : Colors.white, 
                                    size: 20,
                                  ),
                                ),
                                // Pin badge (top-right corner)
                                if (loc.isPinned)
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        color: Colors.amber,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Ionicons.pin,
                                        size: 8,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Flexible(
                                        child: Text(
                                          loc.name,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: isStale ? Colors.white.withValues(alpha: 0.6) : Colors.white,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      // Stale badge
                                      if (isStale)
                                        Container(
                                          margin: const EdgeInsets.only(left: 8),
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: Colors.orange.withValues(alpha: 0.6), width: 1),
                                          ),
                                          child: const Text(
                                            'Stale',
                                            style: TextStyle(
                                              fontSize: 9,
                                              color: Colors.orange,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${loc.latitude.toStringAsFixed(4)}, ${loc.longitude.toStringAsFixed(4)}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.white.withValues(alpha: isStale ? 0.4 : 0.7),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (isActive)
                              const Icon(Icons.check_circle, color: Colors.blueAccent, size: 20),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),

            // 3. Add Location Manually Button
            GlassPanel(
              onTap: () {
                Navigator.pop(context); // Close sheet
                context.push('/settings/locations/add'); // Navigate to add screen
              },
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Ionicons.add, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Add Location Manually',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationOptions(BuildContext context, WidgetRef ref, UserLocation location) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => Container(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 24,
          bottom: 50.0 + MediaQuery.of(context).padding.bottom,
        ),
        decoration: _buildBottomSheetDecoration(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildDragHandle(),
            const SizedBox(height: 24),
            Text(
              location.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            
            // Edit Option
            GlassPanel(
              onTap: () {
                context.pop(); // Close sheet
                // We need to close the LocationSheet as well if we want to go to edit screen cleanly
                // But context.pop() only closes the options sheet.
                // If we push, it goes on top.
                // Let's just push.
                context.push('/settings/locations/add', extra: location);
              },
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blueAccent.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Ionicons.create, color: Colors.blueAccent, size: 20),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Edit Location',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            // Delete Option
            GlassPanel(
              onTap: () {
                context.pop(); // Close options sheet
                _deleteLocation(context, ref, location);
              },
              padding: const EdgeInsets.all(16),
              border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Ionicons.trash, color: Colors.redAccent, size: 20),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Delete Location',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteLocation(BuildContext context, WidgetRef ref, UserLocation location) {
    // We are in LocationSheet.
    // If we delete, we should probably close the sheet or refresh it.
    // The provider watcher will refresh the list automatically.
    
    final AstrContext? currentContext = ref.read(astrContextProvider).value;
    
    // Robust comparison using epsilon
    final bool isCurrent = currentContext != null && 
        _isSameLocation(currentContext.location, location);

    ref.read(userLocationsNotifierProvider.notifier).deleteLocation(location.id);

    if (isCurrent) {
      ref.read(astrContextProvider.notifier).refreshLocation();
      showGlassToast(context, '${location.name} deleted. Reset to current location.');
    } else {
      showGlassToast(context, '${location.name} deleted');
    }
  }

  /// Robust coordinate comparison to handle floating point precision issues.
  bool _isSameLocation(GeoLocation active, UserLocation saved) {
    const double epsilon = 0.0001; // Approx 11 meters
    return (active.latitude - saved.latitude).abs() < epsilon &&
           (active.longitude - saved.longitude).abs() < epsilon;
  }

  BoxDecoration _buildBottomSheetDecoration() {
    return const BoxDecoration(
      color: Color(0xFF0A0A0B),
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    );
  }

  Widget _buildDragHandle() {
    return Container(
      alignment: Alignment.center,
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
