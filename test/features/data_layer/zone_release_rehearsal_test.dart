import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/data_layer/models/zone_cache_entry.dart';
import 'package:astr/features/data_layer/models/zone_data.dart';
import 'package:astr/features/data_layer/models/zone_release.dart';
import 'package:astr/features/data_layer/models/zone_unavailable.dart';
import 'package:astr/features/data_layer/repositories/cached_zone_repository.dart';
import 'package:astr/features/data_layer/services/remote_zone_service.dart';
import 'package:astr/features/profile/data/datasources/location_database_service.dart';
import 'package:astr/features/profile/domain/entities/saved_location.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Remote extends Mock implements RemoteZoneService {}

class _ZoneBox extends Fake implements Box<ZoneCacheEntry> {
  _ZoneBox(this.inner);
  final Box<ZoneCacheEntry> inner;
  bool storageFull = false;
  String? failDelete;

  @override
  Iterable<dynamic> get keys => inner.keys;

  @override
  ZoneCacheEntry? get(dynamic key, {ZoneCacheEntry? defaultValue}) =>
      inner.get(key, defaultValue: defaultValue);

  @override
  Future<void> put(dynamic key, ZoneCacheEntry value) async {
    if (storageFull) throw const FileSystemException('Storage full');
    await inner.put(key, value);
  }

  @override
  Future<void> delete(dynamic key) async {
    if (key == failDelete) throw const FileSystemException('Interrupted prune');
    await inner.delete(key);
  }

  @override
  Future<int> clear() => inner.clear();
}

class _PrefsBox extends Fake implements Box<String> {
  _PrefsBox(this.inner);
  final Box<String> inner;
  bool storageFull = false;

  @override
  String? get(dynamic key, {String? defaultValue}) =>
      inner.get(key, defaultValue: defaultValue);

  @override
  Future<void> putAll(Map<dynamic, String> values) async {
    if (storageFull) throw const FileSystemException('Storage full');
    await inner.putAll(values);
  }
}

