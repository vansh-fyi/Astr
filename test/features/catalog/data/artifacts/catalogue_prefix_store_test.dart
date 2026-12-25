// What this tests: the name portions and the exact identifier route (docs/catalogue-search-feasibility.md,
// plan 18-08, D-10 and D-11). A real prefix release is built by scripts/catalogue_prefix_build.py from
// synthetic rows, published to a local fake bucket, and read back through CataloguePrefixStore and the
// CataloguePrefixLocalSource of the production repository. The origin is a directory read through a fake that
// counts every open, so "no live dispatch" and "at most three reads" are measured, not assumed. Nothing here
// touches the network, the repository's data or a hosting bucket, and no row is a real catalogue row.
//
// The reference reader in the Python builder is the oracle for the answers: the same keys must give the same
// rows, and the independent edit-distance scan lives in scripts/test_catalogue_prefix_build.py.
//
// It proves that a valid portion enriches local rows; that a wrong release, schema, path, hash, page, an
// oversized read, an exhausted budget, a low disk and an interrupted update each leave the last usable release
// and every other storage untouched; that a covered namespace answers a complete miss for its release and an
// alias-only one never does; that an unbundled NGC is found and an uncovered namespace is unsupported; and that
// a store with no origin enrolled reads nothing.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/artifacts/catalogue_disk_space.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart' show sha256Hex;
import 'package:astr/features/catalog/data/artifacts/catalogue_prefix_store.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/fixed_sky_discovery.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:flutter_test/flutter_test.dart';

ProcessResult _python(List<String> args) => Process.runSync('python3', <String>['scripts/catalogue_prefix_build.py', ...args]);

Map<String, Object?> _oracle(Directory release, String mode, String key, {String namespace = 'ngc'}) {
  final ProcessResult run = _python(<String>['query', '--release', release.path, '--mode', mode, '--key', key, '--namespace', namespace]);
  expect(run.exitCode, 0, reason: '${run.stderr}');
  return jsonDecode(run.stdout as String) as Map<String, Object?>;
}

List<String> _oracleKeys(Map<String, Object?> answer) =>
    <String>[for (final Object? r in answer['rows']! as List<Object?>) (r! as Map<String, Object?>)['key']! as String];

void _copy(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final FileSystemEntity e in from.listSync()) {
    final String name = e.uri.pathSegments.where((String s) => s.isNotEmpty).last;
    if (e is File) {
      e.copySync('${to.path}/$name');
    } else if (e is Directory) {
      _copy(e, Directory('${to.path}/$name'));
    }
  }
}

/// A directory read as a bucket, counting every open and able to fail or corrupt a path.
final class _Origin implements CatalogueByteSource {
  _Origin(this.root);

  final Directory root;
  final List<String> opened = <String>[];
  final Map<String, Uint8List Function(Uint8List)> tamper = <String, Uint8List Function(Uint8List)>{};
  final Set<String> failing = <String>{};
  int bytes = 0;

  int get reads => opened.length;

  void reset() => opened.clear();

  @override
  Stream<List<int>> open(String path, {int offset = 0}) {
    opened.add(offset == 0 ? path : '$path@$offset');
    if (failing.any(path.contains)) throw const CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'offline');
    final File file = File('${root.path}/$path');
    if (!file.existsSync()) throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'missing $path');
    Uint8List data = file.readAsBytesSync();
    for (final MapEntry<String, Uint8List Function(Uint8List)> t in tamper.entries) {
      if (path.endsWith(t.key)) data = t.value(data);
    }
    final Uint8List slice = Uint8List.sublistView(data, offset);
    bytes += slice.length;
    return Stream<List<int>>.value(slice);
  }
}

late Directory _world;
late Directory _firstRelease;
late Directory _secondRelease;
late Directory _bucketOne;
late Directory _bucketTwo;
late Directory _bucketNoPgc;

Directory _fresh(String name) {
  final Directory dir = Directory('${_world.path}/case-$name-${DateTime.now().microsecondsSinceEpoch}')..createSync(recursive: true);
  return dir;
}

({Directory root, Directory bucket}) _setup(Directory source, String name) {
  final Directory home = _fresh(name);
  final Directory bucket = Directory('${home.path}/bucket');
  _copy(source, bucket);
  return (root: Directory('${home.path}/support')..createSync(), bucket: bucket);
}

CataloguePrefixStore _store(
  Directory root,
  CatalogueByteSource? origin, {
  bool allowFixture = true,
  int ceiling = CataloguePrefixLimits.storageCeilingBytes,
  CatalogueDiskSpace? space,
  CataloguePrefixHooks hooks = const CataloguePrefixHooks(),
}) =>
    CataloguePrefixStore(
      rootResolver: () async => root,
      origin: origin,
      allowFixture: allowFixture,
      ceilingBytes: ceiling,
      diskSpace: space ?? const FixedCatalogueDiskSpace(1 << 30),
      hooks: hooks,
    );

Future<void> _expectRefusal(Future<Object?> run, CataloguePrefixReason reason) async {
  try {
    await run;
  } on CataloguePrefixException catch (e) {
    expect(e.reason, reason, reason: '$e');
    return;
  }
  fail('expected ${reason.name}');
}

String _pointerText(Directory root) => File('${root.path}/catalogue_portions/pointer.json').readAsStringSync();

