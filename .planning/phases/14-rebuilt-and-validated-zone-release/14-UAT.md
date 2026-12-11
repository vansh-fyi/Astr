---
status: diagnosed
phase: 14-rebuilt-and-validated-zone-release
source: [14-VERIFICATION.md]
started: 2026-12-11T00:00:00Z
updated: 2026-12-11T12:00:49.437Z
---

## Current Test

[testing complete]

## Tests

### 1. Website visual review of the zone pages
expected: /zone-scale, /light-pollution and /offline read correctly at desktop width and about 500 px; tables render and stack; historical tables labelled; measured limits and the "not adopted" verdict stated.
result: pass

### 2. Launch decision on the D-04 fallback dataset
expected: Owner rules whether zr-20261210-legacy-1 (legacy ladder, nine zones, calibrated chain not adopted; RMSE 1.015 vs 1.0125 for the replaced release, exact and within-one improved) is the launch dataset, and docs/execution-readiness.md (B3) and docs/next-steps.md are updated to match, since they still say a failed validation blocks launch.
result: issue
reported: "i would actually love to simply state what we have and how we calculated it. I checked the docs and found that it is presenting our journey. ijusst want it to show what is out there. plain and simple."
severity: major

### 3. Release tooling overwrite risks (CR-01, CR-02)
expected: scripts/upload_to_r2.py refuses to overwrite an existing release object (conditional PUT / manifest r2Etag check) and build_zone_release.py publish refuses an existing release id; or the owner accepts the risk in writing. Must be resolved before the next upload or publish.
result: issue
reported: "fix it"
severity: major

## Summary

total: 3
passed: 1
issues: 2
pending: 0
skipped: 0
blocked: 0

## Gaps

- gap_id: G-14-2
  truth: "The live zone dataset (zr-20261210-legacy-1) is the launch dataset, and the docs and website zone pages state plainly what is live and how it is calculated, without narrating the history (calibration attempt, preregistration rounds, superseded releases). docs/execution-readiness.md (B3) and docs/next-steps.md agree with this."
  status: failed
  reason: "User reported: i would actually love to simply state what we have and how we calculated it. I checked the docs and found that it is presenting our journey. ijusst want it to show what is out there. plain and simple."
  severity: major
  test: 2
  root_cause: "The Phase 14 documentation plans (14-19, 14-20) wrote the zone pages as an evidence record of the phase: they narrate the ten-zone proposal, the preregistration rounds, the 2024 round, the held-out adoption verdict, the superseded legacy-unversioned release and the 2026-06-14 legacy run. The owner wants reference documentation of the live release only. Separately, the launch gate docs were never updated after D-04, so they still say a failed validation blocks launch and that shipping the legacy chain is not an option."
  artifacts:
    - path: "website/content/zone-scale.mdx"
      issue: "Sections Ten-zone proposal, Preregistration, Held-out result and adoption, The selected profile narrate the process rather than describe the live scale"
    - path: "website/content/light-pollution.mdx"
      issue: "Sections The three failures of the legacy run and The legacy run of 2026-06-14 (historical) are history"
    - path: "website/content/offline.mdx"
      issue: "References to previous/legacy releases and the fallback narrative"
    - path: "docs/astr_zone_scale.md"
      issue: "5.1 titled 'the D-04 fallback'; 5.2 previous release (historical); 5.3 calibrated chain not adopted; section 7 is the executed protocol; 'Ten-zone proposal (not adopted)'"
    - path: "docs/skyglow_propagation.md"
      issue: "'The calibrated kernel (measured, not adopted)' and 'Historical: the legacy pipeline' sections"
    - path: "docs/execution-readiness.md"
      issue: "B3 row and line 55 say a failed validation blocks release and never authorises legacy-only launch"
    - path: "docs/next-steps.md"
      issue: "Owner decision 2026-10-11 says shipping the legacy chain first is no longer a launch option; not reconciled with D-04"
    - path: "scripts/test_zone_docs_consistency.py, website/scripts/check-docs.mjs"
      issue: "Consistency checks assert the presence of the not-adopted verdict and historical tables; they must be updated to the new content contract"
  missing:
    - "Rewrite the zone pages (website first, then docs mirrors) to state only what is live: the release id, its input data, how a zone is calculated (direct term, scatter, near-field, ratio, ladder), the nine-zone scale and its sources, the measured accuracy of the live release and its stated limits (zones 7-9 not validated, untested elevation and LED blue response), and the edge cases"
    - "Remove the journey: ten-zone proposal, preregistration rounds, 2024 round, adoption verdict narrative, calibrated chain, previous-release and 2026-06-14 run sections. The evidence JSON files under docs/data/zones/ stay as the record and may be linked once as source data"
    - "Record the owner launch decision (2026-12-11): zr-20261210-legacy-1 is the launch zone dataset; update docs/execution-readiness.md B3 and docs/next-steps.md to match"
    - "Update the docs consistency checks to the new content contract; keep the mirror sync and provenance hash checks"
  debug_session: "inline diagnosis during /gsd-verify-work 14 (2026-12-11)"

- gap_id: G-14-3
  truth: "scripts/upload_to_r2.py refuses to overwrite an existing release object (manifest r2Etag check plus a conditional PUT), and build_zone_release.py publish refuses an existing release id (release dir, Worker bundle or manifest already present), so neither the active release nor the rollback target can be overwritten."
  status: failed
  reason: "User reported: fix it (owner chose to fix CR-01 and CR-02 rather than accept the risk)"
  severity: major
  test: 3
  root_cause: "Release immutability (D-14) is not enforced by the tooling. upload_release in scripts/upload_to_r2.py writes releases/<id>/zones.bin with an unconditional put_object / multipart upload and never checks the manifest r2Etag or whether the key exists; its default 64 MiB multipart produces a different etag than the bundled single-PUT etag, so a re-upload of identical bytes breaks the Worker's etagMatches read (503 release_mismatch). publish() in scripts/build_zone_release.py only validates the release id format, then os.replace()s zones.bin, rewrites the Worker bundle with etag null and overwrites docs/data/zones/releases/<id>.json with r2Etag None (503 release_unverified once deployed); the rollback target legacy-unversioned can be overwritten the same way."
  artifacts:
    - path: "scripts/upload_to_r2.py"
      issue: "upload_release (about lines 146-170): no existence or r2Etag check, unconditional PUT"
    - path: "scripts/build_zone_release.py"
      issue: "publish (about lines 1675-1742): no check for an existing release dir, bundle or manifest"
    - path: "scripts/zone_release_format.py"
      issue: "write_bundle (about lines 131-154) writes etag null over an existing bundle"
  missing:
    - "upload_to_r2.py: refuse when the manifest already records r2Etag for the id, and make the write conditional (If-None-Match: * on PUT and on multipart completion) so an existing object is never replaced"
    - "build_zone_release.py publish: refuse when RELEASE_ROOT/<id>, BUNDLE_ROOT/<id> or docs/data/zones/releases/<id>.json exists; never allow legacy-unversioned as a target"
    - "Tests proving both refusals, with no production calls (fake S3 client); update the R2 setup docs to say a release id is single-use"
  debug_session: "inline diagnosis during /gsd-verify-work 14 from 14-REVIEW.md CR-01 and CR-02 (2026-12-11)"
