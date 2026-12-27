import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_list.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_time.dart';
import '../astronomy/domain/entities/celestial_body.dart';
import '../catalog/data/repositories/catalog_repository_impl.dart'
    show kIssName, kIssNoradNumber, kIssObjectId;
import '../catalog/domain/entities/celestial_object.dart';
import '../catalog/domain/entities/celestial_type.dart';
import 'sky_catalogue.dart';
import 'sky_geometry.dart';

/// What closing the Map's search sheet can return: a pick on the map, or the person's choice to carry
/// the typed text to the full catalogue. Distinct types, so nothing the Map remembers, selects or points at
/// can follow from the hand-over (D-01).
sealed class SkySearchOutcome {}

/// The person chose `Search the full catalogue`: Objects opens with [text], exactly as typed.
final class SkySearchCatalogue implements SkySearchOutcome {
  const SkySearchCatalogue(this.text);

  final String text;
}

class SkySearchTarget implements SkySearchOutcome {
  const SkySearchTarget({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.icon,
    this.alias = '',
    this.body,
    this.star,
    this.pattern,
    this.direction,
  });

  final String id;
  final String name;
  final String subtitle;
  final IconData icon;
  final String alias;
  final CelestialBody? body;
  final SkyStar? star;
  final SkyPattern? pattern;
  final SkyVector? direction;
}

/// Whether the Sky Map can show [object], by the same rules its search index is built on: a body of the Solar System
/// (the Sun, the Moon, the planets, Pluto), a galaxy, nebula or cluster with a stored direction, a constellation, or
/// a named star. Every other satellite is not on the Map (only the station is, by its own route), so an Objects page
/// offers "Show on Sky Map" only where this is true.
bool skyMapHolds(CelestialObject object) {
  final String name = object.name.toLowerCase();
  if (CelestialBody.values.any((CelestialBody body) => body.name == name)) return true;
  return switch (object.type) {
    CelestialType.galaxy || CelestialType.nebula || CelestialType.cluster =>
      (object.ra?.isFinite ?? false) && (object.dec?.isFinite ?? false),
    CelestialType.constellation || CelestialType.star => true,
    CelestialType.planet || CelestialType.satellite => false,
  };
}

class SkySearchIndex {
  SkySearchIndex(SkyCatalogue catalogue,
      {List<CelestialObject> deepSky = const <CelestialObject>[]})
      : _targets = <String, SkySearchTarget>{
          kIssObjectId: const SkySearchTarget(
            id: kIssObjectId,
            name: kIssName,
            subtitle: 'ISS · NORAD $kIssNoradNumber',
            alias: 'ISS',
            icon: TablerIcons.satellite,
          ),
          for (final CelestialBody body in CelestialBody.values)
            body.name: SkySearchTarget(
              id: body.name,
              name: body.displayName,
              subtitle: switch (body) {
                CelestialBody.sun => 'Star',
                CelestialBody.moon => 'Natural satellite',
                CelestialBody.pluto => 'Dwarf planet',
                _ => 'Planet',
              },
              icon: switch (body) {
                CelestialBody.sun => TablerIcons.sun,
                CelestialBody.moon => TablerIcons.moon,
                _ => TablerIcons.planet,
              },
              body: body,
            ),
          for (final CelestialObject object in deepSky)
            if (_deepSkyTarget(object) case final SkySearchTarget target)
              target.id: target,
          for (final SkyPattern pattern in catalogue.patterns.values)
            if (patternDirection(catalogue, pattern)
                case final SkyVector center)
              pattern.code: SkySearchTarget(
                id: pattern.code,
                name: pattern.name,
                subtitle: 'Constellation',
                icon: TablerIcons.hierarchy,
                alias: pattern.code,
                pattern: pattern,
                direction: center,
              ),
          for (final SkyStar star in catalogue.bright.values)
            star.designation: SkySearchTarget(
              id: star.designation,
              name: catalogue.nameOf(star) ?? star.designation,
              subtitle:
                  catalogue.nameOf(star) == null ? 'Star' : star.designation,
              icon: TablerIcons.star,
              alias: star.designation,
              star: star,
              direction: star.direction,
            ),
        };

  static const String _recentsKey = 'sky_map_recent_targets';
  static const int recentLimit = 10;
  final Map<String, SkySearchTarget> _targets;
  static final RegExp _separators = RegExp(r'[\s-]+');
  List<String>? _memoryRecents;
  late final List<({SkySearchTarget target, String name, String alias})> _keys =
      _targets.values
          .map((SkySearchTarget target) => (
                target: target,
                name: _normalize(target.name),
                alias: _normalize(target.alias),
              ))
          .toList(growable: false);