void main() {
  const ZoneRelease a = ZoneRelease(
      id: 'zr-20261201-cal-1',
      schemaVersion: 2,
      modelVersion: ZoneRelease.calibrated);
  const ZoneRelease b = ZoneRelease(
      id: 'zr-20261209-cal-1',
      schemaVersion: 2,
      modelVersion: ZoneRelease.calibratedTen);
  const ZoneData aData =
      ZoneData(astrZone: 9, radiance: 20, sqm: 18, r: 45, release: a);
  const ZoneData bData =
      ZoneData(astrZone: 10, radiance: 20, sqm: 18, r: 45, release: b);
  const String hex = '882a107283fffff';
  final BigInt cell = BigInt.parse(hex, radix: 16);
  final DateTime now = DateTime.utc(2026, 12, 9);

  late Directory directory;
  late LocationDatabaseService placesDb;
  late Box<SavedLocation> savedPlaces;
  late GetStorage locationSettings;
  late Box<String> prefs;
  late Box<ZoneCacheEntry> zones;
  late _ZoneBox zoneBox;
  late _PrefsBox prefsBox;
  late _Remote remote;
  late CachedZoneRepository repo;
  late DateTime clock;

  Future<List<Object?>> snapshots() async {
    final List<Map<String, Object?>> sqlite = (await placesDb.rawQuery(
      'SELECT * FROM $kLocationsTable ORDER BY id',
    ))
        .fold((List<Map<String, Object?>> rows) => rows,
            (_) => throw StateError('Cannot read saved places'));
    return <Object?>[
      sqlite,
      <Object?>[
        for (final SavedLocation place in savedPlaces.values)
          <Object?>[
            place.id,
            place.name,
            place.latitude,
            place.longitude,
            place.createdAt,
            place.placeName,
            place.bortleClass
          ],
      ],
      <String, Object?>{
        for (final String key in locationSettings.getKeys<Iterable<String>>())
          key: locationSettings.read<Object?>(key),
      },
      <Object?, Object?>{
        for (final dynamic key in prefs.keys)
          if (key != CachedZoneRepository.activeReleaseKey &&
              key != CachedZoneRepository.previousReleaseKey)
            key: prefs.get(key),
      },
    ];
  }

  ZoneCacheEntry entry(ZoneRelease release, {DateTime? timestamp}) =>
      ZoneCacheEntry(
          h3Index: hex,
          astrZone: release.maxZone,
          radiance: 20,
          sqm: 18,
          fetchedAt: timestamp ?? now.subtract(const Duration(days: 366)),
          release: release.id,
          schemaVersion: release.schemaVersion,
          modelVersion: release.modelVersion,
          r: 45);
  String key(ZoneRelease release) => 'zone_${release.id}_$hex';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    directory = await Directory.systemTemp.createTemp('astr-zone-rehearsal-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => directory.path,
    );
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(ZoneCacheEntryAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(SavedLocationAdapter());
    }
    placesDb = LocationDatabaseService(
        testDatabasePath: '${directory.path}/locations.db');
    expect((await placesDb.initialize()).isSuccess, isTrue);
    savedPlaces = await Hive.openBox<SavedLocation>('locations');
    for (int i = 0; i < 3; i++) {
      final String id = 'place-$i';
      expect(
          (await placesDb.insert(<String, Object?>{
            'id': id,
            'name': id,
            'latitude': 12 + i,
            'longitude': 30,
            'h3Index': hex,
            'lastViewedTimestamp': i,
            'isPinned': 1,
            'createdAt': i,
          }))
              .isSuccess,
          isTrue);
      if (i < 2) {
        await savedPlaces.put(
            id,
            SavedLocation(
                id: id,
                name: id,
                latitude: 12 + i.toDouble(),
                longitude: 30,
                createdAt: now));
      }
    }
    locationSettings = GetStorage(
        directory.path.split(Platform.pathSeparator).last, directory.path);
    await locationSettings.initStorage;
    await locationSettings.write('observer_last_location_v1',
        <String, Object?>{'latitude': 12, 'longitude': 30});
    await locationSettings.write('last_location_name', 'place-0');
    prefs = await Hive.openBox<String>('prefs');
    await prefs.put('retained_test_setting', 'value');
    await prefs.put(CachedZoneRepository.activeReleaseKey, a.id);
    zones = await Hive.openBox<ZoneCacheEntry>('zoneCache');
    await zones.put(key(a), entry(a));
    await zones.put(
        'zone_explicit_v1_$hex',
        ZoneCacheEntry(
          h3Index: hex,
          astrZone: 9,
          radiance: 20,
          sqm: 18,
          fetchedAt: now,
        ));
    remote = _Remote();
    zoneBox = _ZoneBox(zones);
    prefsBox = _PrefsBox(prefs);
    clock = now;
    repo = CachedZoneRepository(
        remoteService: remote,
        cacheBox: zoneBox,
        prefsBox: prefsBox,
        now: () => clock);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    await placesDb.close();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('activate ten-zone release keeps saved metadata', () async {
    final List<Object?> before = await snapshots();
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) async => bData);
    expect((await repo.getZone(cell)).payload?.astrZone, 10);
    expect(prefs.get(CachedZoneRepository.activeReleaseKey), b.id);
    expect(zones.get(key(a)), isNull);
    expect(zones.get(key(b))?.modelVersion, ZoneRelease.calibratedTen);
    expect(await snapshots(), before);
  });

  test('interrupted prune resumes and preserves saved metadata', () async {
    final List<Object?> before = await snapshots();
    await zones.put('zone_zr-obsolete-1_$hex', entry(a));
    await zones.put('zone_zr-obsolete-2_$hex', entry(a));
    zoneBox.failDelete = 'zone_zr-obsolete-2_$hex';
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) async => bData);
    expect((await repo.getZone(cell)).payload?.release, b);
    expect(zones.containsKey('zone_zr-obsolete-1_$hex'), isFalse);
    expect(zones.containsKey(zoneBox.failDelete), isTrue);
    zoneBox.failDelete = null;
    await repo.pruneReleases();
    expect(zones.containsKey('zone_zr-obsolete-2_$hex'), isFalse);
    expect(await snapshots(), before);
  });

  test(
      'storage-full leaves the previous release available and limits rediscovery',
      () async {
    final List<Object?> before = await snapshots();
    zoneBox.storageFull = true;
    prefsBox.storageFull = true;
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) async => bData);
    expect((await repo.getZone(cell)).payload?.persistenceFailed, isTrue);
    expect(prefs.get(CachedZoneRepository.activeReleaseKey), a.id);
    when(() => remote.getReleaseZone(cell, release: a.id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.releaseUnavailable));
    final DataEnvelope<ZoneData> fallback = await repo.getZone(cell);
    expect(fallback.payload?.release, a);
    expect(fallback.availability, Availability.stale);
    verify(() => remote.getReleaseZone(cell)).called(1);
    expect(await snapshots(), before);
  });

  test('prefs failure discards the staged cache entry', () async {
    final List<Object?> before = await snapshots();
    prefsBox.storageFull = true;
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) async => bData);
    expect((await repo.getZone(cell)).reason, FailureReason.persistenceFailure);
    expect(zones.containsKey(key(b)), isFalse);
    expect(zones.containsKey(key(a)), isTrue);
    expect(await snapshots(), before);
  });

  test('corrupt object is served from stale release with original provenance',
      () async {
    final List<Object?> before = await snapshots();
    when(() => remote.getReleaseZone(cell))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.releaseCorrupt));
    final DataEnvelope<ZoneData> result = await repo.getZone(cell);
    expect(result.payload?.release, a);
    expect(result.provenance?.modelVersion, ZoneRelease.calibrated);
    expect(result.availability, Availability.stale);
    expect(await snapshots(), before);
  });

  test('rollback from ten zones to nine responds to one pinned 409', () async {
    final List<Object?> before = await snapshots();
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) async => bData);
    expect((await repo.getZone(cell)).payload?.astrZone, 10);
    // Use another cell to force a pinned lookup before periodic discovery.
    final BigInt other = cell + BigInt.one;
    when(() => remote.getReleaseZone(other, release: b.id))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.releaseUnavailable));
    when(() => remote.getReleaseZone(other)).thenAnswer((_) async => aData);
    expect((await repo.getZone(other)).payload?.astrZone, 9);
    verify(() => remote.getReleaseZone(other)).called(1);
    expect(prefs.get(CachedZoneRepository.activeReleaseKey), a.id);
    expect(repo.getZoneDataSync(cell).release, b);
    expect(repo.getZoneDataSync(cell).isStale, isTrue);
    expect(await snapshots(), before);
  });

  test('outside coverage is authoritative even with a compatible stale value',
      () async {
    final List<Object?> before = await snapshots();
    when(() => remote.getReleaseZone(cell))
        .thenThrow(const ZoneUnavailable(ZoneFailureReason.outsideCoverage));
    final DataEnvelope<ZoneData> result = await repo.getZone(cell);
    expect(result.availability, Availability.missingCoverage);
    expect(result.payload, isNull);
    expect(await snapshots(), before);
  });

  test('a lookup completing after clear cannot persist its result', () async {
    final List<Object?> before = await snapshots();
    final Completer<ZoneData> pending = Completer<ZoneData>();
    when(() => remote.getReleaseZone(cell)).thenAnswer((_) => pending.future);
    final Future<DataEnvelope<ZoneData>> lookup = repo.getZone(cell);
    await repo.clearCache();
    pending.complete(bData);
    await lookup;
    expect(zones.isEmpty, isTrue);
    expect(prefs.get(CachedZoneRepository.activeReleaseKey), a.id);
    expect(await snapshots(), before);
  });
}
