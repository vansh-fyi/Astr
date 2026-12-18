# Catalogue build reproduction (Phase 15)

Status: Phase 15, plans 03, 04 and 07. This page describes the restartable source
pipeline `scripts/catalogue_release_pipeline.py`, driven by `python3 scripts/catalogue_release.py`
(`run`, `sources`, `declare`, `propose-ids`), and the publication side `scripts/catalogue_release_publish.py`
(`publish-local`, `rollback-local`, `bucket-status`, `dry-run`), which writes only to a local fake bucket and to
the gitignored scratch root.
The release it writes uses the format in [the pack format](catalogue-pack-format.md); the lifecycle
rules behind it are in [the catalogue specification](catalogue-spec.md), sections 7 and 8.

Nothing here has run against a real source. The only inputs exercised so far are synthetic files in
the real OpenNGC and staged bright-star shapes, and every release they produce is stamped `fixture`
and `cleared: false`. The pipeline makes no network request: the owner stages the input files, and
the pipeline copies them.
Block sizes, the tier rule that puts Messier objects in the core and everything else in a pack, and
every other size here are unmeasured proposals.

## Stages and checkpoints

| Stage | What it does | Sealed outputs |
| --- | --- | --- |
| `fetch` | Copies the declared local input files into a snapshot and checks each against its pin | `snapshot/<source>/<file>`, `snapshot.json` |
| `validate` | Parses every source row; a row that fails is quarantined with its stable key and a reason | `rows.jsonl`, `validation.json` |
| `normalise` | Classifies each row as an object, a duplicate redirect, an exclusion or a quarantine; builds designations and aliases | `records.jsonl` |
| `resolve` | Attaches a stable Astr ID from the ID ledger, then an assignments file, then (test runs only) a deterministic `1FXT` id | `resolved.jsonl` |
| `build` | Writes the immutable release directory through `catalogue_release.build_release` | `release/`, `build-summary.json` |
| `reconcile` | Compares the observed rows, membership and counts with the approved declared coverage | `reconciliation.json` |

Each stage writes into `checkpoints/<stage>/partial`, replaces `checkpoints/<stage>/out` and writes
`marker.json` last. The marker holds the checkpoint key and the SHA-256 of every output file. The key
covers the pipeline and stage versions, the stage's own configuration, the output digests of the stages
it depends on, and the pins, ledger hash, assignments hash and matrix rows it reads. Before reuse the
outputs are hashed again against the marker, so an edited, truncated or half-written checkpoint is
rebuilt. A rebuilt stage that writes the same bytes lets the stages after it be reused.

`run-log.jsonl` in the work directory is the only file with a timestamp. No sealed output depends on
the clock: the release id and creation time come from the configuration.

## Source adapters

Two adapters exist, both for sources the matrix clears (`docs/data/catalogue-source-matrix.json`).

| Adapter | Input | Rules |
| --- | --- | --- |
| `openngc` | `NGC.csv` and `addendum.csv` (semicolon separated), pinned by the probe's SHA-256 values | Dup rows redirect to their target through the NGC, IC or M column (the core probe's rule); NonEx rows are excluded; an object needs a known type, a name, and RA and Dec in range; a duplicated name quarantines every row that carries it |
| `hipparcos-i239` | `bright-stars.csv` with the exact header `hip,ra_deg,dec_deg,vmag`, staged and normalised by the owner | `hip` a positive integer, `ra_deg` in [0, 360), `dec_deg` in [-90, 90], `vmag` a number at most 6.5; a duplicated `hip` quarantines every row that carries it; a wrong header, no rows, or exactly 2,000 rows (a truncated download) fails the whole file |

The bright-star final choice is still the owner's (gate G3), so this adapter carries no approved pin:
a `real` run must supply the pin the owner recorded for the staged file. Every other family in the
matrix (PGC2003, 2MASS XSC, JPL SBDB, CelesTrak, Quaero) has only a named contract in
`SourceAdapter`; asking for one fails with `adapter_declared_only`, and nothing derived from it can be
built here.

