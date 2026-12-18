import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/artifacts/catalogue_release_reader.dart';

/// Resolves the directory installed catalogue releases live under.
///
/// Production uses the platform application-support directory, separate from
/// the bundled engine database and from every Hive box (D-06). A test overrides
/// this with a temporary directory; nothing else is overridden.
final Provider<Future<Directory> Function()> catalogueRootResolverProvider = Provider<Future<Directory> Function()>(
  (Ref ref) => getApplicationSupportDirectory,
);

/// The installed-release service: install a release the caller names, and read
/// the active one. It never downloads at startup; an install only runs when a
/// caller passes an explicit byte source.
final Provider<InstalledCatalogue> installedCatalogueProvider = Provider<InstalledCatalogue>((Ref ref) {
  return InstalledCatalogue(rootResolver: ref.watch(catalogueRootResolverProvider));
});
