import 'package:flutter/services.dart';

import 'spk_type2.dart';

/// The planetary kernel bundled with the app: unmodified JPL DE442s
/// (docs/astronomy-replacement.md). Fetched by
/// scripts/ephemeris/fetch_app_kernel.sh and checked against its pinned hash.
abstract final class BundledKernel {
  static const String asset = 'assets/ephemeris/de442s.bsp';
  static const String sha256 = '54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c';
  static const int bytes = 32701440;

  /// Reads the asset in place: asset bytes are immutable, so the reader does
  /// not copy them.
  static Future<SpkType2> load(AssetBundle bundle) async => SpkType2.view(await bundle.load(asset));
}
