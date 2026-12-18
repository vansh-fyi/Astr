# Catalogue build reproduction (Phase 15)

Status: Phase 15, plan 03. This page describes only what ships today: the restartable source
pipeline `scripts/catalogue_release_pipeline.py`, driven by `python3 scripts/catalogue_release.py run`.
The release it writes uses the format in [the pack format](catalogue-pack-format.md); the lifecycle
rules behind it are in [the catalogue specification](catalogue-spec.md), sections 7 and 8.

Nothing here has run against a real source. The only inputs exercised so far are synthetic files in
the real OpenNGC shape, and every release they produce is stamped `fixture` and `cleared: false`. The
pipeline makes no network request: the owner stages the input files, and the pipeline copies them.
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
for test runs only.

## Declared coverage

The declared coverage is a hand-approved JSON document: the source release, the counts (`raw_rows`,
`accepted`, `duplicate_redirects`, `excluded`, `quarantined`), the alias count, and the membership of
each set by stable source key. Its fingerprint is the SHA-256 of that document alone, so it never
depends on what a run observed. Reconcile compares counts and membership, so a document with the right
totals but the wrong members is refused. A mismatch writes a `reconciliation.json` with
`acknowledged: false` and the problem codes; nothing downstream may treat that release as reconciled.

## Not run

No real OpenNGC or bright-star build has run: the owner has not staged the inputs
(`/tmp/astr-d0` is absent). No call was made to any production Worker, R2 bucket or D1 database.