void main() {
  setUpAll(() {
    _world = Directory.systemTemp.createTempSync('astr_catalogue_prefix_');
    final Directory one = Directory('${_world.path}/release-one');
    final Directory two = Directory('${_world.path}/release-two');
    expect(_python(<String>['build-fixture', '--out', one.path, '--release-id', 'prefix-fixture-1']).exitCode, 0);
    expect(_python(<String>['build-fixture', '--out', two.path, '--release-id', 'prefix-fixture-2', '--count', '260']).exitCode, 0);
    _firstRelease = one;
    _secondRelease = two;
    _bucketOne = Directory('${_world.path}/bucket-one');
    _bucketTwo = Directory('${_world.path}/bucket-two');
    final ProcessResult a = _python(<String>['publish-local', '--release', one.path, '--bucket', _bucketOne.path, '--create-fake-bucket']);
    expect(a.exitCode, 0, reason: '${a.stderr}');
    _copy(_bucketOne, _bucketTwo);
    final ProcessResult b = _python(<String>['publish-local', '--release', two.path, '--bucket', _bucketTwo.path]);
    expect(b.exitCode, 0, reason: '${b.stderr}');
    final Directory noPgc = Directory('${_world.path}/release-no-pgc');
    expect(_python(<String>['build-fixture', '--out', noPgc.path, '--release-id', 'prefix-fixture-nopgc', '--no-pgc']).exitCode, 0);
    _bucketNoPgc = Directory('${_world.path}/bucket-no-pgc');
    expect(_python(<String>['publish-local', '--release', noPgc.path, '--bucket', _bucketNoPgc.path, '--create-fake-bucket']).exitCode, 0);
  });

  tearDownAll(() => _world.deleteSync(recursive: true));

  group('the update', () {
    test('a first refresh stages, verifies and activates the release the pointer names, and a second one reads only the pointer', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'first');
      final _Origin origin = _Origin(w.bucket);
      final CataloguePrefixStore store = _store(w.root, origin);
      expect(await store.activeReleaseId(), isNull);
      expect(await store.refresh(), CataloguePrefixRefresh.activated);
      expect(await store.activeReleaseId(), 'prefix-fixture-1');
      expect(origin.opened, <String>[
        'prefix/pointer.json',
        'prefix/releases/prefix-fixture-1/manifest.json',
        'prefix/releases/prefix-fixture-1/directory.json',
      ]);
      origin.reset();
      expect(await store.refresh(), CataloguePrefixRefresh.unchanged);
      expect(origin.opened, <String>['prefix/pointer.json']);
      final CataloguePrefixManifest manifest = (await store.activeManifest())!;
      expect(manifest.nameWidth, 2);
      expect(manifest.namespaces.map((CataloguePrefixNamespace n) => '${n.namespace}:${n.covered}'), <String>[
        'messier:true',
        'ngc:true',
        'ic:true',
        'pgc:false',
      ]);
    });

    test('with no origin enrolled nothing is read and nothing is claimed', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'noorigin');
      final CataloguePrefixStore store = _store(w.root, null);
      expect(await store.refresh(), CataloguePrefixRefresh.notConfigured);
      final CataloguePrefixRead read = await store.readPrefix('alder d', budget: CataloguePrefixBudget());
      expect(read.unsupported, isTrue);
      final CataloguePrefixIdentifierRead id = await store.readIdentifier('ngc', 'NGC1005', budget: CataloguePrefixBudget());
      expect(id.state, CataloguePrefixIdentifierState.unsupported);
      expect(Directory('${w.root.path}/catalogue_portions').existsSync(), isFalse);
    });

    test('a newer release replaces the active one, keeps it as the retained previous one and the next prunes the oldest', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'newer');
      final _Origin origin = _Origin(w.bucket);
      final CataloguePrefixStore store = _store(w.root, origin);
      await store.refresh();
      // publish the second release into this bucket
      final ProcessResult run = _python(<String>['publish-local', '--release', _secondRelease.path, '--bucket', w.bucket.path]);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect(await store.refresh(), CataloguePrefixRefresh.activated);
      expect(await store.activeReleaseId(), 'prefix-fixture-2');
      final List<String> releases = Directory('${w.root.path}/catalogue_portions/releases')
          .listSync()
          .map((FileSystemEntity e) => e.uri.pathSegments.where((String s) => s.isNotEmpty).last)
          .toList()
        ..sort();
      expect(releases, <String>['prefix-fixture-1', 'prefix-fixture-2']);
      expect(jsonDecode(_pointerText(w.root)), containsPair('previous', containsPair('release_id', 'prefix-fixture-1')));
    });

    test('a wrong manifest hash, schema, path or a fixture release in a production store is refused and nothing is activated', () async {
      Future<void> run(String name, void Function(_Origin) arrange, CataloguePrefixReason reason, {bool fixture = true}) async {
        final ({Directory root, Directory bucket}) w = _setup(_bucketOne, name);
        final _Origin origin = _Origin(w.bucket);
        arrange(origin);
        final CataloguePrefixStore store = _store(w.root, origin, allowFixture: fixture);
        await _expectRefusal(store.refresh(), reason);
        expect(await store.activeReleaseId(), isNull, reason: name);
        expect(File('${w.root.path}/catalogue_portions/pointer.json').existsSync(), isFalse, reason: name);
      }

      Uint8List edit(Uint8List bytes, void Function(Map<String, Object?>) change) {
        final Map<String, Object?> doc = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
        change(doc);
        return Uint8List.fromList(utf8.encode(jsonEncode(doc)));
      }

      await run('hash', (_Origin o) => o.tamper['manifest.json'] = (Uint8List b) => Uint8List.fromList(<int>[...b, 32]),
          CataloguePrefixReason.manifestHashMismatch);
      // A changed manifest that the pointer also names: the manifest rules then refuse it on its own.
      Future<void> pointed(String name, void Function(Map<String, Object?>) change, CataloguePrefixReason reason) async {
        final ({Directory root, Directory bucket}) w = _setup(_bucketOne, name);
        final File manifest = File('${w.bucket.path}/prefix/releases/prefix-fixture-1/manifest.json');
        final Uint8List changed = edit(manifest.readAsBytesSync(), change);
        manifest.writeAsBytesSync(changed);
        final File pointer = File('${w.bucket.path}/prefix/pointer.json');
        final Map<String, Object?> doc = jsonDecode(pointer.readAsStringSync()) as Map<String, Object?>;
        doc['manifest_sha256'] = sha256Hex(changed);
        pointer.writeAsStringSync(jsonEncode(doc));
        final CataloguePrefixStore store = _store(w.root, _Origin(w.bucket));
        await _expectRefusal(store.refresh(), reason);
        expect(await store.activeReleaseId(), isNull, reason: name);
      }

      await pointed('schema', (Map<String, Object?> d) => d['schema_version'] = 2, CataloguePrefixReason.manifestRejected);
      await pointed(
          'path',
          (Map<String, Object?> d) => ((d['inventory']! as List<Object?>)[0]! as Map<String, Object?>)['path'] = '../escape',
          CataloguePrefixReason.manifestRejected);
      await pointed('sources', (Map<String, Object?> d) {
        final Map<String, Object?> s = (d['sources']! as List<Object?>)[0]! as Map<String, Object?>;
        s['fixture'] = false;
        s['cleared'] = false;
      }, CataloguePrefixReason.manifestRejected);
      await pointed('release', (Map<String, Object?> d) => d['release_id'] = 'another-release', CataloguePrefixReason.manifestRejected);
      await run('fixture', (_Origin o) {}, CataloguePrefixReason.fixtureRefused, fixture: false);
    });

    test('a directory that does not match the manifest, or a bucket pointer for another path, is refused', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'directory');
      File('${w.bucket.path}/prefix/releases/prefix-fixture-1/directory.json').writeAsBytesSync(<int>[123, 125]);
      await _expectRefusal(_store(w.root, _Origin(w.bucket)).refresh(), CataloguePrefixReason.lengthMismatch);
      final ({Directory root, Directory bucket}) v = _setup(_bucketOne, 'pointer');
      final File pointer = File('${v.bucket.path}/prefix/pointer.json');
      final Map<String, Object?> doc = jsonDecode(pointer.readAsStringSync()) as Map<String, Object?>;
      doc['manifest_path'] = 'prefix/releases/elsewhere/manifest.json';
      pointer.writeAsStringSync(jsonEncode(doc));
      await _expectRefusal(_store(v.root, _Origin(v.bucket)).refresh(), CataloguePrefixReason.pointerInvalid);
    });

    test('low disk, unknown disk and a ceiling too small each refuse the update and keep the old release', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketTwo, 'low');
      // start from release one on the device
      final ({Directory root, Directory bucket}) base = _setup(_bucketOne, 'lowbase');
      final _Origin origin = _Origin(base.bucket);
      await _store(base.root, origin).refresh();
      final ProcessResult publish = _python(<String>['publish-local', '--release', _secondRelease.path, '--bucket', base.bucket.path]);
      expect(publish.exitCode, 0, reason: '${publish.stderr}');
      expect(w.bucket.existsSync(), isTrue);
      final String before = _pointerText(base.root);

      await _expectRefusal(_store(base.root, origin, space: const FixedCatalogueDiskSpace(1024)).refresh(), CataloguePrefixReason.lowDisk);
      await _expectRefusal(
          _store(base.root, origin, space: const UnknownCatalogueDiskSpace()).refresh(), CataloguePrefixReason.spaceUnknown);
      await _expectRefusal(_store(base.root, origin, ceiling: 1024).refresh(), CataloguePrefixReason.lowStorage);
      expect(_pointerText(base.root), before);
      final CataloguePrefixStore again = _store(base.root, origin);
      expect(await again.activeReleaseId(), 'prefix-fixture-1');
      expect(
          Directory('${base.root.path}/catalogue_portions/staging').existsSync() &&
              Directory('${base.root.path}/catalogue_portions/staging').listSync().isNotEmpty,
          isFalse);
      final CataloguePrefixRead read = await again.readPrefix('alder d', budget: CataloguePrefixBudget());
      expect(read.releaseId, 'prefix-fixture-1');
    });
  });

  group('an interrupted update', () {
    for (final CataloguePrefixStage stage in CataloguePrefixStage.values) {
      test('killed at ${stage.name} leaves the previous release usable, and recover settles the folder', () async {
        final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'kill-${stage.name}');
        final _Origin origin = _Origin(w.bucket);
        await _store(w.root, origin).refresh();
        // an unrelated installed pack and saved metadata beside the store
        final File pack = File('${w.root.path}/catalogue/releases/r1/core.blocks')
          ..createSync(recursive: true)
          ..writeAsBytesSync(<int>[1, 2, 3]);
        final File recents = File('${w.root.path}/recents/recents.json')
          ..createSync(recursive: true)
          ..writeAsStringSync('{"keep":true}');
        final ProcessResult publish = _python(<String>['publish-local', '--release', _secondRelease.path, '--bucket', w.bucket.path]);
        expect(publish.exitCode, 0, reason: '${publish.stderr}');
        final CataloguePrefixStore doomed = _store(
          w.root,
          origin,
          hooks: CataloguePrefixHooks(onStage: (CataloguePrefixStage s) async {
            if (s == stage) throw StateError('killed at ${s.name}');
          }),
        );
        await doomed.recover();
        Object? error;
        try {
          await doomed.refresh();
        } on Object catch (e) {
          error = e;
        }
        expect(error, isA<StateError>());
        final CataloguePrefixStore revived = _store(w.root, origin);
        await revived.recover();
        final String? active = await revived.activeReleaseId();
        // before the pointer swap the old release serves; after it the new one does, and either way one serves whole
        expect(active, stage.index >= CataloguePrefixStage.pointerSwapped.index ? 'prefix-fixture-2' : 'prefix-fixture-1');
        final CataloguePrefixRead read = await revived.readPrefix('alder d', budget: CataloguePrefixBudget());
        expect(read.rows, isNotEmpty);
        expect(read.releaseId, active);
        expect(Directory('${w.root.path}/catalogue_portions/staging').existsSync(), isFalse);
        expect(
            Directory('${w.root.path}/catalogue_portions')
                .listSync(recursive: true)
                .whereType<File>()
                .where((File f) => f.path.endsWith('.tmp')),
            isEmpty);
        expect(pack.readAsBytesSync(), <int>[1, 2, 3]);
        expect(recents.readAsStringSync(), '{"keep":true}');
      });
    }

    test('an active release whose manifest no longer verifies hands over to the retained previous one and the pointer follows', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'handover');
      final _Origin origin = _Origin(w.bucket);
      await _store(w.root, origin).refresh();
      _python(<String>['publish-local', '--release', _secondRelease.path, '--bucket', w.bucket.path]);
      await _store(w.root, origin).refresh();
      final File manifest = File('${w.root.path}/catalogue_portions/releases/prefix-fixture-2/manifest.json');
      manifest.writeAsBytesSync(<int>[...manifest.readAsBytesSync(), 32]);
      final CataloguePrefixStore store = _store(w.root, origin);
      expect(await store.activeReleaseId(), 'prefix-fixture-1');
      expect(jsonDecode(_pointerText(w.root)), containsPair('active', containsPair('release_id', 'prefix-fixture-1')));
      await store.recover();
      expect(Directory('${w.root.path}/catalogue_portions/releases/prefix-fixture-2').existsSync(), isFalse);
    });
  });

  group('prefix and typo reads', () {
    late _Origin origin;
    late CataloguePrefixStore store;
    late Directory root;

    setUp(() async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'reads');
      root = w.root;
      origin = _Origin(w.bucket);
      store = _store(root, origin);
      await store.refresh();
      origin.reset();
    });

    test('prefix answers equal the reference reader and stay within one read', () async {
      for (final String key in <String>['al', 'alder', 'alder d', 'boreal', 'zephyr willow', 'ember', 'xe']) {
        final Map<String, Object?> want = _oracle(_firstRelease, 'prefix', key);
        origin.reset();
        final CataloguePrefixBudget budget = CataloguePrefixBudget();
        final CataloguePrefixRead got = await store.readPrefix(key, budget: budget);
        expect(got.rows.map((CataloguePrefixRow r) => r.key).toList(), _oracleKeys(want), reason: key);
        expect(got.truncated, want['truncated'], reason: key);
        expect(budget.reads, lessThanOrEqualTo(CataloguePrefixLimits.searchReads), reason: key);
        expect(origin.reads, budget.reads, reason: key);
      }
    });

    test('a page read once is on the device: the same search a second time costs no read and no byte', () async {
      final CataloguePrefixBudget cold = CataloguePrefixBudget();
      await store.readPrefix('alder d', budget: cold);
      expect(cold.reads, 1);
      final CataloguePrefixBudget warm = CataloguePrefixBudget();
      final CataloguePrefixRead again = await store.readPrefix('alder d', budget: warm);
      expect((warm.reads, warm.bytes), (0, 0));
      expect(again.rows, isNotEmpty);
      // a restart reads the same pages from disk
      final CataloguePrefixStore restarted = _store(root, origin);
      origin.reset();
      await restarted.readPrefix('alder d', budget: CataloguePrefixBudget());
      expect(origin.reads, 0);
    });

    test('a key shorter than the shard width is unsupported and reads nothing; a prefix nothing starts with reads nothing', () async {
      expect((await store.readPrefix('a', budget: CataloguePrefixBudget())).unsupported, isTrue);
      final CataloguePrefixRead none = await store.readPrefix('qqqq', budget: CataloguePrefixBudget());
      expect(none.rows, isEmpty);
      expect(none.truncated, isFalse);
      expect(none.unsupported, isFalse);
      expect(origin.reads, 0);
    });

    test('typo answers equal the reference reader, never include the query and stay within three reads', () async {
      for (final String key in <String>['alder dusk cluser', 'alder dsk cluster', 'alderr dusk cluster', 'boreal gran nebula']) {
        final Map<String, Object?> want = _oracle(_firstRelease, 'typo', key);
        origin.reset();
        final CataloguePrefixBudget budget = CataloguePrefixBudget();
        final CataloguePrefixRead got = await store.readTypo(key, budget: budget);
        expect(got.rows.map((CataloguePrefixRow r) => r.key).toList(), _oracleKeys(want), reason: key);
        expect(got.rows.map((CataloguePrefixRow r) => r.key), isNot(contains(key)));
        expect(budget.reads, lessThanOrEqualTo(3), reason: key);
      }
      final CataloguePrefixRead found = await store.readTypo('alder dusk cluser', budget: CataloguePrefixBudget());
      expect(found.rows.map((CataloguePrefixRow r) => r.key), contains('alder dusk cluster'));
      expect((await store.readTypo('abc', budget: CataloguePrefixBudget())).unsupported, isTrue);
    });

    test('a search that cannot pay for a read is truncated with the place to resume, never complete', () async {
      final CataloguePrefixRead noReads = await store.readTypo('alder dusk cluser', budget: CataloguePrefixBudget(reads: 1));
      expect(noReads.truncated, isTrue);
      final CataloguePrefixRead tight =
          await store.readPrefix('alder d', budget: CataloguePrefixBudget(usedBytes: CataloguePrefixLimits.searchBytes - 10));
      expect(tight.truncated, isTrue);
      expect(tight.rows, isEmpty);
      expect(tight.next, isNotNull);
      final CataloguePrefixRead resumed = await store.readPrefix('alder d', budget: CataloguePrefixBudget(), resume: tight.next);
      expect(resumed.rows, isNotEmpty);
      expect(origin.reads, lessThanOrEqualTo(2));
      await _expectRefusal(
          store.readPrefix('alder d', budget: CataloguePrefixBudget(), resume: (page: 99, row: 0)), CataloguePrefixReason.cursorInvalid);
    });

    test('a page whose bytes differ from its directory hash, or that is short, is refused and never cached', () async {
      origin.tamper['name/616c-0.json'] = (Uint8List b) => Uint8List.fromList(<int>[...b.sublist(0, b.length - 1), 32]);
      await _expectRefusal(store.readPrefix('alder d', budget: CataloguePrefixBudget()), CataloguePrefixReason.hashMismatch);
      origin.tamper['name/616c-0.json'] = (Uint8List b) => Uint8List.sublistView(b, 0, b.length - 5);
      await _expectRefusal(store.readPrefix('alder d', budget: CataloguePrefixBudget()), CataloguePrefixReason.lengthMismatch);
      final Directory portions = Directory('${root.path}/catalogue_portions/releases/prefix-fixture-1/portions');
      expect(!portions.existsSync() || portions.listSync().isEmpty, isTrue);
      origin.tamper.clear();
      expect((await store.readPrefix('alder d', budget: CataloguePrefixBudget())).rows, isNotEmpty);
    });

    test('a page of another release that matches its own hash is refused by the directory, a failing origin is a typed failure', () async {
      final File other = File('${_secondRelease.path}/name/616c-0.json');
      final Uint8List foreign = other.readAsBytesSync();
      origin.tamper['name/616c-0.json'] = (Uint8List _) => foreign;
      await _expectRefusal(store.readPrefix('alder d', budget: CataloguePrefixBudget()), CataloguePrefixReason.lengthMismatch);
      origin.tamper.clear();
      origin.failing.add('name/');
      await _expectRefusal(store.readPrefix('alder d', budget: CataloguePrefixBudget()), CataloguePrefixReason.sourceFailed);
    });

    test('a cached page that was damaged on disk is dropped and read again', () async {
      await store.readPrefix('alder d', budget: CataloguePrefixBudget());
      final Directory portions = Directory('${root.path}/catalogue_portions/releases/prefix-fixture-1/portions');
      portions.listSync().whereType<File>().firstWhere((File f) => f.path.contains('name-')).writeAsBytesSync(<int>[0, 1, 2]);
      origin.reset();
      final CataloguePrefixBudget budget = CataloguePrefixBudget();
      expect((await store.readPrefix('alder d', budget: budget)).rows, isNotEmpty);
      expect(budget.reads, 1);
    });

    test('work that was superseded writes nothing to the device', () async {
      // the search is current while the page is fetched and superseded before it would be written
      int calls = 0;
      final CataloguePrefixRead read = await store.readPrefix('alder d', budget: CataloguePrefixBudget(), isCurrent: () => ++calls <= 1);
      expect(read.rows, isNotEmpty);
      final Directory portions = Directory('${root.path}/catalogue_portions/releases/prefix-fixture-1/portions');
      expect(!portions.existsSync() || portions.listSync().isEmpty, isTrue);
    });
  });

  group('the identifier route', () {
    late _Origin origin;
    late CataloguePrefixStore store;

    setUp(() async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'ids');
      origin = _Origin(w.bucket);
      store = _store(w.root, origin);
      await store.refresh();
      origin.reset();
    });

    test('an unbundled NGC, IC or Messier designation costs one index read and one block read, then none', () async {
      for (final (String ns, String key) in <(String, String)>[('ngc', 'NGC1005'), ('ic', 'IC310'), ('messier', 'M5')]) {
        final Map<String, Object?> want = _oracle(_firstRelease, 'identifier', key, namespace: ns);
        origin.reset();
        final CataloguePrefixBudget cold = CataloguePrefixBudget();
        final CataloguePrefixIdentifierRead got = await store.readIdentifier(ns, key, budget: cold);
        expect(got.state, CataloguePrefixIdentifierState.match, reason: key);
        expect(got.rows.single.key, key);
        expect(got.rows.single.id.value, ((want['rows']! as List<Object?>).single! as Map<String, Object?>)['id']);
        expect(got.complete, isTrue);
        expect(cold.reads, 2, reason: key);
        expect(cold.bytes, lessThanOrEqualTo(CataloguePrefixLimits.searchBytes));
        final CataloguePrefixBudget warm = CataloguePrefixBudget();
        await store.readIdentifier(ns, key, budget: warm);
        expect(warm.reads, 0, reason: key);
      }
      origin.reset();
      await store.readIdentifier('ngc', 'NGC1010', budget: CataloguePrefixBudget());
      expect(origin.reads, lessThanOrEqualTo(1), reason: 'the fence index is already on the device');
    });

    test('a covered namespace answers a complete miss for its release; PGC answers a hit and never a complete miss', () async {
      final CataloguePrefixIdentifierRead miss = await store.readIdentifier('ngc', 'NGC7000', budget: CataloguePrefixBudget());
      expect((miss.state, miss.complete, miss.upstream), (CataloguePrefixIdentifierState.noMatch, true, 'synthetic-fixture-fixture-1'));
      final CataloguePrefixIdentifierRead hit = await store.readIdentifier('pgc', 'PGC50000', budget: CataloguePrefixBudget());
      expect((hit.state, hit.complete), (CataloguePrefixIdentifierState.match, false));
      final CataloguePrefixIdentifierRead pgcMiss = await store.readIdentifier('pgc', 'PGC99999', budget: CataloguePrefixBudget());
      expect((pgcMiss.state, pgcMiss.complete), (CataloguePrefixIdentifierState.noMatch, false));
    });

    test('a namespace the release does not list is unsupported and reads nothing', () async {
      final CataloguePrefixBudget budget = CataloguePrefixBudget();
      expect((await store.readIdentifier('hip', 'HIP1', budget: budget)).state, CataloguePrefixIdentifierState.unsupported);
      expect(origin.reads, 0);
    });

    test('an identifier search that cannot pay for its reads is truncated, never a miss; a damaged block is refused', () async {
      final CataloguePrefixIdentifierRead stopped = await store.readIdentifier('ngc', 'NGC1005', budget: CataloguePrefixBudget(reads: 1));
      expect((stopped.state, stopped.complete), (CataloguePrefixIdentifierState.truncated, false));
      origin.tamper['ngc.blocks'] = (Uint8List b) => Uint8List.fromList(b.map((int x) => x ^ 1).toList());
      await _expectRefusal(store.readIdentifier('ngc', 'NGC1005', budget: CataloguePrefixBudget()), CataloguePrefixReason.hashMismatch);
      origin.tamper.clear();
      origin.tamper['ic.index.json'] = (Uint8List b) => Uint8List.sublistView(b, 0, b.length - 3);
      await _expectRefusal(store.readIdentifier('ic', 'IC310', budget: CataloguePrefixBudget()), CataloguePrefixReason.lengthMismatch);
    });
  });

  group('storage', () {
    test('pages are evicted least-recently-used under the separate ceiling, the roots stay and other folders are untouched', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'lru');
      final _Origin origin = _Origin(w.bucket);
      final File pack = File('${w.root.path}/catalogue/active.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"installed":true}');
      final CataloguePrefixStore probe = _store(w.root, origin);
      await probe.refresh();
      final int roots = await probe.usageBytes();
      final CataloguePrefixStore tight = _store(w.root, origin, ceiling: roots + 5000);
      final List<String> keys = <String>['alder', 'boreal', 'cinder', 'dusk', 'ember', 'fjord'];
      for (final String key in keys) {
        await tight.readPrefix(key, budget: CataloguePrefixBudget());
        expect(await tight.usageBytes(), lessThanOrEqualTo(roots + 5000), reason: key);
      }
      // the most recent search is on the device, the oldest was evicted
      origin.reset();
      await tight.readPrefix('fjord', budget: CataloguePrefixBudget());
      expect(origin.reads, 0);
      await tight.readPrefix('alder', budget: CataloguePrefixBudget());
      expect(origin.reads, 1);
      expect(await tight.activeReleaseId(), 'prefix-fixture-1');
      expect(pack.readAsStringSync(), '{"installed":true}');
    });

    test('a page that does not fit is served and not kept; low free space keeps nothing and a search still answers', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'nofit');
      final _Origin origin = _Origin(w.bucket);
      await _store(w.root, origin).refresh();
      final CataloguePrefixStore noRoom = _store(w.root, origin, space: const FixedCatalogueDiskSpace(1024));
      final CataloguePrefixRead got = await noRoom.readPrefix('alder d', budget: CataloguePrefixBudget());
      expect(got.rows, isNotEmpty);
      final Directory portions = Directory('${w.root.path}/catalogue_portions/releases/prefix-fixture-1/portions');
      expect(!portions.existsSync() || portions.listSync().isEmpty, isTrue);
    });
  });

  group('the search source', () {
    late _Origin origin;
    late CataloguePrefixStore store;
    late CataloguePrefixLocalSource source;

    Future<void> open({CataloguePrefixStore? with_}) async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'source');
      origin = _Origin(w.bucket);
      store = with_ ?? _store(w.root, origin);
      source = CataloguePrefixLocalSource(store: store);
      await source.warm();
      origin.reset();
    }

    CatalogueSearchQuery parse(String text) => CatalogueSearchQuery.parse(text);

    test('a name answers prefix rows, and spelling candidates only when no name starts with the text', () async {
      await open();
      final CatalogueSearchSourceResult prefix = await source.enrich(parse('alder d'), isCurrent: () => true);
      expect(prefix.state, CatalogueSourceState.match);
      expect(prefix.candidates.every((CatalogueSearchCandidate c) => c.kind != CatalogueMatchKind.typo), isTrue);
      expect(prefix.complete, isFalse);
      expect(prefix.release, 'synthetic-fixture-fixture-1');
      expect(prefix.bytes, greaterThan(0));
      final CatalogueSearchSourceResult typo = await source.enrich(parse('alder dusk cluser'), isCurrent: () => true);
      expect(typo.candidates, isNotEmpty);
      expect(typo.candidates.every((CatalogueSearchCandidate c) => c.kind == CatalogueMatchKind.typo && !c.digitChange), isTrue);
      expect(typo.candidates.map((CatalogueSearchCandidate c) => c.matchedText), contains('Alder Dusk Cluster'));
      expect(typo.complete, isFalse);
    });

    test('a keystroke is answered from memory: the answer already read costs no transfer, and a longer key filters it', () async {
      await open();
      await source.enrich(parse('alder'), isCurrent: () => true);
      origin.reset();
      final CatalogueSearchSourceResult narrowed = source.project(parse('alder d'));
      expect(narrowed.state, anyOf(CatalogueSourceState.match, CatalogueSourceState.noMatch));
      expect(narrowed.bytes, 0);
      final CatalogueSearchSourceResult replay = source.project(parse('alder'));
      expect((replay.state, replay.bytes), (CatalogueSourceState.match, 0));
      expect(origin.reads, 0);
    });

    test('a designation absent from Popular is found on the identifier route and keeps its canonical id', () async {
      await open();
      final CatalogueSearchSourceResult hit = await source.enrich(parse('NGC 1005'), isCurrent: () => true);
      expect(hit.state, CatalogueSourceState.match);
      expect(hit.candidates.single.kind, CatalogueMatchKind.exact);
      expect(hit.candidates.single.id, isNotNull);
      expect(hit.candidates.single.identityKey, hit.candidates.single.id!.value);
      expect(hit.candidates.single.family, ObjectFamily.deepSky);
      expect(hit.complete, isTrue);
      expect(hit.isConfirmedMissFor(parse('NGC 1005')), isFalse);
    });

    test('a covered namespace gives a complete scoped miss; PGC and an unlisted namespace never do', () async {
      await open();
      final CatalogueSearchQuery missing = parse('NGC 7000');
      final CatalogueSearchSourceResult miss = await source.enrich(missing, isCurrent: () => true);
      expect(miss.isConfirmedMissFor(missing), isTrue);
      final CatalogueSearchQuery pgc = parse('PGC 99999');
      final CatalogueSearchSourceResult pgcMiss = await source.enrich(pgc, isCurrent: () => true);
      expect((pgcMiss.state, pgcMiss.isConfirmedMissFor(pgc)), (CatalogueSourceState.noMatch, false));
      // HIP is not a namespace this route serves: no claim at all, and nothing is read for it.
      origin.reset();
      final CatalogueSearchSourceResult hip = await source.enrich(parse('HIP 1'), isCurrent: () => true);
      expect((hip.state, hip.complete, hip.release, hip.bytes), (CatalogueSourceState.noMatch, false, null, 0));
      expect(origin.reads, 0);
    });

    test('a release that lists no PGC answers unsupported for a PGC designation', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketNoPgc, 'nopgc');
      final CataloguePrefixLocalSource none = CataloguePrefixLocalSource(store: _store(w.root, _Origin(w.bucket)));
      await none.warm();
      final CatalogueSearchSourceResult r = await none.enrich(parse('PGC 50000'), isCurrent: () => true);
      expect(r.state, CatalogueSourceState.unsupported);
      expect(r.isConfirmedMissFor(parse('PGC 50000')), isFalse);
    });

    test('a failed read, a damaged portion and a truncated one are visible states and never a confirmed miss', () async {
      await open();
      origin.failing.add('ngc.');
      final CatalogueSearchQuery query = parse('NGC 1005');
      final CatalogueSearchSourceResult failed = await source.enrich(query, isCurrent: () => true);
      expect((failed.state, failed.reason), (CatalogueSourceState.unavailable, FailureReason.providerUnavailable));
      expect(failed.isConfirmedMissFor(query), isFalse);
      origin.failing.clear();
      origin.tamper['ngc.index.json'] = (Uint8List b) => Uint8List.fromList(<int>[...b, 32]);
      final CatalogueSearchSourceResult damaged = await source.enrich(query, isCurrent: () => true);
      expect((damaged.state, damaged.reason), (CatalogueSourceState.invalidResponse, FailureReason.malformedResponse));
      origin.tamper.clear();
      final CatalogueSearchSourceResult cut =
          await source.enrichWithin(query, isCurrent: () => true, usedBytes: CatalogueSearchLimits.maxTransferBytes - 10);
      expect((cut.truncated, cut.complete, cut.isConfirmedMissFor(query)), (true, false, false));
    });

    test('a cursor for another query, release or position is refused and a good one resumes the same answer', () async {
      await open();
      final CatalogueSearchQuery query = parse('alder d');
      final CatalogueSearchSourceResult cut =
          await source.enrichWithin(query, isCurrent: () => true, usedBytes: CatalogueSearchLimits.maxTransferBytes - 10);
      expect(cut.truncated, isTrue);
      final CatalogueSearchCursor cursor = cut.cursor!;
      final CatalogueSearchSourceResult resumed = await source.enrich(query, cursorToken: cursor.toToken(), isCurrent: () => true);
      expect(resumed.candidates, isNotEmpty);
      await expectLater(
        source.enrich(parse('alder e'), cursorToken: cursor.toToken(), isCurrent: () => true),
        throwsA(isA<CatalogueSearchCursorException>()),
      );
      final String forged = CatalogueSearchCursor(scope: cursor.scope, sourceId: cursor.sourceId, position: '99:0').toToken();
      await expectLater(source.enrich(query, cursorToken: forged, isCurrent: () => true), throwsA(isA<CatalogueSearchCursorException>()));
    });

    test('a store with no origin and no release on the device sends nothing and claims nothing', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'gated');
      final _Origin spy = _Origin(w.bucket);
      final CataloguePrefixLocalSource gated = CataloguePrefixLocalSource(store: _store(w.root, null));
      await gated.warm();
      expect(gated.project(parse('NGC 1005')).state, CatalogueSourceState.noMatch);
      for (final String text in <String>['NGC 1005', 'alder d', 'PGC 1']) {
        final CatalogueSearchSourceResult r = await gated.enrich(parse(text), isCurrent: () => true);
        expect((r.state, r.complete, r.release, r.bytes), (CatalogueSourceState.noMatch, false, null, 0), reason: text);
      }
      expect(spy.reads, 0);
      expect(gated.releaseKey, isNull);
    });
  });

  group('the repository', () {
    late _Origin origin;
    late CataloguePrefixLocalSource portions;
    late _Wire wire;

    final _Fixed exact = _Fixed();

    Future<CatalogueSearchRepository> build({Directory? bucket}) async {
      final ({Directory root, Directory bucket}) w = _setup(bucket ?? _bucketOne, 'repo');
      origin = _Origin(w.bucket);
      portions = CataloguePrefixLocalSource(store: _store(w.root, origin));
      await portions.warm();
      origin.reset();
      // The production gate: every operation registered, none cleared, so nothing may reach the transport.
      wire = _Wire();
      final CatalogueSearchProviderRegistry registry = CatalogueSearchProviderRegistry(
        transport: wire,
        clearance: CatalogueSearchClearance.of(const <String>[]),
        userAgent: 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)',
      );
      return CatalogueSearchRepository(
        locals: <CatalogueLocalSource>[exact, portions],
        remotes: fixedSkyDiscoverySources(registry),
      );
    }

    test('an unbundled NGC resolves from the published route with zero live dispatch', () async {
      final CatalogueSearchRepository repository = await build();
      final CatalogueSearchSnapshot? snapshot = await repository.search(repository.parse('NGC 1005'), isCurrent: () => true);
      expect(snapshot!.exactState, CatalogueExactState.resolved);
      expect(snapshot.rows.single.kind, CatalogueMatchKind.exact);
      expect(snapshot.rows.single.id, isNotNull);
      expect(wire.asked, isEmpty);
      expect(snapshot.sources.map((CatalogueSearchSourceResult r) => r.sourceId), isNot(contains('sesame')));
      expect(snapshot.transferredBytes, lessThanOrEqualTo(CatalogueSearchLimits.maxTransferBytes));
    });

    test('a valid covered empty is a confirmed miss that stands in for a partial installed index, and the gate sends nothing', () async {
      final CatalogueSearchRepository repository = await build();
      final CatalogueSearchSnapshot? snapshot = await repository.search(repository.parse('NGC 7000'), isCurrent: () => true);
      expect(snapshot!.exactState, CatalogueExactState.confirmedMiss);
      expect(wire.asked, isEmpty);
    });

    test('an alias-only PGC hit resolves, a PGC miss stays unresolved and visibly unavailable, and the gate sends nothing', () async {
      final CatalogueSearchRepository repository = await build();
      final CatalogueSearchSnapshot? hit = await repository.search(repository.parse('PGC 50000'), isCurrent: () => true);
      expect(hit!.exactState, CatalogueExactState.resolved);
      final CatalogueSearchSnapshot? miss = await repository.search(repository.parse('PGC 99999'), isCurrent: () => true);
      expect(miss!.exactState, CatalogueExactState.unresolved);
      final CatalogueSearchSourceResult sesame = miss.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'sesame');
      expect((sesame.state, sesame.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
      expect(wire.asked, isEmpty);
    });

    test('a release that lists no PGC makes PGC unsupported, never a confirmed miss', () async {
      final CatalogueSearchRepository repository = await build(bucket: _bucketNoPgc);
      final CatalogueSearchSnapshot? miss = await repository.search(repository.parse('PGC 50000'), isCurrent: () => true);
      expect(miss!.exactState, CatalogueExactState.unresolved);
      expect(miss.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == kCataloguePortionsSourceId).state,
          CatalogueSourceState.unsupported);
      expect(wire.asked, isEmpty);
    });

    test('a failed or damaged read leaves the exact identity unresolved, never a miss', () async {
      final CatalogueSearchRepository repository = await build();
      origin.failing.add('ngc.');
      final CatalogueSearchSnapshot? failed = await repository.search(repository.parse('NGC 7000'), isCurrent: () => true);
      expect(failed!.exactState, CatalogueExactState.unresolved);
      final CatalogueSearchRepository again = await build();
      origin.tamper['ngc.index.json'] = (Uint8List b) => Uint8List.fromList(<int>[...b, 32]);
      final CatalogueSearchSnapshot? damaged = await again.search(again.parse('NGC 7000'), isCurrent: () => true);
      expect(damaged!.exactState, CatalogueExactState.unresolved);
    });

    test('a name search merges the published names with the local rows, spelling candidates below them', () async {
      final CatalogueSearchRepository repository = await build();
      final CatalogueSearchSnapshot? names = await repository.search(repository.parse('alder d'), isCurrent: () => true);
      expect(names!.rows, isNotEmpty);
      expect(names.rows.every((CatalogueSearchRow r) => r.kind != CatalogueMatchKind.typo), isTrue);
      expect(names.suggestions, isEmpty);
      final CatalogueSearchSnapshot? typo = await repository.search(repository.parse('alder dusk cluser'), isCurrent: () => true);
      expect(typo!.rows, isEmpty);
      expect(typo.suggestions, isNotEmpty);
      expect(typo.suggestions.every((CatalogueSearchSuggestion s) => !s.digitChange && !s.opensAutomatically), isTrue);
      // the name portions claim no scope of their own: whatever they answer, they never say the whole catalogue was searched
      expect(typo.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == kCataloguePortionsSourceId).complete, isFalse);
      expect(wire.asked, isEmpty);
    });

    test('what the rest of the search already transferred is subtracted from the portion budget', () async {
      final ({Directory root, Directory bucket}) w = _setup(_bucketOne, 'shared');
      origin = _Origin(w.bucket);
      portions = CataloguePrefixLocalSource(store: _store(w.root, origin));
      await portions.warm();
      origin.reset();
      final _Spender spender = _Spender(CatalogueSearchLimits.maxTransferBytes - 5);
      final CatalogueSearchRepository repository = CatalogueSearchRepository(locals: <CatalogueLocalSource>[spender, portions]);
      final CatalogueSearchSnapshot? snapshot = await repository.search(repository.parse('alder d'), isCurrent: () => true);
      expect(origin.reads, 0);
      expect(snapshot!.truncated, isTrue);
    });
  });
}

/// A stand-in for the installed exact lookup: required for a designation, decides the exact identity and, being a
/// partial index, can never prove an absence.
final class _Fixed extends CatalogueLocalSource {
  @override
  String get id => 'exact_lookup';

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  bool decidesExact(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) => catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);

  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async =>
      catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);
}

/// A discovery transport that records every request. Nothing is cleared in these tests, so it must stay empty.
final class _Wire implements IDiscoveryProviderTransport {
  final List<Uri> asked = <Uri>[];

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> discover(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
    required Future<void> abortTrigger,
    void Function(int status)? onStatus,
  }) async {
    asked.add(uri);
    return OrbitHttpResponse(200, body: Uint8List(0));
  }
}

/// A local source that reports it already transferred [bytes], as a network adapter's answer would.
final class _Spender extends CatalogueLocalSource {
  _Spender(this.bytes);

  final int bytes;

  @override
  String get id => 'spender';

  @override
  bool requiredFor(CatalogueSearchQuery query) => false;

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) => catalogueSourceStatus(id, query, CatalogueSourceState.pending);

  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async =>
      CatalogueSearchSourceResult(
          sourceId: id, state: CatalogueSourceState.noMatch, mode: query.mode, queryKey: query.aliasKey, bytes: bytes);
}
