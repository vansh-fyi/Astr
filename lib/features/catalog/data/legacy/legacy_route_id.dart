import '../../domain/identity/object_id.dart';
import 'legacy_id_table.dart';

/// Maps a catalogue route parameter to the key the current seed repository
/// understands (D-09).
///
/// The `/catalog/:objectId` path keeps accepting legacy slugs such as
/// `sirius`, and now also accepts the canonical Astr ID of any seed-backed
/// object. Only text that parses with the strict [ObjectId] rules is treated as
/// a canonical ID; it is replaced by the seed slug the table binds to it.
///
/// Everything else is returned unchanged, so the repository's own validation
/// still applies: legacy slugs, whitespace, path-like text, lowercase copies of
/// an ID, an ID the table never minted, and an ID with no seed slug (Polaris,
/// whose only source is the SQLite file). The repository then answers missing
/// coverage, never a confirmed absence.
///
/// This goes away when the real catalogue replaces the seed (Phase 18).
String routeObjectKey(String parameter, {LegacyIdTable? table}) {
  final ObjectId? id = ObjectId.tryParse(parameter);
  if (id == null) return parameter;
  return (table ?? LegacyIdTable.genesis).seedSlugFor(id) ?? parameter;
}