  static SkySearchTarget? _deepSkyTarget(CelestialObject object) {
    final double? ra = object.ra;
    final double? dec = object.dec;
    final IconData? icon = switch (object.type) {
      CelestialType.galaxy => TablerIcons.planet,
      CelestialType.nebula => TablerIcons.cloud,
      CelestialType.cluster => TablerIcons.sparkles,
      _ => null,
    };
    if (ra == null ||
        dec == null ||
        !ra.isFinite ||
        !dec.isFinite ||
        icon == null) {
      return null;
    }
    return SkySearchTarget(
      id: object.id,
      name: object.name,
      subtitle: object.type.singularName,
      icon: icon,
      alias: object.id,
      direction: SkyVector.radec(ra * degrees, dec * degrees),
    );
  }

  static SkyVector? patternDirection(
      SkyCatalogue catalogue, SkyPattern pattern) {
    SkyVector sum = const SkyVector(0, 0, 0);
    final Set<int> stars = pattern.lines
        .expand(
          (List<dynamic> line) => line.whereType<int>(),
        )
        .toSet();
    for (final int id in stars) {
      if (catalogue.bright[id] case final SkyStar star) {
        sum = sum + star.direction;
      }
    }
    return sum.dot(sum) == 0 ? null : sum.normalized;
  }

  static String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(_separators, '');

  List<SkySearchTarget> search(String query) {
    final String key = _normalize(query);
    if (query.trim().isEmpty) return recents;
    if (key.isEmpty) return <SkySearchTarget>[];
    final List<SkySearchTarget> exact = <SkySearchTarget>[];
    final List<SkySearchTarget> prefix = <SkySearchTarget>[];
    final List<SkySearchTarget> other = <SkySearchTarget>[];
    for (final (
          target: SkySearchTarget target,
          name: String name,
          alias: String alias
        ) in _keys) {
      if (name == key ||
          alias == key ||
          (target.id == kIssObjectId &&
              (key == kIssNoradNumber || key == 'norad$kIssNoradNumber'))) {
        exact.add(target);
      } else if (name.startsWith(key) || alias.startsWith(key)) {
        prefix.add(target);
      } else if (name.contains(key)) {
        other.add(target);
      }
    }
    return <SkySearchTarget>[...exact, ...prefix, ...other].take(30).toList();
  }

  Box<String>? get _prefs =>
      Hive.isBoxOpen('prefs') ? Hive.box<String>('prefs') : null;

  List<SkySearchTarget> get recents => _recentIds
      .map(
        (String id) => _targets[id],
      )
      .whereType<SkySearchTarget>()
      .take(recentLimit)
      .toList();

  List<String> get _recentIds {
    if (_memoryRecents case final List<String> ids) return ids;
    final String? saved = _prefs?.get(_recentsKey);
    if (saved != null) {
      try {
        final Object? value = jsonDecode(saved);
        if (value is List<dynamic>) {
          return value.whereType<String>().toSet().toList();
        }
      } on FormatException {
        return <String>[];
      }
    }
    return <String>[];
  }

  Future<void> remember(SkySearchTarget target) async {
    final List<String> ids = <String>[
      target.id,
      ..._recentIds.where(
        (String id) => id != target.id && _targets.containsKey(id),
      ),
    ].take(recentLimit).toList();
    _memoryRecents = ids;
    await _prefs?.put(_recentsKey, jsonEncode(ids));
  }
}

class SkySearchSheet extends StatefulWidget {
  const SkySearchSheet({super.key, required this.index});

  final SkySearchIndex index;

  @override
  State<SkySearchSheet> createState() => _SkySearchSheetState();
}

class _SkySearchSheetState extends State<SkySearchSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final bool empty = _query.trim().isEmpty;
    final List<SkySearchTarget> results = widget.index.search(_query);
    return AnimatedPadding(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AstrTime.f34,
      curve: AstrCurves.orbitOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AstrSheet(
        title: 'Search the sky',
        onClose: () => Navigator.of(context).pop(),
        closeIcon: TablerIcons.x,
        children: <Widget>[
          AstrGlassTextField(
            label: 'Search celestial objects',
            hintText: 'Name or catalogue ID',
            icon: TablerIcons.search,
            clearable: true,
            clearIcon: TablerIcons.x,
            onChanged: (String text) => setState(() => _query = text),
          ),
          if (empty) Text('Recents', style: AstrText.heading),
          if (results.isEmpty)
            Text(empty ? 'No recent searches' : 'No matching objects',
                style: AstrText.labelMd),
          for (final SkySearchTarget result in results)
            AstrListRow(
              icon: result.icon,
              title: result.name,
              subtitle: result.subtitle,
              trailingIcon: TablerIcons.currentLocation,
              onPressed: () => Navigator.of(context).pop(result),
            ),
          // The Map searches its own sky only. The full catalogue is one explicit row, shown for any
          // text, whether or not the Map found something.
          if (!empty)
            AstrListRow(
              icon: TablerIcons.search,
              title: 'Search the full catalogue',
              subtitle: 'Opens Objects with "$_query"',
              subtitleMaxLines: null,
              trailingIcon: TablerIcons.chevronRight,
              onPressed: () =>
                  Navigator.of(context).pop(SkySearchCatalogue(_query)),
            ),
        ],
      ),
    );
  }
}