A row that breaks a rule is never dropped. It becomes a quarantined record with a reason
(`missing_required:<column>`, `unknown_type:<type>`, `missing_coordinates`, `bad_coordinates`,
`bad_magnitude`, `malformed_row`, `duplicate_source_id`, `dup_target_unresolved:<why>`, `bad_hip`,
`bad_ra`, `bad_dec`, `bad_vmag`, `vmag_out_of_selection`, `no_stable_id`, `identity_<kind>`,
`id_collision`, `alias_collision:<namespace>:<key>`, `redirect_target_unavailable`). Its stable
identifier is `<source key>@<file>:<line>`, or `line:<file>:<line>` when the row has no usable key.
Raw rows are always the sum of accepted objects, duplicate redirects, exclusions and quarantined rows.

Aliases are counted apart from objects. An alias over 128 bytes of text or key is dropped and counted
as `aliases_dropped`; the object stays. A Dup row's designation becomes an alias of the object it
points at, because the release format has no redirect table yet.

## Running it

```text
python3 scripts/catalogue_release.py run --config pipeline.json --work /path/to/work
python3 scripts/catalogue_release.py run --config pipeline.json --work /path/to/work --stop-after normalise
```

Rerun the same command to resume. The command prints which stages were built or reused and the
problems found. It exits 1, and offers no release directory, when the release does not reconcile.

```json
{
  "release_id": "openngc-2026-12-18.1",
  "created_at": "2026-12-18T00:00:00Z",
  "id_policy": "ledger",
  "sources": [
    {"source": "openngc", "inputs_dir": "inputs", "declared_coverage": "openngc-declared.json",
     "run_kind": "real", "pins": {"NGC.csv": "<sha256>", "addendum.csv": "<sha256>"},
     "approved_fingerprint": "<sha256 of the approved declared coverage>"}
  ]
}
```

Relative paths resolve against the config file. `id_policy` `ledger` quarantines any key the ledger and
the assignments file do not hold; `ledger-or-fixture` gives such keys a deterministic `1FXT` id and is
for test runs only. A release that holds any such id is always stamped `fixture`, never `cleared`.

A `real` run is refused unless the matrix marks the source cleared on a built route
(`source_not_eligible`), every input file has a pin (`pins_required`), and the pins are the ones the
adapter approves (`pin_not_approved`). A `fixture` run needs neither and always stamps its source
`fixture: true, cleared: false`.

```text
python3 scripts/catalogue_release.py sources --inputs /path/to/staged/inputs
python3 scripts/catalogue_release.py declare --work /path/to/work --source openngc --out proposal.json
python3 scripts/catalogue_release.py propose-ids --work /path/to/work --out /outside/the/repo/ids.json
```

`sources` prints four separate facts for every matrix source: rights eligibility, whether the adapter
is implemented, local presence of the staged files (absent, partial, present and pinned, present with a
pin mismatch), and the stated terms and the owner's adoption label. Eligible does not mean present, and
present does not mean adopted. `propose-ids` mints stable IDs for objects the ledger lacks, into a file
outside the repository, and a rerun keeps every ID it already minted. Putting IDs in the ledger is the
separate `catalogue_id_ledger.py --commit-proposal` step. `declare` writes what a run observed as a
declaration with `status: proposed`; reconcile refuses it until a person changes it to `approved`.

## Declared coverage

The declared coverage is a hand-approved JSON document: the source release, the counts (`raw_rows`,
`accepted`, `duplicate_redirects`, `excluded`, `quarantined`), the alias count, and the membership of
each set by stable source key. Its fingerprint is the SHA-256 of that document alone, so it never
depends on what a run observed. Reconcile compares counts and membership, so a document with the right
totals but the wrong members is refused. A release is acknowledged only when none of these problems
is found; otherwise `reconciliation.json` carries `acknowledged: false` and the codes, and nothing
downstream may treat that release as reconciled.

| Code | Meaning |
| --- | --- |
| `declared_unreadable`, `declared_changed` | The declaration is missing or malformed, or no longer matches the fingerprint the owner approved |
| `declared_not_approved` | The declaration status is not `approved` |
| `declared_inconsistent` | The declaration's counts disagree with its own membership |
| `release_changed` | The declared source release is not the release the matrix now names; stop for review |
| `count_mismatch`, `membership_mismatch` | Observed counts or members differ from the declaration, per set, with the first differences listed |
| `unexpected_deletions` | Keys of the previous release's accepted set are gone and appear in no set of this one, above `max_deleted_fraction` (default 0.01) |
| `inventory_inconsistent` | The built release no longer verifies, or its manifest counts differ from the observation |

