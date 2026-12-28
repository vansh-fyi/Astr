// The map control of an event row (Phase 19 plan 18; CONTEXT D-15, D-16; owner answers OPEN-4b, OPEN-6, OQ-8).
//
// An event's map target is its first target when that target is a Solar System body: a conjunction opens its
// first-named object, a fixed direction (a meteor shower radiant) has no target and so no control until the
// Map can hold one. Whether the Map can show the object is `skyMapHolds`, the Map's own rule, never a list of
// event types written here. The Map opens through the existing `/sky-map?find=<name>` route, which carries only
// a name, so it opens at its live or previewed time, not at the event's time (OQ-8, accepted and documented in
// docs/runtime-contracts.md); Sky Map behaviour is not changed.
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/domain/entities/celestial_type.dart';
import '../../../sky_map/sky_search.dart' show skyMapHolds;
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_target.dart';

/// The longest name the `/sky-map` route accepts in `find`; a longer one is ignored there, so an object whose
/// name is longer gets no control rather than a link that would do nothing.
const int kEventMapNameLimit = 80;

/// The one object the Map should open for an event.
@immutable
final class EventMapTarget {
  const EventMapTarget(this.object);

  final CelestialObject object;

  /// The name the Map resolves by exact match.
  String get name => object.name;

  /// Where the control goes: the existing route, the name encoded by `Uri` and nothing else added.
  String get location => Uri(path: '/sky-map', queryParameters: <String, String>{'find': name}).toString();

  /// The words when the Map cannot hold the object (OPEN-6: the app's own name for the map).
  String get unsupportedMessage => '${object.type.displayName} are not supported by Sky Map';

  @override
  bool operator ==(Object other) => other is EventMapTarget && other.object == object;

  @override
  int get hashCode => object.hashCode;
}

/// The Solar System body as the catalogue object the Map's own rule reads. Only the name and type decide
/// `skyMapHolds` (a body is held by its name); the Sun is a star and the Moon a satellite, as the catalogue has them.
CelestialObject _objectOfBody(CelestialBody body) => CelestialObject(
      id: body.name,
      name: body.displayName,
      type: switch (body) {
        CelestialBody.sun => CelestialType.star,
        CelestialBody.moon => CelestialType.satellite,
        _ => CelestialType.planet,
      },
      iconPath: '',
      ephemerisId: body.index,
    );

/// The target for [object], or null when its name cannot travel in the route (empty or over
/// [kEventMapNameLimit] characters after trimming).
EventMapTarget? eventMapTargetOf(CelestialObject object) {
  final String name = object.name.trim();
  if (name.isEmpty || name.length > kEventMapNameLimit || name != object.name) return null;
  return EventMapTarget(object);
}

/// The one object [event] opens on the Map, or null for an event with no associated object (no control is
/// drawn). The first target decides: a body is an object, a fixed direction is not.
EventMapTarget? eventMapTarget(CelestialEvent event) {
  if (event.targets.isEmpty) return null;
  return switch (event.targets.first) {
    BodyEventTarget(:final CelestialBody body) => eventMapTargetOf(_objectOfBody(body)),
    FixedEventTarget() => null,
  };
}

/// Opens [target] on the Sky Map where the Map holds it, and otherwise says so in one toast and goes nowhere.
void openMapTarget(BuildContext context, EventMapTarget target) {
  if (skyMapHolds(target.object)) {
    context.push<void>(target.location);
  } else {
    showAstrToast(context, target.unsupportedMessage);
  }
}

/// The map control's action for [event]: [openMapTarget] on its target. Does nothing for an event with none.
void openEventOnMap(BuildContext context, CelestialEvent event) {
  final EventMapTarget? target = eventMapTarget(event);
  if (target != null) openMapTarget(context, target);
}
