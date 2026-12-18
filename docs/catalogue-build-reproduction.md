# Catalogue build reproduction (Phase 15)

Status: Phase 15, plan 03. This page describes only what ships today: the restartable source
pipeline `scripts/catalogue_release_pipeline.py`, driven by `python3 scripts/catalogue_release.py`
(`run`, `sources`, `declare`, `propose-ids`).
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

## Real source evidence

None recorded. `RealSourceEvidence` in `scripts/test_catalogue_release.py` runs the pinned OpenNGC files
through `fetch` to `resolve` and compares the row counts with `docs/data/catalogue-core-probe.json`
(14,033 rows, 10 NonEx), but it skips unless the owner has staged the files with the commands in
`scripts/catalogue_core_probe.py --help` under `${ASTR_D0_INPUTS:-/tmp/astr-d0}`. On the day this plan
ran, that directory was absent, so the test was skipped and no real count is claimed. The bright-star
file has never been supplied. A real build would also need a declared coverage with the full
membership, which `declare` proposes from a finished run for a person to review.

## Not run

No real OpenNGC or bright-star build has run. No call was made to any production Worker, R2 bucket or
D1 database. The Dart reader has only read releases with one row per block; a pipeline release with
larger blocks has not been read by it yet.
