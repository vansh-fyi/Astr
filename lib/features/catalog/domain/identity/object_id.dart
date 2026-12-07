import 'dart:math';

import 'package:equatable/equatable.dart';

/// Where an [ObjectId] was minted.
///
/// The scope is the top bit of the 63-bit identity, so it is readable from the
/// first character of the text without decoding anything.
enum ObjectIdScope {
  /// Minted by the hosted catalogue; first character `0` to `3`.
  hosted,

  /// Minted on the device for an object the hosted catalogue does not know;
  /// first character `4` to `7`.
  device,
}

/// The identity of one catalogue object.
///
/// Opaque by design (D-08): it is never derived from a source key such as a
/// Gaia or NGC identifier, so a source upgrade, rename or merge cannot change
/// it. The text is 13 canonical Crockford Base32 characters, 62 random bits
/// plus one scope bit.
///
/// There is deliberately no integer form. A 63-bit value does not survive a
/// JavaScript number or a web build, so the text is the only representation.
/// Always create one through [ObjectId.tryParse] or [ObjectId.parse]; a bare number, a source
/// identifier or a legacy slug is never turned into an identity.
final class ObjectId extends Equatable {
  const ObjectId._(this.value);

  /// Like [tryParse], but throws a [FormatException] for invalid text.
  ///
  /// The message does not echo the full input.
  factory ObjectId.parse(String text) {
    final ObjectId? parsed = tryParse(text);
    if (parsed == null) {
      throw const FormatException('Not a canonical ObjectId (expected $length Crockford Base32 characters, first 0-7)');
    }
    return parsed;
  }

  /// Number of characters in the canonical text.
  static const int length = 13;

  static const String _kAlphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Highest allowed index for the first character (its three low bits only).
  static const int _kFirstCharMaxIndex = 7;

  /// First character indexes below this are hosted, the rest device.
  static const int _kDeviceFirstIndex = 4;

  /// Parses canonical text, or returns null for anything else.
  ///
  /// Strict: exactly [length] characters, every one in the canonical
  /// uppercase alphabet, first character at most `7`. Lowercase text,
  /// whitespace, full-width digits and legacy slugs all return null.
  static ObjectId? tryParse(String? text) {
    if (text == null || text.length != length) return null;
    for (int i = 0; i < length; i++) {
      if (!_kAlphabet.contains(text[i])) return null;
      if (i == 0 && _kAlphabet.indexOf(text[0]) > _kFirstCharMaxIndex) return null;
    }
    return ObjectId._(text);
  }

  /// Mints a device scope ID for a live-only object the hosted catalogue does
  /// not know (D-08, two-scope model).
  ///
  /// The first character is `4` to `7` (the scope bit plus two random bits) and
  /// the other twelve characters are 5 random bits each, which gives 62 random
  /// bits. Every draw is a small integer below 32, so it is safe on the web.
  ///
  /// Production callers pass `Random.secure()`; a seeded [Random] is only for
  /// reproducible tests. Hosted IDs are never minted on a device: scope 0
  /// belongs to the ledger tool. When a device ID later enters a hosted pack, a
  /// device-local `MergedInto` redirect maps it to the hosted ID.
  // A static method, not a constructor, so call sites read as an action and the
  // only minting function stays greppable.
  // ignore: prefer_constructors_over_static_methods
  static ObjectId mintDevice(Random random) {
    final StringBuffer text = StringBuffer(_kAlphabet[_kDeviceFirstIndex + random.nextInt(_kFirstCharMaxIndex - _kDeviceFirstIndex + 1)]);
    for (int i = 1; i < length; i++) {
      text.write(_kAlphabet[random.nextInt(_kAlphabet.length)]);
    }
    return ObjectId._(text.toString());
  }

  /// The canonical 13 character text, exactly as parsed.
  final String value;

  /// Hosted for a first character `0` to `3`, device for `4` to `7`.
  ObjectIdScope get scope =>
      _kAlphabet.indexOf(value[0]) < _kDeviceFirstIndex ? ObjectIdScope.hosted : ObjectIdScope.device;

  @override
  String toString() => value;

  @override
  List<Object?> get props => <Object?>[value];
}
