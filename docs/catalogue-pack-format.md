# Catalogue release and pack format (v1)

Status: Phase 15, plans 01 to 07. This page describes only what ships today: the Python builder
`scripts/catalogue_release.py`, its source pipeline (`catalogue_release_pipeline.py`) and guarded
local publication (`catalogue_release_publish.py`), the Dart reader and installer under
`lib/features/catalog/data/artifacts/`, the owned Recents and payload caches under
`lib/features/catalog/data/owned_cache/`, and the shared vectors in
`docs/data/catalogue-release-vectors.json`. Everything the later plans add is listed under
[Pending expansion](#pending-expansion) and is not claimed here. The lifecycle rules this format
serves are in [the catalogue specification](catalogue-spec.md), sections 7 and 8.

Nothing here has run against a real source or a real bucket. The only release the builder writes is a
synthetic fixture that is stamped `fixture` and `cleared: false`, and `publish-local` writes only into
a directory that carries a fake-bucket marker. All sizes and caps below are unmeasured proposals, not
device-qualified budgets.

## Release layout

A release is one immutable directory. A bucket holds many of them and one small pointer file.

```text
pointer.json                         the bucket pointer, replaced last
releases/<release_id>/
  manifest.json                      the only file that describes the others
  core/detail.blocks                 identity records, plus detail for objects the core holds
  core/detail.fences.json            first key, offset, length, rows and SHA-256 of every block
  index/alias.blocks                 alias rows sorted by (namespace, key, id)
  index/alias.fences.json
  packs/<pack_id>/detail.blocks      optional depth for objects whose detail lives in a pack
  packs/<pack_id>/detail.fences.json
```

On a device the same release is installed under `catalogue/releases/<release_id>/` inside the platform
application-support directory, beside `catalogue/active.json` (the active pointer) and
`catalogue/staging/` (in-flight installs). The bundled engine database and every Hive box are separate
and untouched.

## Canonical encoding

Every JSON document the builder writes (manifest, fences, pointer, block rows) is canonical UTF-8:
object keys sorted by their UTF-8 bytes, no whitespace, strings escaped only where JSON requires it
(`"`, `\`, and control characters below U+0020, with `\n \r \t \b \f` short forms and lower-case
`\u00xx` otherwise). Python writes it with `json.dumps(sort_keys=True, separators=(",", ":"),
ensure_ascii=False)`. Dart's `canonicalJsonBytes` produces the same bytes and refuses a number with a
fraction. Block rows may carry decimal numbers (magnitude, right ascension); they are hashed as the
bytes the builder wrote and are never re-encoded by the app.

Hashes are lower-case hexadecimal SHA-256 over the stored bytes. They prove a file is the one the
manifest names. They do not prove who wrote the manifest: the pointer's manifest hash comes from the
same bucket, so a signature would be a separate, pending mechanism.

## Manifest

| Field | Meaning |
| --- | --- |
| `format` | Always `astr-catalogue-release`. |
| `schema_version` | Manifest schema; this client reads `1` only. |
| `release_id` | Lower-case id, `[a-z0-9][a-z0-9._-]{0,63}`. Names the directory. Never reused. |
| `identity_version` | Version of the identity record shape; `1`. |
| `normaliser_version` | The alias key normaliser the index was built with; `alias-1`. |
| `supported_client` | `{min, max}`, inclusive range of catalogue client formats. This build is client format `1`. |
| `encoding` | How stored bytes become installed bytes. Only `identity` exists. |
| `created_at` | UTC time supplied to the builder, `YYYY-MM-DDTHH:MM:SSZ`. Because it is an input, the same inputs and time give identical bytes. It also orders releases: a staged rollback to a later `created_at` is refused. |
| `content` | Counts of objects, aliases and packs. Informational. |
| `coverage` | What the release claims to cover: `scope`, `complete`, `objects`, `aliases`, `with_detail_in_core`, per-pack object counts, `known_gaps`. A release is never presumed complete. |
| `sizes` | `stored_bytes` and `installed_bytes`; must equal the inventory sums. |
| `inventory` | One entry per file: `role`, `path`, `length` (stored), `installed_length`, `sha256` and, for pack files, `pack`. |
| `packs` | Per pack: `pack_id`, `optional`, `requires` (`core` or other pack ids), `objects`, `stored_bytes`, `installed_bytes`. |
| `sources` | Per source: `id`, `release`, `cleared`, `fixture`, `dry_run`, `licence`, `attribution`. Licence and attribution travel with the release so a term cannot be stripped. |
| `publishable` | May be `true` only when every source is cleared and none is a fixture or dry run. |

Roles: `core_detail_blocks`, `core_detail_fences`, `alias_blocks`, `alias_fences` (each exactly once, no
pack) and `pack_detail_blocks`, `pack_detail_fences` (once per pack).

### Validation order and reason codes

Both decoders check in this order and return the first failing code. The codes are the wire strings in
the vectors.

1. Not an object: `malformed`. 2. `format`: `wrong_format`. 3. `schema_version`: `unsupported_schema`.
4. `release_id`: `bad_release_id`. 5. `identity_version`: `malformed` if not an integer,
`unsupported_identity_version` if not `1`. 6. `normaliser_version`: `malformed`, then
`unsupported_normaliser`. 7. `supported_client`: `malformed`, `bad_client_bounds` (min above max),
`client_incompatible`. 8. `encoding`: `malformed`, `unsupported_encoding`. 9. `created_at`: `malformed`.
10. Each inventory entry in order: `bad_path`, `bad_hash`, `bad_length`, `unknown_role`, `malformed`.
11. `duplicate_path`, then `duplicate_role`, then `missing_role`. 12. Packs: `malformed`,
`unknown_pack`, `pack_without_files`, `dependency_missing`, `dependency_cycle`, `size_mismatch`.
13. Release `sizes`: `malformed`, `size_mismatch`. 14. `coverage`: `bad_coverage`. 15. `sources`:
`bad_source`. 16. `publishable`: `malformed`, `uncleared_publishable`.

A path is valid when it is non-empty, at most 160 UTF-8 bytes, at most six segments, and every segment
matches `[A-Za-z0-9][A-Za-z0-9._-]{0,63}`. That rules out absolute paths, `.`, `..`, empty segments,
backslashes, control characters and non-ASCII text. A length is valid between 0 and 256 MiB (proposal).

## Alias keys: normaliser `alias-1`

A key is what a lookup compares inside one namespace. `normalise_alias_key` (Python) and
`normaliseAliasKey` (Dart) implement the same rules:

- `legacy_*` namespaces keep their text exactly. They match retired tables byte for byte.
- `name`: fold ASCII `A-Z` to lower case, collapse runs of ASCII whitespace (space, tab, line feed,
  carriage return, form feed, vertical tab) to one space, trim the ends.
- every other namespace is a designation: drop ASCII whitespace, upper-case ASCII, and when the result
  is letters, digits, letters (`M031`, `NGC0224A`) strip leading zeros from the digits.

Only ASCII is folded. Non-ASCII code points are kept as written, so `ÜNÏCODE` becomes `ÜnÏcode`, a
precomposed `é` and `e` plus a combining accent stay two different keys, and a no-break space is not
whitespace. This is deliberate: Unicode normalisation and case folding need data tables that Dart does
not ship, and a half-implemented fold would disagree between the two languages. Full Unicode folding is
a later normaliser version. The same text in two namespaces is two keys (`name` `NGC 224` is
`ngc 224`, `ngc` `NGC 224` is `NGC224`). This normaliser is not the routing probe's `normalise` in
`scripts/astr_catalogue_paths.py`, which classifies designations for path selection.

Index rows and fences are ordered by UTF-8 bytes, not by Dart's UTF-16 string order, so every language
agrees on position.

## Blocks and fences

Blocks are runs of newline-terminated canonical JSON rows in one file, sorted by key. The fence file
lists every block: `first` key, `offset`, `length`, `rows`, `sha256`. A reader binary-searches the
fences, reads exactly that byte range, checks its length and hash, and only then decodes it. No lookup
decodes the whole catalogue. A block may not exceed 64 KiB (proposal). The fixture uses one row per core
block and two per alias block so the fences are exercised.

- Core row: `id`, `family`, `name`, `record_version`, `aliases` (`ns`, `text`, `key`), `pack` (null or
  the pack that holds the detail) and, when the core holds the detail, `detail` (`type`, `magnitude`,
  `ra`, `dec`).
- Pack row: `id` and `detail`.
- Alias row: `ns`, `key`, `id`, `text`.

## Lookup cursors

A page that stops early returns a cursor naming the release, the normaliser version, the namespace and
key it was issued for, and the block and row to resume at. The token is the cursor as canonical JSON in
unpadded URL-safe base64 (at most 512 characters). Reading it checks, in order: it is a canonical token
(`malformed`), the release (`wrong_release`), the normaliser (`wrong_normaliser`), then the scope
(`wrong_scope`). A page returns at most 50 rows (the existing candidate cap) and reads at most 100 KiB of
block bytes (proposal); beyond either it returns a cursor and `truncated`.

## Bucket pointer and install

`pointer.json` is `{format: "astr-catalogue-pointer", schema_version, release_id, manifest_path,
manifest_sha256}`. The builder's `publish-local` verifies the release, copies it to
`releases/<release_id>/` through a partial directory renamed into place, and replaces the pointer last
with an atomic rename. A release id that already exists is refused.

The installer takes an explicit byte source (nothing downloads at startup), reads the pointer, checks the
manifest against the pointer's hash and decodes it. A source can also stream from a byte offset, which is
how a resumed file asks only for the bytes after its verified prefix.

## Device install, candidate and confirmation

On the device `catalogue/active.json` has three slots, replaced whole by a flushed temp file renamed over
it (schema 2; the plan 01 single-release pointer still reads as an active release):

| Slot | Meaning |
| --- | --- |
| `active` | The only release reads serve. Always one whose core opened once (`confirmed_at`). |
| `candidate` | Staged, validated and renamed into `releases/<id>/`, but its core has not opened. Never served. |
| `previous` | The release a confirmation replaced, kept until pruning. |

Each slot records the release id, the manifest hash, the install time and the packs installed.

1. **Space.** Before any byte is written the installer asks the platform for free bytes on the app-support
   volume (`astr/catalogue_storage`: Android `StatFs.availableBytes`, iOS volume available capacity) and
   needs the bytes still to write, plus a 4 MiB streaming workspace, plus a margin of 10 percent (at least
   8 MiB). Too little is `lowDisk`. A platform that cannot answer is `spaceUnknown`. Both are typed
   refusals; they delete nothing, and the active release and the bundled catalogue stay readable.
2. **Staging.** `staging/<release>.<manifest hash>.<pack choice>/` receives each file as `<path>.part`,
   flushed as it grows and after the first chunk. A stream longer than the declared length is refused
   before it writes past it. A volume that fills mid-write is `lowDisk`. A failed source or full volume
   keeps the verified prefix; a hash, length or validation failure deletes the staging directory.
3. **Resume.** A later install resumes only a staging directory whose manifest is byte-identical to the one
   it is installing and whose pack choice is the same. A partial file is reconciled by hashing its prefix
   locally and requesting the bytes after it; a finished file is reverified; a partial file longer than its
   declared length is discarded; any other staging directory is abandoned.
4. **Validate and place.** The staged tree is opened as a reader (manifest hash, schema, client range, pack
   dependency graph, file lengths, fence hashes, first core block), renamed to its immutable release
   directory on the same volume, and recorded as the candidate. A pack whose own dependency is not
   installed makes a release unreadable, so a lookup never sees core, index and packs from different states.
5. **Confirm.** The next read, or an install with `confirmNow`, opens the candidate's core. Only then is the
   pointer replaced so the candidate is active and the former active is previous. Confirmation is one
   pointer write; pruning is a separate step after it.
6. **Prune.** The previous release is cleared from the pointer, then its directory is deleted, unless the
   installer was told to retain it or a reader holds a lease on it. A pinned release is deleted when its
   last lease closes. Pins are in-process.
7. **Stale.** A candidate that cannot open leaves the active release serving, with envelopes marked stale
   and carrying the active release's own provenance. Nothing is deleted. The candidate is tried again on the
   next start; a newer install replaces it.
8. **Carrying packs.** An install with no explicit pack choice carries over the packs the active release
   holds, where the new manifest still lists them and their dependencies are met. An explicit empty choice
   installs none.

The seams a killed process can leave are `partialDownload`, `stagingComplete`, `stagingValidated`,
`releaseRenamed`, `pointerTempWritten`, `pointerSwapped`, `coreOpened`, `confirmTempWritten`, `confirmed`,
`prunePointerCleared` and `pruned`. A fresh process runs one recovery pass before its first read: it deletes
leftover pointer temp files, release directories no slot names and no reader pins, moved-aside packs,
spent or 14-day-old staging, drops a candidate whose directory is gone, and rewrites a pack list that
disagrees with the files. It deletes no release while the pointer is unreadable. An unreadable pointer is
rebuilt from the release directories that open (one or two: the newest becomes active, the other the previous
release) and nothing is pruned in that pass; a pointer written by a newer build, or three or more openable
releases, are left alone. An install never replaces an unreadable pointer while any release could depend on it:
it refuses with `storageFailed` instead. Tests kill a host Dart child
with SIGKILL at each of these seams (`test/features/catalog/data/artifacts/catalogue_crash_worker.dart`),
reopen the root in a new process and finish the install in another.

Pack lifecycle on a device:

- **Install a pack** into the active release only from the source that published that exact release
  (`releaseMismatch` otherwise). Its dependencies come with it, placed first. Each pack directory is
  renamed into the release whole, so a reader sees a pack complete or not at all.
- **Remove a pack** by moving its directory aside, then updating the pointer, then deleting the bytes. It is
  refused while another installed pack needs it (`packRequired`) or while a reader holds the release
  (`readersActive`). The identity rows and alias index live in the core, so the pack's objects still
  resolve and answer missing coverage with the release and the pack named; saved references and identity
  notes are never touched.
- **Roll back** by switching the pointer to the previous release while it still exists and opens
  (`switched`). When it has been pruned, or does not open, an older verified release is staged from a
  source whose pointer names it and activated only after its core opens (`staged`). With neither a
  previous release nor a source the rollback is refused (`noRollbackTarget`) and nothing changes.
  Release order is the manifest `created_at`, whose fixed UTC form makes text order time order. A staged
  rollback whose release is strictly later than the active release is not a rollback: it is refused
  (`rollbackNotOlder`) before anything is downloaded or changed, and the active release keeps serving. An
  equal time is allowed. When the active release's manifest cannot be read, no order is known and the
  check is skipped, so a damaged release can always be rolled away from. The source is read once for the
  check and again by the install; a release that has turned newer in between is discarded and refused the
  same way. Switching back drops a staged but unconfirmed candidate on purpose (keeping it would let the
  next read re-activate the release just rolled away from) and names it in `droppedCandidateId`. A staged
  rollback that replaces a different waiting candidate reports it the same way.

Not covered by this format: a pack that owns the only alias-index segment. In v1 the alias index is a core
file (`alias_blocks` exactly once, no pack), so removing a pack cannot remove discoverability. A pack-owned
index would need a new file role and its own missing-coverage rule for discoverability; that is named
under [Pending expansion](#pending-expansion).

## Reading, provenance and fallback

The reader checks the manifest against the active pointer, every file's length, each fence file's hash,
and decodes the first core block as an open-time probe. A failure to open means the release is not used;
the bundled seed answers, exactly as on a first launch with nothing installed.

An installed object is served with provenance naming the release (`release`), the manifest hash (`hash`)
and the install time (`fetchedAt`). An id the release does not list is passed to the bundled seed, whose
answer for an unknown id is missing coverage. No path in this format produces confirmed absence: a
release declares `complete: false` unless a future builder can prove otherwise, and a corrupt, partial or
unreadable release is reported as corrupt or unavailable, never as a miss. When an index entry points at
a pack that is not installed, the identity is kept and the detail is reported as missing coverage with the
release as provenance.

## Reproducing the fixture

```text
python3 scripts/catalogue_release.py build-fixture --out /tmp/astr-fixture/release
python3 scripts/catalogue_release.py publish-local --release /tmp/astr-fixture/release \
  --bucket /tmp/astr-fixture/bucket --create-fake-bucket
python3 scripts/catalogue_release.py verify --release /tmp/astr-fixture/release
python3 -m unittest scripts/test_catalogue_release.py
flutter test --no-pub test/features/catalog/data/artifacts
```

The builder is deterministic: two builds with the same release id and creation time are byte-identical.
The Dart test builds the fixture through the command line, publishes it to a temporary fake bucket,
installs it through the production providers into a temporary support directory, and reads it back.

## Shared vectors

`docs/data/catalogue-release-vectors.json` holds canonical-JSON cases, alias-key cases, valid and invalid
paths, a base manifest with 50 patched variants (each with its expected reason code or `null`), and cursor
tokens. The expected values are written by hand, not generated by either implementation. Python
(`scripts/test_catalogue_release.py`) and Dart
(`test/features/catalog/data/artifacts/catalogue_release_test.dart`) read the same file, so either one
drifting fails its own suite.

## Pending expansion

Named so that nothing above is read as shipped. Build checkpoints, the publish rights guard, rollback and
dry runs, the Recents ledger and payload caps, and `installPack` are shipped and are described elsewhere
in this page or in the catalogue specification.

- Compression or any `encoding` other than `identity`; stored and installed lengths are equal today.
- A signature or other proof of who published a manifest.
- A pack that owns an alias-index segment, with its own discoverability and missing-coverage rule.
- Cross-process pins and directory flushes (Dart exposes none), so a power loss is covered only as far as
  each file and the pointer are flushed before they are renamed; and any device measurement of the
  space numbers or the native free-space calls (Phase 20).
- Prefix, typo and free-text search over the index (Phase 18).
- A real build from OpenNGC or the bright-star catalogue, and any measurement on a named phone.
