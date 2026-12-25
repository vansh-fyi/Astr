// Dart runner for the shared catalogue path vectors. The designation keys and the
// query routing are the app's own code (lib/features/catalog/domain/identity/
// catalogue_search.dart), not a copy; the availability states and the two-read
// static block lookup are prototype logic ported from scripts/astr_catalogue_paths.py.
// Run from the repository root: dart run scripts/astr_catalogue_paths.dart
// It passes the shared vectors in docs/data/catalogue-paths-vectors.json.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';

const int recordBytes = 36; // id, ra, dec, mag, pmra, pmdec
const int blockBytes = 65520; // 1,820 records
const int blockRows = blockBytes ~/ recordBytes;
const int pageFences = 512; // 4,096 bytes of 64-bit first ids per second-level page

/// Designation grammar: ASCII case and spacing fold, comet fragments stay distinct.
/// This is the production normaliser, not a port.
String normalise(String value) => catalogueNormalise(value);

/// Explicit namespaces route automatically; bare numbers require a choice.
/// This is the production classifier, not a port.
String routeQuery(String value, {Set<String> legacySlugs = const <String>{}}) =>
    CatalogueSearchQuery.parse(value, legacySlugs: legacySlugs).route.wire;

/// Connectivity is carried separately; success alone does not prove coverage.
String availability({required bool online, required bool pending, required bool covered,
                     required bool truncated, required int localHits}) {
  if (pending) return 'pending';
  if (covered && !truncated) return 'complete';
  return localHits > 0 ? 'partial' : 'unavailable';
}

/// Reads `length` bytes of the named file at `offset`: one range request in the app.
typedef Fetch = Uint8List Function(String name, int offset, int length);

class StaticStore {
  StaticStore(this.fetch);
  final Fetch fetch;
  int reads = 0;

  Uint8List read(String name, int offset, int length) {
    reads++;
    return fetch(name, offset, length);
  }
}

