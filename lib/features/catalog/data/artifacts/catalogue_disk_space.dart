import 'dart:io';

/// What the platform said about free space on the volume a directory lives on.
sealed class CatalogueFreeSpace {
  const CatalogueFreeSpace();
}

/// The platform reported [bytes] available to this app on that volume.
final class CatalogueFreeSpaceKnown extends CatalogueFreeSpace {
  const CatalogueFreeSpaceKnown(this.bytes);

  final int bytes;
}

/// Free space could not be read (no native plugin on this platform, or the call
/// failed). An install treats this as a typed refusal: it never guesses that
/// there is room. The active release and the bundled catalogue stay readable.
final class CatalogueFreeSpaceUnknown extends CatalogueFreeSpace {
  const CatalogueFreeSpaceUnknown(this.reason);

  final String reason;
}

/// Reads free bytes on the volume that holds [directory] (D-08). The production
/// implementation is a MethodChannel to Android `StatFs` and iOS volume
/// capacity; it lives with the providers so this file stays plain Dart.
abstract interface class CatalogueDiskSpace {
  Future<CatalogueFreeSpace> freeBytes(Directory directory);
}

/// A fixed answer, for hosts that know their own volume and for tests.
final class FixedCatalogueDiskSpace implements CatalogueDiskSpace {
  const FixedCatalogueDiskSpace(this.bytes);

  final int bytes;

  @override
  Future<CatalogueFreeSpace> freeBytes(Directory directory) async => CatalogueFreeSpaceKnown(bytes);
}

/// Always unknown: the safe default when no platform reader is wired.
final class UnknownCatalogueDiskSpace implements CatalogueDiskSpace {
  const UnknownCatalogueDiskSpace([this.reason = 'no free-space reader is available on this platform']);

  final String reason;

  @override
  Future<CatalogueFreeSpace> freeBytes(Directory directory) async => CatalogueFreeSpaceUnknown(reason);
}

/// How much room an install must find before it writes a byte (D-08).
///
/// Every number is an unmeasured proposal, not a device-qualified budget
/// (docs/catalogue-pack-format.md, "Storage and low disk"). The need is the
/// bytes still to be written for the candidate, plus a bounded streaming
/// workspace, plus a margin; the active release stays on disk untouched, so
/// the transient footprint is about the old release plus the new one.
abstract final class CatalogueSpaceBudget {
  /// Room reserved for the file being streamed and the pointer temp file.
  static const int streamWorkspaceBytes = 4 * 1024 * 1024;

  /// The smallest margin left free after the install.
  static const int marginFloorBytes = 8 * 1024 * 1024;

  /// The margin as a share of the candidate, in percent, when that exceeds the floor.
  static const int marginPercent = 10;

  /// Bytes an install must find free when [remainingBytes] are still to be written.
  static int required(int remainingBytes) {
    final int margin = remainingBytes * marginPercent ~/ 100;
    return remainingBytes + streamWorkspaceBytes + (margin > marginFloorBytes ? margin : marginFloorBytes);
  }
}
