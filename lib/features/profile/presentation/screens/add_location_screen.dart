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

/// What the last search ended with. A failed search is never worded as a search
/// that found nothing (GAP2-3.6).
enum _SearchOutcome { none, noMatch, failed }

class _AddLocationScreenState extends ConsumerState<AddLocationScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lngController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  List<dynamic> _searchResults = <dynamic>[];
  bool _isSearching = false;
  _SearchOutcome _outcome = _SearchOutcome.none;

  /// Raised by every new search and every clearing of the field, so a late
  /// answer of an older search changes nothing.
  int _generation = 0;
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
    if (query.isEmpty) {
      // Clearing the field clears results, outcome and the running search at
      // once; an answer that arrives afterwards changes nothing.
      _generation++;
      setState(() {
        _searchResults = <dynamic>[];
        _outcome = _SearchOutcome.none;
        _isSearching = false;
      });
      return;
    }
    if (_outcome != _SearchOutcome.none) {
      setState(() => _outcome = _SearchOutcome.none);
    }
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _searchOSM(query);
    });
  }

  Future<void> _searchOSM(String query) async {
    final int generation = ++_generation;
    setState(() {
      _isSearching = true;
      _outcome = _SearchOutcome.none;
    });

    try {
      final IGeocodingRepository repository =
          ref.read(geocodingRepositoryProvider);
      final Either<Failure, List<GeoLocation>> result =
          await repository.searchLocations(query);

      if (!mounted || generation != _generation) return;
      result.fold(
        (Failure failure) {
          debugPrint('Error searching locations: ${failure.message}');
          setState(() {
            _searchResults = <dynamic>[];
            _outcome = _SearchOutcome.failed;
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
            _outcome = locations.isEmpty
                ? _SearchOutcome.noMatch
                : _SearchOutcome.none;
          });
        },
      );
    } catch (e) {
      debugPrint('Error searching locations: $e');
      if (!mounted || generation != _generation) return;
      setState(() {
        _searchResults = <dynamic>[];
        _outcome = _SearchOutcome.failed;
      });
    } finally {
      if (mounted && generation == _generation) {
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

    // A search still out must not draw a status or results behind the choice.
    _generation++;
    setState(() {
      _showManualEntry = true;
      _searchResults = <dynamic>[]; // Clear results
      _outcome = _SearchOutcome.none;
      _isSearching = false;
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
      // valueOrNull, not value: a failed read must not stop a save.
      final List<UserLocation> currentLocations =
          ref.read(userLocationsNotifierProvider).valueOrNull ??
              <UserLocation>[];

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
                if (_outcome == _SearchOutcome.noMatch)
                  const AstrStatus(
                      kind: AstrStatusKind.empty, title: 'No results found'),
                if (_outcome == _SearchOutcome.failed)
                  const AstrStatus(
                      kind: AstrStatusKind.unavailable,
                      title: "Couldn't search right now"),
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
