import 'package:equatable/equatable.dart';

/// What an object can be asked to do (D-12).
///
/// Identity is always present on a catalogue object and is therefore not a
/// value here. Each capability is declared on its own so an object that lacks
/// one, for example photometry, stays discoverable and says why
/// (docs/catalogue-spec.md section 9).
enum ObjectCapability {
  /// A direction or position can be computed for a chosen time and place.
  position,

  /// Rise, transit and set times can be computed.
  riseSet,

  /// An orbit solution is held, so the position can be propagated.
  orbit,

  /// A brightness estimate exists.
  photometry,

  /// A window in which the object is observable can be named.
  observingWindow,
}

/// Why a capability is absent. Required whenever a capability is unsupported,
/// so a missing capability is never an implicit "false" (D-12, T-12-20).
enum CapabilityAbsenceReason {
  /// No ephemeris or propagator exists for this object.
  noEphemeris,

  /// The source holds no usable position.
  noPosition,

  /// The source holds no brightness value.
  noPhotometry,

  /// The source holds no orbit solution.
  noOrbitSolution,

  /// A model could be written for this object but has not been yet.
  notModelledYet,

  /// This object family has no such capability (for example a galaxy has no orbit).
  familyUnsupported,

  /// The source release does not carry the field the capability needs.
  sourceLacksField,
}

/// The limits inside which a supported capability holds.
///
/// Every field is optional because different families state different limits.
/// The adapter that declares a capability supported records at least one of
/// a validity interval, a frame, an epoch or an explicit [note] such as
/// "centre point only"; a bare [ValidityLimit] with nothing set says nothing
/// and should not be published.
final class ValidityLimit extends Equatable {
  const ValidityLimit({this.validFrom, this.validUntil, this.frame, this.epoch, this.note});

  /// Start of the interval (UTC) in which the capability is valid, if bounded.
  final DateTime? validFrom;

  /// End of the interval (UTC) in which the capability is valid, if bounded.
  final DateTime? validUntil;

  /// Coordinate frame the capability is stated in, such as `ICRS`.
  final String? frame;

  /// Reference epoch of the stated values, such as `J2000`.
  final String? epoch;

  /// A plain-language limit, such as `centre point only`.
  final String? note;

  /// True when nothing is recorded, which a supported capability should avoid.
  bool get isEmpty => validFrom == null && validUntil == null && frame == null && epoch == null && note == null;

  @override
  List<Object?> get props => <Object?>[validFrom, validUntil, frame, epoch, note];
}

/// The state of one capability: supported inside a limit, or unsupported with
/// a reason. Switch over it without a default arm so a new variant is a
/// compile error.
sealed class CapabilityStatus extends Equatable {
  const CapabilityStatus();
}

/// The capability works, inside [validity].
final class CapabilitySupported extends CapabilityStatus {
  const CapabilitySupported(this.validity);

  final ValidityLimit validity;

  @override
  List<Object?> get props => <Object?>[validity];
}

/// The capability is absent, for the stated [reason].
final class CapabilityUnsupported extends CapabilityStatus {
  const CapabilityUnsupported({required this.reason, this.detail});

  final CapabilityAbsenceReason reason;

  /// Optional plain-language elaboration of [reason].
  final String? detail;

  @override
  List<Object?> get props => <Object?>[reason, detail];
}

/// The five capabilities of one object, every one stated (D-12).
///
/// A missing capability is a construction error and never an implicit false.
/// The check is an explicit throw rather than an `assert`, so it still holds
/// in a release build where asserts are stripped. An [AssertionError] is
/// thrown to match the way a debug build reports the same fault.
final class ObjectCapabilities extends Equatable {
  factory ObjectCapabilities(Map<ObjectCapability, CapabilityStatus> statuses) {
    final List<ObjectCapability> missing = <ObjectCapability>[
      for (final ObjectCapability capability in ObjectCapability.values)
        if (!statuses.containsKey(capability)) capability,
    ];
    if (missing.isNotEmpty) {
      throw AssertionError('ObjectCapabilities is missing ${missing.map((ObjectCapability c) => c.name).join(', ')}');
    }
    return ObjectCapabilities._(<ObjectCapability, CapabilityStatus>{
      for (final ObjectCapability capability in ObjectCapability.values) capability: statuses[capability]!,
    });
  }

  const ObjectCapabilities._(this._statuses);

  final Map<ObjectCapability, CapabilityStatus> _statuses;

  /// The status of [capability]; never null because all five are required.
  CapabilityStatus statusOf(ObjectCapability capability) => _statuses[capability]!;

  @override
  List<Object?> get props => <Object?>[for (final ObjectCapability c in ObjectCapability.values) _statuses[c]];
}