## Publishing to a fake bucket

```text
python3 scripts/catalogue_release.py publish-local --release DIR --bucket BUCKET --create-fake-bucket \
    [--reconciliation work/checkpoints/reconcile/out/reconciliation.json]
python3 scripts/catalogue_release.py rollback-local --bucket BUCKET
python3 scripts/catalogue_release.py bucket-status --bucket BUCKET
```

A fake bucket is a directory with a `.fake-bucket` marker. Nothing here reads a credential or makes a
network request, and no command can write anywhere else. Every check below runs before the bucket is
touched, so a refusal leaves no artifact, pointer, status or lock behind.

**Rights guard.** The guard reads `docs/data/catalogue-source-matrix.json` itself and treats the
manifest's `cleared`, `fixture`, `dry_run` and `publishable` fields as claims. Each source the manifest
names must be in the matrix, with a cleared rights status, a built route (`core` or `static-blocks`), no
unresolved licence chain, established obligations, the matrix's own source release, its exact stated
licence and its exact attribution text, and the stamp must say `cleared: true, fixture: false,
dry_run: false`. Every pack inherits the manifest's whole source list, so one uncleared source behind any
pack refuses the release. The only exemption is the synthetic fixture registry: a release whose sources
are exactly `catalogue_release.FIXTURE_SOURCES` is a test fixture, and only while the matrix has no source
of that id. A fixture stamp on any other source gets no exemption. A release under a dry-run scratch
directory is refused by location, whatever its stamps say. Any other release also needs the pipeline's
`reconciliation.json`: acknowledged, no problems, and bound to this release id and this exact
`manifest.json` hash.

| Code | Refused because |
| --- | --- |
| `source_unknown`, `matrix_uncleared`, `route_not_built` | The source is not in the matrix, is not cleared there, or is not on a built route |
| `licence_chain_unresolved`, `obligations_not_established` | The matrix itself flags the source's upstream licence chain or obligations as unresolved |
| `stamp_not_cleared`, `stamp_dry_run`, `stamp_fixture` | The manifest's own stamp says uncleared, dry run or fixture |
| `release_mismatch`, `licence_mismatch`, `attribution_mismatch`, `attribution_missing` | The manifest's source release, licence or attribution is not the matrix's |
| `duplicate_source`, `no_sources`, `malformed_source` | The source list is not a plain list of distinct sources |
| `dry_run_artifact` | The release sits under `.catalogue-scratch` or a directory marked `.dry-run` |
| `reconciliation_missing`, `reconciliation_unreadable`, `reconciliation_not_acknowledged`, `reconciliation_mismatch` | A source-built release has no usable acknowledged reconciliation for this exact manifest |

**Bucket files.** `releases/<id>/` holds immutable releases. `pointer.json` (unchanged format) is the
single statement of what users get. `status.json` records `active` and `previous` (the known-good
rollback target), `last_attempt` (the newest publish, rollback or failed build, with its outcome and
reason) and `last_success` (the newest one that succeeded) separately, plus `stale`, which is true when
the newest attempt failed or was interrupted while an earlier one succeeded. `intent.json` exists only
while an attempt is between its start and its end.

**Publishing** is: verify the release, apply the guard, take the writer lock, recover, then record the
attempt and its intent, copy to `releases/.<id>.partial`, verify the copy against its own manifest, rename
it to `releases/<id>`, replace `pointer.json` atomically, write the new status and remove the intent. An
identical, unreferenced release left by an interrupted publication is reused; a different release under
an existing id, or the release already served or kept as previous, is `release_exists` and nothing is
overwritten. Nothing deletes a release, so the active and the previous release always stay on disk.
`rollback-local` switches the pointer to the previous release after re-verifying it whole, and the release
switched away from becomes the new previous one.

**Interruption.** The pointer is authoritative. If a writer dies, the next writer (or `bucket-status`,
read-only) decides from the pointer and the intent record whether the attempt finished: when the pointer
names the intent's release and manifest hash, the attempt succeeded and status is completed from it;
otherwise the attempt is recorded as interrupted, the last good release keeps serving, and status is
stale. The writer lock is an operating-system file lock, so a killed writer never leaves the bucket locked.
The tests kill a real child process (`os._exit`, so no cleanup runs) after each of the eight publication
seams and the five rollback seams.

