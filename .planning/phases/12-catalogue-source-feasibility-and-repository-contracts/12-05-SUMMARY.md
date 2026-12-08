---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "05"
subsystem: catalogue-identity
tags: [python, identity-ledger, hash-chain, one-way-decision]
status: complete

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-02 ObjectId codec and identity vectors
provides:
  - "scripts/catalogue_id_ledger.py: --propose, --table, --check, --commit-proposal, repository inventory reader"
  - "docs/data/catalogue-id-ledger.jsonl: owner-approved genesis ledger, 49 hash-chained lines, 34 canonical objects"
  - "docs/data/catalogue-id-decisions.json: scope_model two-scope, ledger head hash, id_shape"
affects: [12-08, 12-10, 12-12, 12-13, 12-14, phase-15]

requirements-completed: ["CAT-02"]

actuals:
  tokens: 12000
  tasks: 3
  commits: 2

plan_head_before: 5115d96b70523e4d9f4fc7f3aeb89fb3074333e7
plan_head_after: 8045dff1f79a49803cfb03af71b27f310f7d0c80

tech-stack:
  added: []
  patterns:
    - "Append-only hash-chained JSONL ledger; each line carries the SHA-256 of the previous line's bytes"
    - "Proposal generated outside the repository, owner-approved, then committed byte for byte"

key-files:
  created:
    - docs/data/catalogue-id-ledger.jsonl
    - docs/data/catalogue-id-decisions.json
    - scripts/catalogue_id_ledger.py
  modified: []

key-decisions:
  - "Scope model two-scope: devices mint scope-1 IDs for live-only objects; hosted scope-0 IDs are builder-minted only"
  - "Ledger committed byte for byte from the approved proposal; commit refuses any non-prefix rewrite and any scope model change"

duration: continuation (task 3 only)
completed: 2026-12-07
---

# Phase 12 Plan 05: Genesis identity ledger Summary

Hash-chained, append-only genesis ledger of 34 canonical objects (49 lines: 34 mint, 15 bind) committed only after the owner approved the table and the two-scope model, with a tool that refuses any rewrite.

Decision: approve-two-scope (owner reply: "Okay sounds good", given to the orchestrator in response to its recommendation of approve-two-scope). No amendments requested; the table was approved as proposed.

Ledger head SHA-256: `909af1b295eef3aea6da0e28182f4a1ebc8129fe52031bc62ff5424cdbac9dcf` (49 lines, approved_on 2026-12-07).

## Accomplishments

- Task 1 (tracer, a160f03): inventory reader, mint rules (62 random bits via `secrets.randbits`, zero, 1FXT and duplicate rejection), idempotent `--propose`, `--table`, `--check`.
- Task 2: blocking-human decision resolved by the owner (above). Nothing was committed before the reply.
- Task 3 (8045dff): `--commit-proposal` implemented and run. It refuses a failing proposal, a destination ledger that is not a byte prefix of the proposal, a proposal inside the repository, and any change to the recorded scope model. It writes the ledger and the decision record.

## Files

- `scripts/catalogue_id_ledger.py` (modified in Task 3; created in Task 1)
- `docs/data/catalogue-id-ledger.jsonl` (created, force-added because `.gitignore` ignores `docs/data/*`)
- `docs/data/catalogue-id-decisions.json` (created, force-added); `.gitignore` was not edited

## Checks actually run

- `--commit-proposal /tmp/astr-d0/genesis-proposal.jsonl`: committed 49 lines; the committed ledger is byte-identical to the approved proposal (`cmp`).
- `--check --ledger docs/data/catalogue-id-ledger.jsonl`: `ok   id ledger (49 lines)`.
- `python3 scripts/catalogue_identity_check.py --check`: ok.
- No ledger id starts with 1FXT and the ledger ids are disjoint from the vectors fixture ids (checked directly).
- Refusal demonstrated once: a second, freshly minted proposal was refused with `FAIL id ledger: refusing to commit: the repository ledger is not a byte prefix of this proposal (the ledger is append-only and is never rewritten)`, exit 1. A re-run with `--scope-model hosted-only` was refused with `refusing to change the recorded scope model 'two-scope'`, exit 1. The ledger was byte-identical afterwards.
- `git diff --check` on the script: clean. `git show --stat HEAD` lists only the three files.
- Task 1 checks (idempotent re-propose, 34 mint and 15 bind, repository-path refusal) were run by the earlier agent and not redone here; `--check` on the proposal was re-run and passed.

## Deviations from Plan

None to the plan's content. Two small additions to the tool: `--scope-model` (default `two-scope`, the owner's choice) and `--approved-on` (default today) flags on `--commit-proposal`, so the decision record is written from the owner's option rather than hardcoded. The default exists because the plan's verify command passes no flag.

**Total deviations:** 0 auto-fixed.

## Known Stubs

None.

## Threat Flags

None. No network request, no production endpoint, no package installed.

## Notes

- `commit_docs` is false, so nothing under `.planning/` was committed.
- Owner's uncommitted edits (`.gitignore`, `docs/*.md`, gradle wrapper) were not touched or staged.
- Optional follow-up for plan 12-15 handoff: owner may add allowlist entries for the two `docs/data/` files in `.gitignore`.

## Self-Check: PASSED

Created files exist, commits a160f03 and 8045dff are ancestors of HEAD, and the three plan verifications pass.
