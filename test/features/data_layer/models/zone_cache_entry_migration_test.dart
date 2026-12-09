import 'dart:io';
import 'package:astr/features/data_layer/models/zone_cache_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test('the current adapter opens a cache written by the shipped adapter',
      () async {
    final Directory directory =
        await Directory.systemTemp.createTemp('astr-zone-migration-');
    addTearDown(() async {
      await Hive.close();
      await directory.delete(recursive: true);
    });
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(ZoneCacheEntryAdapter());
    }
    await File('test/fixtures/zone_cache/legacy_zone_cache.hive')
        .copy('${directory.path}/zonecache.hive');
    final Box<ZoneCacheEntry> box =
        await Hive.openBox<ZoneCacheEntry>('zoneCache');
    final ZoneCacheEntry measured =
        box.get('zone_explicit_v1_88194e6855fffff')!;
    final ZoneCacheEntry dark = box.get('zone_explicit_v1_88194e6851fffff')!;
    expect(measured.h3Index, '88194e6855fffff');
    expect(measured.astrZone, 7);
    expect(measured.radiance, 52.25);
    expect(measured.sqm, 18.75);
    expect(measured.fetchedAt, DateTime.utc(2024, 6, 8));
    expect(dark.radiance, 0);
    expect(dark.sqm, 22);
    for (final ZoneCacheEntry entry in <ZoneCacheEntry>[measured, dark]) {
      expect(entry.release, isNull);
      expect(entry.schemaVersion, isNull);
      expect(entry.modelVersion, isNull);
      expect(entry.r, isNull);
      expect(entry.implicit, isNull);
    }
    await box.put(
        'versioned',
        ZoneCacheEntry(
          h3Index: dark.h3Index,
          astrZone: 1,
          radiance: null,
          sqm: null,
          fetchedAt: DateTime.utc(2025),
          release: 'test-release',
          schemaVersion: 2,
          modelVersion: 'astr-zone-calibrated-10-1',
          r: null,
          implicit: true,
        ));
    await box.close();
    final Box<ZoneCacheEntry> reopened =
        await Hive.openBox<ZoneCacheEntry>('zoneCache');
    expect(reopened.get('versioned')?.release, 'test-release');
    expect(reopened.get('versioned')?.schemaVersion, 2);
    expect(
        reopened.get('versioned')?.modelVersion, 'astr-zone-calibrated-10-1');
    expect(reopened.get('versioned')?.implicit, true);
    expect(reopened.get('versioned')?.radiance, isNull);
  });
}