int _upperBound(List<int> sorted, int value) {
  int lo = 0;
  int hi = sorted.length;
  while (lo < hi) {
    final int mid = (lo + hi) >> 1;
    if (sorted[mid] <= value) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// Root (held in memory) -> one second-level page -> one data block: two reads.
/// Returns the record index within the data file, or null when the id is absent.
int? lookupId(StaticStore store, List<int> root, int totalRows, int id) {
  final int page = _upperBound(root, id) - 1;
  if (page < 0) return null;
  final int blocks = (totalRows + blockRows - 1) ~/ blockRows;
  final int firstBlock = page * pageFences;
  final int count = blocks - firstBlock < pageFences ? blocks - firstBlock : pageFences;
  final Uint8List raw = store.read('pages.bin', page * pageFences * 8, count * 8);
  if (raw.length != count * 8) throw const FormatException('Incomplete index page');
  final ByteData fenceView = ByteData.sublistView(raw);
  final List<int> fences = <int>[
    for (int i = 0; i < count; i++) fenceView.getUint64(i * 8, Endian.little),
  ];
  final int block = firstBlock + _upperBound(fences, id) - 1;
  final int expectedRows = totalRows - block * blockRows < blockRows ? totalRows - block * blockRows : blockRows;
  final Uint8List data = store.read('data.bin', block * blockBytes, expectedRows * recordBytes);
  if (data.length != expectedRows * recordBytes) throw const FormatException('Incomplete data block');
  final ByteData view = ByteData.sublistView(data);
  // The last block is usually partly full: search only the rows that exist.
  final int inBlock = totalRows - block * blockRows < blockRows ? totalRows - block * blockRows : blockRows;
  int lo = 0;
  int hi = inBlock;
  while (lo < hi) {
    final int mid = (lo + hi) >> 1;
    if (view.getUint64(mid * recordBytes, Endian.little) < id) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo < inBlock && view.getUint64(lo * recordBytes, Endian.little) == id) {
    return block * blockRows + lo;
  }
  return null;
}

void main() {
  final Map<String, dynamic> vectors = jsonDecode(
    File('docs/data/catalogue-paths-vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  for (final dynamic c in vectors['normalise'] as List<dynamic>) {
    final Map<String, dynamic> m = c as Map<String, dynamic>;
    _expect(normalise(m['input'] as String) == m['key'], 'normalise ${m['input']}');
  }
  final Set<String> slugs = <String>{for (final dynamic s in vectors['legacy_slugs'] as List<dynamic>) s as String};
  final LegacyIdTable ledger = LegacyIdTable.genesis;
  for (final String slug in slugs) {
    _expect(ledger.canonicalFor(AliasNamespace.legacySeed, slug) != null, 'legacy slug $slug is in the ledger');
  }
  for (final dynamic c in vectors['queries'] as List<dynamic>) {
    _expect(routeQuery(c['input'] as String, legacySlugs: slugs) == c['route'], 'route $c');
  }
  for (final dynamic c in vectors['search'] as List<dynamic>) {
    final Map<String, dynamic> m = c as Map<String, dynamic>;
    final Map<String, Object?> got = CatalogueSearchQuery.parse(m['input'] as String, legacySlugs: slugs).toVector();
    final Map<String, Object?> want = <String, Object?>{
      for (final MapEntry<String, dynamic> e in m.entries)
        if (e.key != 'input') e.key: e.value,
    };
    _expect(jsonEncode(got) == jsonEncode(want), 'search $m got $got');
  }
  for (final dynamic c in vectors['availability'] as List<dynamic>) {
    final Map<String, dynamic> m = c as Map<String, dynamic>;
    final Map<String, dynamic> input = m['input'] as Map<String, dynamic>;
    _expect(
      availability(online: input['online'] as bool, pending: input['pending'] as bool,
        covered: input['covered'] as bool, truncated: input['truncated'] as bool,
        localHits: input['local_hits'] as int) == m['state'],
      'availability $m',
    );
  }
  final Map<String, dynamic> r = vectors['routing'] as Map<String, dynamic>;
  final int rows = r['rows'] as int;
  final int base = r['base'] as int;
  final int step = r['step'] as int;
  final Uint8List data = Uint8List(((rows + blockRows - 1) ~/ blockRows) * blockBytes);
  final ByteData view = ByteData.sublistView(data);
  final List<int> fences = <int>[];
  for (int i = 0; i < rows; i++) {
    if (i % blockRows == 0) fences.add(base + i * step);
    view.setUint64(i * recordBytes, base + i * step, Endian.little);
  }
  final List<List<int>> pages = <List<int>>[
    for (int i = 0; i < fences.length; i += pageFences)
      fences.sublist(i, i + pageFences < fences.length ? i + pageFences : fences.length),
  ];
  final BytesBuilder pageBytes = BytesBuilder();
  for (final List<int> page in pages) {
    final ByteData b = ByteData(page.length * 8);
    for (int i = 0; i < page.length; i++) {
      b.setUint64(i * 8, page[i], Endian.little);
    }
    pageBytes.add(b.buffer.asUint8List());
  }
  final Uint8List pageFile = pageBytes.toBytes();
  final List<int> root = <int>[for (final List<int> p in pages) p.first];
  final StaticStore store = StaticStore((String name, int offset, int length) {
    final Uint8List file = name == 'data.bin' ? data : pageFile;
    return Uint8List.sublistView(file, offset, offset + length > file.length ? file.length : offset + length);
  });
  for (final dynamic i in r['found'] as List<dynamic>) {
    _expect(lookupId(store, root, rows, base + (i as int) * step) == i, 'found $i');
  }
  for (final dynamic o in r['absent_offsets'] as List<dynamic>) {
    _expect(lookupId(store, root, rows, base + (o as int)) == null, 'absent $o');
  }
  _expect(lookupId(store, root, rows, base + rows * step) == null, 'beyond the end');
  for (final String target in ['pages.bin', 'data.bin']) {
    final StaticStore damaged = StaticStore((name, offset, length) {
      final Uint8List raw = store.read(name, offset, length);
      return name == target ? Uint8List.sublistView(raw, 0, raw.length - 1) : raw;
    });
    bool rejected = false;
    try { lookupId(damaged, root, rows, base + 100 * step); }
    on FormatException { rejected = true; }
    _expect(rejected, 'reject truncated $target');
  }
  stdout.writeln('ok   dart passes the shared vectors (${store.reads} reads)');
}

void _expect(bool condition, String what) {
  if (!condition) {
    stderr.writeln('FAIL $what');
    exit(1);
  }
}
