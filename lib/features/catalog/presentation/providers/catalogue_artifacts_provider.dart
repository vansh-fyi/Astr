import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/artifacts/catalogue_disk_space.dart';
import '../../data/artifacts/catalogue_release_reader.dart';

/// Name of the native channel that reports free bytes on the app-support volume.
/// Android answers from `StatFs.availableBytes`, iOS from the volume's available
/// capacity for the same URL (`MainActivity.kt`, `AppDelegate.swift`).
const String kCatalogueStorageChannel = 'astr/catalogue_storage';

/// Reads free space through [kCatalogueStorageChannel]. A platform without the
/// plugin (desktop test host, web) or a failed call answers "unknown", never a
/// guessed number, and an install is then refused with a typed reason while the
/// active and bundled catalogue stay readable.
final class PlatformCatalogueDiskSpace implements CatalogueDiskSpace {
  const PlatformCatalogueDiskSpace({MethodChannel channel = const MethodChannel(kCatalogueStorageChannel)})
      : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<CatalogueFreeSpace> freeBytes(Directory directory) async {
    // The volume is the one the nearest existing ancestor lives on.
    Directory probe = directory;
    while (!probe.existsSync() && probe.parent.path != probe.path) {
      probe = probe.parent;
    }
    try {
      final Object? answer = await _channel.invokeMethod<Object>('freeBytes', <String, Object?>{'path': probe.path});
      if (answer is int && answer >= 0) return CatalogueFreeSpaceKnown(answer);
      return const CatalogueFreeSpaceUnknown('the platform returned no usable free-space value');
    } on MissingPluginException {
      return const CatalogueFreeSpaceUnknown('this platform has no free-space reader');
    } on PlatformException catch (e) {
      return CatalogueFreeSpaceUnknown('the platform could not read free space: ${e.code}');
    }
  }
}

/// Resolves the directory installed catalogue releases live under.
///
/// Production uses the platform application-support directory, separate from
/// the bundled engine database and from every Hive box (D-06). A test overrides
/// this with a temporary directory.
final Provider<Future<Directory> Function()> catalogueRootResolverProvider = Provider<Future<Directory> Function()>(
  (Ref ref) => getApplicationSupportDirectory,
);

/// Where the installer learns how much room the volume has (D-08). A test
/// overrides this with a fixed answer; nothing else about the install changes.
final Provider<CatalogueDiskSpace> catalogueDiskSpaceProvider =
    Provider<CatalogueDiskSpace>((Ref ref) => const PlatformCatalogueDiskSpace());

/// The installed-release service: install a release the caller names, and read
/// the active one. It never downloads at startup; an install only runs when a
/// caller passes an explicit byte source.
final Provider<InstalledCatalogue> installedCatalogueProvider = Provider<InstalledCatalogue>((Ref ref) {
  return InstalledCatalogue(
    rootResolver: ref.watch(catalogueRootResolverProvider),
    diskSpace: ref.watch(catalogueDiskSpaceProvider),
  );
});
