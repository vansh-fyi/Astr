import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/src/either.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/error/failure.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/repositories/i_geocoding_repository.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../context/presentation/providers/geocoding_provider.dart';
import '../../domain/entities/user_location.dart';
import '../providers/user_locations_provider.dart';

class AddLocationScreen extends ConsumerStatefulWidget {
  const AddLocationScreen({
    super.key,
    this.locationToEdit,
  });

  /// Location to edit, or null if adding a new location.
  final UserLocation? locationToEdit;

  @override
  ConsumerState<AddLocationScreen> createState() => _AddLocationScreenState();
}

class _AddLocationScreenState extends ConsumerState<AddLocationScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lngController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  List<dynamic> _searchResults = <dynamic>[];
  bool _isSearching = false;
  Timer? _debounce;
  bool _showManualEntry = false;
  bool _isNorth = true;
  bool _isEast = true;

  @override
  void initState() {
    super.initState();
    if (widget.locationToEdit != null) {
      final UserLocation loc = widget.locationToEdit!;
      _nameController.text = loc.name;
      _latController.text = loc.latitude.abs().toString();
      _lngController.text = loc.longitude.abs().toString();
      _isNorth = loc.latitude >= 0;
      _isEast = loc.longitude >= 0;
      _showManualEntry = true;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _nameController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (query.isNotEmpty) {
        _searchOSM(query);
      } else {
        setState(() {
          _searchResults = <dynamic>[];
        });
      }
    });
  }

  Future<void> _searchOSM(String query) async {
    setState(() {
      _isSearching = true;
    });

    try {
      final IGeocodingRepository repository =
          ref.read(geocodingRepositoryProvider);
      final Either<Failure, List<GeoLocation>> result =
          await repository.searchLocations(query);

      if (!mounted) return;
      result.fold(
        (Failure failure) {
          debugPrint('Error searching locations: ${failure.message}');
          setState(() {
            _searchResults = <dynamic>[];
          });
        },
        (List<GeoLocation> locations) {
          setState(() {
            _searchResults = locations
                .map((GeoLocation loc) => <String, Object?>{
                      'display_name': loc.name,
                      'lat': loc.latitude.toString(),
                      'lon': loc.longitude.toString(),
                      'address': <dynamic,
                          dynamic>{}, // Open-Meteo doesn't return detailed address structure like OSM
                    })
                .toList();
          });
        },
      );
    } catch (e) {
      debugPrint('Error searching locations: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  void _selectLocation(Map<String, dynamic> location) {
    final double lat = double.parse(location['lat'] as String);
    final double lng = double.parse(location['lon'] as String);

    _isNorth = lat >= 0;
    _isEast = lng >= 0;

    _latController.text = lat.abs().toString();
    _lngController.text = lng.abs().toString();

    // Try to get a good name
    final String name = location['display_name'] as String;
    // Open-Meteo returns a clean name already, so we can use it directly or split if needed.
    // The previous logic was specific to OSM Nominatim's structure.

    _nameController.text = name;

    setState(() {
      _showManualEntry = true;
      _searchResults = <dynamic>[]; // Clear results
    });
  }

  Future<void> _saveLocation() async {
    if (_nameController.text.isEmpty ||
        _latController.text.isEmpty ||
        _lngController.text.isEmpty) {
      showAstrToast(context, 'Please fill in all fields',
          kind: AstrToastKind.error);
      return;
    }

    try {
      double lat = double.parse(_latController.text);
      double lng = double.parse(_lngController.text);

      if (!_isNorth) lat = -lat;
      if (!_isEast) lng = -lng;

      // Validate coordinate ranges
      if (lat < -90 || lat > 90) {
        showAstrToast(context, 'Latitude must be between -90 and 90',
            kind: AstrToastKind.error);
        return;
      }
      if (lng < -180 || lng > 180) {
        showAstrToast(context, 'Longitude must be between -180 and 180',
            kind: AstrToastKind.error);
        return;
      }

      // Check for duplicates (exclude current location if editing)
      final List<UserLocation> currentLocations =
          ref.read(userLocationsNotifierProvider).value ?? <UserLocation>[];

      // When editing, only check if we're trying to use another location's exact coordinates
      if (widget.locationToEdit != null) {
        final bool isDuplicate = currentLocations.any((UserLocation loc) {
          // Skip the location being edited
          if (loc.id == widget.locationToEdit!.id) return false;
          // Check if coordinates exactly match another location
          return loc.latitude == lat && loc.longitude == lng;
        });

        if (isDuplicate) {
          showAstrToast(context,
              'Another location already exists at these exact coordinates',
              kind: AstrToastKind.error);
          return;
        }
      } else {
        // When adding new location, check for exact coordinate match
        final bool isDuplicate = currentLocations.any((UserLocation loc) {
          return loc.latitude == lat && loc.longitude == lng;
        });

        if (isDuplicate) {
          showAstrToast(context, 'This location is already saved',
              kind: AstrToastKind.error);
          return;
        }
      }

      if (widget.locationToEdit != null) {
        // Update existing location (rename)
        final UserLocation updated = widget.locationToEdit!.copyWith(
          name: _nameController.text,
          latitude: lat,
          longitude: lng,
        );
        await ref
            .read(userLocationsNotifierProvider.notifier)
            .updateLocation(updated);
        if (mounted) {
          context.pop();
          showAstrToast(context, 'Location updated');
        }
      } else {
        // Add new location (H3 auto-resolved by provider)
        await ref.read(userLocationsNotifierProvider.notifier).addLocation(
              name: _nameController.text,
              latitude: lat,
              longitude: lng,
            );
        if (!ref.read(astrContextProvider).hasValue) {
          await ref.read(astrContextProvider.notifier).updateLocation(
              GeoLocation(
                  latitude: lat, longitude: lng, name: _nameController.text));
        }
        if (mounted) {
          context.pop();
          showAstrToast(context, 'Location added successfully');
        }
      }
    } on Failure catch (e) {
      if (!mounted) return;
      showAstrToast(context, 'Error: ${e.message}', kind: AstrToastKind.error);
    } catch (e) {
      if (!mounted) return;
      showAstrToast(context, 'Invalid coordinates', kind: AstrToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) => AstrScreen(
      header: AstrScreenHeader(
          title:
              widget.locationToEdit == null ? 'Add Location' : 'Edit Location',
          onBack: () => context.pop(),
          backIcon: TablerIcons.chevronLeft),
      body: SingleChildScrollView(
          padding: AstrScreen.scrollPadding(context),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AstrSpace.f21,
              children: <Widget>[
                AstrGlassTextField(
                    label: 'Search',
                    hintText: 'Search city, town, or place...',
                    icon: TablerIcons.search,
                    controller: _searchController,
                    keyboardType: TextInputType.text,
                    onChanged: _onSearchChanged),
                if (_isSearching)
                  const AstrStatus(
                      kind: AstrStatusKind.loading, title: 'Searching'),
                if (_searchResults.isNotEmpty)
                  Column(
                      spacing: AstrSpace.f8,
                      children: _searchResults
                          .cast<Map<String, dynamic>>()
                          .map((Map<String, dynamic> result) {
                        final String name =
                            result['display_name'] as String? ?? '';
                        return AstrListRow(
                            title: name.split(',').first,
                            subtitle: name,
                            onPressed: () => _selectLocation(result));
                      }).toList()),
                if (!_showManualEntry && _searchResults.isEmpty)
                  AstrGlassButton(
                      label: 'Enter coordinates manually',
                      icon: TablerIcons.pencil,
                      variant: AstrButtonVariant.outline,
                      onPressed: () => setState(() => _showManualEntry = true)),
                if (_showManualEntry) ...<Widget>[
                  const AstrSectionHeader('MANUAL ENTRY'),
                  Column(spacing: AstrSpace.f8, children: <Widget>[
                    AstrGlassTextField(
                        label: 'Name',
                        hintText: 'Location Name (e.g. Home, Park)',
                        controller: _nameController),
                    Row(
                        spacing: AstrSpace.f8,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Expanded(
                              child: AstrGlassTextField(
                                  label: 'Latitude',
                                  controller: _latController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true))),
                          AstrChoiceGroup<bool>(
                              choices: const <AstrChoice<bool>>[
                                AstrChoice(value: true, label: 'N'),
                                AstrChoice(value: false, label: 'S')
                              ],
                              selected: _isNorth,
                              onSelected: (bool value) =>
                                  setState(() => _isNorth = value))
                        ]),
                    Row(
                        spacing: AstrSpace.f8,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Expanded(
                              child: AstrGlassTextField(
                                  label: 'Longitude',
                                  controller: _lngController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true))),
                          AstrChoiceGroup<bool>(
                              choices: const <AstrChoice<bool>>[
                                AstrChoice(value: true, label: 'E'),
                                AstrChoice(value: false, label: 'W')
                              ],
                              selected: _isEast,
                              onSelected: (bool value) =>
                                  setState(() => _isEast = value))
                        ]),
                  ]),
                  AstrGlassButton(
                      label: widget.locationToEdit == null
                          ? 'Save Location'
                          : 'Update Location',
                      onPressed: _saveLocation),
                ],
              ])));
}