Limits. This is a local rehearsal. It does not model R2's own consistency, partial uploads, or a
storage ceiling, and has no pruning policy: a hosting step would need all three, measured. Locking is POSIX
only. A matrix release string is the only release pin the guard can check on a manifest; the file pins
themselves are checked by the pipeline's `fetch` stage.

## Scratch dry runs

```text
python3 scripts/catalogue_release.py dry-run --name NAME --samples sample.csv
python3 scripts/catalogue_release.py dry-run --name NAME --synthetic-rows 100000 [--replace]
```

A dry run answers "how big and how slow would this be?" for rows that are not cleared to ship. It is not
a build of any catalogue and it produces nothing that can be published.

- **Where.** Output goes to `.catalogue-scratch/<NAME>/`, a root `.gitignore` ignores (`/.catalogue-scratch/`).
  Before it writes anything the command checks, with `git check-ignore`, that git ignores the root, that
  the root and the run directory are real directories and not symlinks, that the name is one plain
  directory name (letters, digits, `.`, `_`, `-`, starting with a letter or digit), and that the run
  directory resolves directly under the root. `--replace` deletes only an earlier dry run it made itself
  (one carrying a `.dry-run` marker), never an unrelated directory.
- **Stamp.** The release's single source is `scale-sample`, stamped `dry_run: true, cleared: false,
  fixture: false`, with `publishable: false` and `coverage.complete: false`. A `.dry-run` marker sits
  beside `release/`. The publication guard refuses it twice over: by location (anything under
  `.catalogue-scratch/` or a directory with that marker, even if someone edits the stamps to say cleared) and by
  stamp (`scale-sample` is not a matrix source, and `dry_run` is set).
- **Input contract.** A local CSV whose header is exactly `key,name,family,ra_deg,dec_deg,magnitude`: one
  object per row, unique non-empty keys (64 bytes at most), a name (128 bytes at most), a family from the
  ledger (`star`, `deepSky`, `solarSystem`, `constellation`), RA in [0, 360), Dec in [-90, 90] and an
  optional magnitude. A broken row fails the whole file. The contract names no catalogue: measuring a
  sample adopts no source, adds no pipeline adapter, and changes nothing in the rights matrix, so PGC2003,
  2MASS XSC, JPL SBDB, CelesTrak and Quaero-derived indexes stay exactly as uncleared as they were. Rows get
  positional test ids in the ledger's reserved `1FXT` range.
- **Metrics.** `metrics.json` and the command's output hold aggregates only: row, object, alias and block
  counts, stored and installed bytes, and elapsed seconds for reading, building and verifying. No row, name,
  key or path is recorded. Every record says `kind: scratch` and `real_source_evidence: false`. A
  scratch metric measures the builder on rows the owner chose; it says nothing about what a real source
  contains, and it is never a substitute for the `RealSourceEvidence` check above.

Scratch measurements, 2026-12-18, one run each on the development Mac, deterministic synthetic rows (not any
catalogue), detail blocks of 32 rows and alias blocks of 64 rows. They are timings of a single run, not a
benchmark, and device performance is unmeasured.

| Rows | Objects | Aliases | Detail + alias blocks | Stored bytes | Build | Verify | Total |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 10,000 | 10,000 | 20,000 | 313 + 313 | 4,661,051 | 0.114 s | 0.005 s | 0.166 s |
| 100,000 | 100,000 | 200,000 | 3,125 + 3,125 | 47,315,151 | 1.306 s | 0.049 s | 1.883 s |

The synthetic rows carry short names and one magnitude each, so real bytes per object will differ. Between
these two runs size and builder time grew in rough proportion to the rows; two points are not a scaling
law. The roughly 470 bytes per object here is not a catalogue size estimate and must not be used as one.

## Real source evidence

**OpenNGC v20260501 remains pending.** The source inventory reported both files absent under
`${ASTR_D0_INPUTS:-/tmp/astr-d0}`. Stage the owner-supplied files with these pins:

| Input | Required SHA-256 |
| --- | --- |
| `NGC.csv` | `840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e` |
| `addendum.csv` | `1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983` |

```sh
export ASTR_D0_INPUTS=/path/to/staged/verified/inputs
python3 scripts/catalogue_release.py sources --inputs "$ASTR_D0_INPUTS"
python3 -m unittest -v scripts.test_catalogue_release.RealSourceEvidence
python3 scripts/catalogue_release.py run --config /outside/repo/openngc.json --work /outside/repo/openngc-work --stop-after resolve
python3 scripts/catalogue_release.py propose-ids --work /outside/repo/openngc-work --out /outside/repo/openngc-ids.json
# Review the proposed IDs, then set the assignments field in openngc.json.
python3 scripts/catalogue_release.py run --config /outside/repo/openngc.json --work /outside/repo/openngc-work --stop-after build
python3 scripts/catalogue_release.py declare --work /outside/repo/openngc-work --source openngc --out /outside/repo/openngc-proposed.json
# Approve the reviewed declaration and add its path and fingerprint to openngc.json.
python3 scripts/catalogue_release.py run --config /outside/repo/openngc.json --work /outside/repo/openngc-work
```

Use the configuration shape above with the two literal pins and local paths. Where the ledger needs
assignments, use the reviewed IDs. Before the last command, supply the approved coverage file and its
fingerprint. The targeted test checks the input through resolve against the historical probe's row totals.
The final command separately checks the approved counts and membership in `reconciliation.json`.

**Bright stars remain pending.** G3 is narrowed. Hipparcos I/239 is the measurement route and the
implemented adapter, with the final choice and adoption still open. No owner-approved input, exact
CSV pin or approved declaration was supplied. If that selection is approved, stage `bright-stars.csv`
with the header above. In the configuration use `source: hipparcos-i239`, `run_kind: real` and
`pins: {"bright-stars.csv": "<owner-approved SHA-256>"}`. Point the config to its own local input and
approved coverage. Run these commands, reviewing the proposed IDs and declaration before the full run:

```sh
python3 scripts/catalogue_release.py run --config /outside/repo/bright-stars.json --work /outside/repo/bright-stars-work --stop-after resolve
python3 scripts/catalogue_release.py propose-ids --work /outside/repo/bright-stars-work --out /outside/repo/bright-stars-ids.json
# Review the proposed IDs, then set the assignments field in bright-stars.json.
python3 scripts/catalogue_release.py run --config /outside/repo/bright-stars.json --work /outside/repo/bright-stars-work --stop-after build
python3 scripts/catalogue_release.py declare --work /outside/repo/bright-stars-work --source hipparcos-i239 --out /outside/repo/bright-stars-proposed.json
# Approve the reviewed declaration and add its path and fingerprint to bright-stars.json.
python3 scripts/catalogue_release.py run --config /outside/repo/bright-stars.json --work /outside/repo/bright-stars-work
```

**Uncleared sample measurements remain pending.** No owner-authorized, lawfully supplied local
sample was identified. Once staged in the format above, run
`python3 scripts/catalogue_release.py dry-run --name OWNER_SAMPLE --samples /path/to/local/sample.csv`.
Report the aggregate counts, bytes and elapsed times only. The earlier two synthetic runs remain
separate scratch measurements.

## Offline fixture lifecycle

The same synthetic lifecycle can run without staged sources or a network:

```sh
python3 -m unittest -v scripts.test_catalogue_release
flutter test --no-pub test/features/catalog/data/artifacts test/features/catalog/data/owned_cache
flutter test --no-pub test/features/catalog/presentation/catalogue_status_example_test.dart
```

The Python suite builds and reconciles fixture adapters and rehearses publication, rollback and
interruption using a fake bucket. The Dart suites install and reopen verified releases and optional
packs, check disk preflight and killed-process recovery, and exercise Hive ownership generation and
late writes. The widget suite uses installed release envelopes and typed install outcomes to verify
the visible recovery behavior, and a complete synthetic lookup to verify confirmed absence.

## Not run

Real OpenNGC, bright-star, and owner-supplied scratch runs are pending the separate inputs above.
Production Worker, R2 and D1 operations were outside this run. D0 remains open with the bucket gate
partial. Production-domain range and cache checks, kill-switch rehearsal, and physical-device
storage, free-space, timing and release qualification remain pending.
