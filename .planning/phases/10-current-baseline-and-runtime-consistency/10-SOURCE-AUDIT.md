# Phase 10 — Source Coverage Audit

Planning coverage only, 2026-10-31. Implementation/evidence remain pending. All plan numbers below use the `10-` prefix. Generic five-file sizing is exceeded only for explicitly named required parity/test/generated bundles spanning one behavior; splitting authored web/canonical Flutter/app/consumer acceptance would violate D-21. Estimates use calibration factor1, sample_count0, confidence low, not self-rated certainty.

## Goal, requirements and research

| Source | Item | Plans | Status |
|---|---|---|---|
| GOAL | Current-baseline documentation and remaining observer/data-state integration | 01–12 | COVERED |
| REQ | DOC-01 synchronized specs/working React/Flutter/app/source examples | Every implementation slice;12 baseline closure | COVERED |
| REQ | DOC-02 real evidence/scoped separate commits | Every plan verification;12-03 | COVERED |
| REQ | DOC-03 reconcile completed14-plan migration/current edits | 01-02,03,06,12 | COVERED |
| REQ | RUN-01 shared observer/return/fallback/current-time | 01,02,04,05,07,09–11 | COVERED |
| REQ | RUN-02 missing/partial/stale/offline/corrupt truth | 01,02,08–11 | COVERED |
| RESEARCH | Current scientific key before previous-value reuse | 01 tracer;08–11 expansion | COVERED |
| RESEARCH | Typed GPS causes; prompt-time exclusion; durable user choice | 02,04,05 | COVERED |
| RESEARCH | Real bootstrap readiness/router/Terms; optional failure | 06,07 | COVERED |
| RESEARCH | Existing shared components rather than parallel visuals | 01,03,06,08–11 | COVERED |
| RESEARCH | Recovered envelope error clearing and request disposal | 08,10,11 | COVERED |
| RESEARCH | Weather refresh-age versus scientific-usability uncertainty | 08 explicit eligibility/withhold unsupported guidance;12 flagged limit | COVERED |
| RESEARCH | Early account/access/testing prerequisite inventory | 01-02 | COVERED; user-specific access may remain unknown |
| RESEARCH | Exact verification commands, full site sequence, screenshot evidence | Each plan;12-03 full gate | COVERED |
| RESEARCH | Preserve pre-existing edits/JPL/deleted legacy source | Each plan;01/12 reconciliation | COVERED |

## Owner decision traceability

| Decision | Capability | Plans |
|---|---|---|
| D-01 | Five-minute genuine return/current/manual-time and exemptions | 04 |
| D-02 | Bounded acquisition, truthful previous context/manual/last-known | 02,04,07 |
| D-03 | GPS disabled/denial/timeout distinct | 02,05 |
| D-04 | Shared larger GPS dialog/toast refinement, Ignore/Understood | 03,05 |
| D-05 | Ten-minute foreground reminder, recheck/coalescing | 05 |
| D-06 | Durable Ignore until explicit current-location retry | 02 attempt origin,05 policy |
| D-07 | Immediate label and dependent-value loading transition | 01,08–11 |
| D-08 | Independent progressive results | 01,08–11 |
| D-09 | Shared subtle placeholder/static reduced motion/semantics | 01,06,08,09 |
| D-10 | Quiet same-selection usable refresh | 01,08–11 |
| D-11 | Shared token-blue ordinary spinner | 06,07 |
| D-12 | Actual logo/Astr/gradient/fade, no artificial wait | 06,07 |
| D-13 | Separate rotating startup star | 06,07 |
| D-14 | Real-work copy and actual readiness | 06,07 |
| D-15 | Optional failures nonblocking, critical recovery | 07,08–11 |
| D-16 | Local explanation beside available facts | 08–11 |
| D-17 | Withhold invalid dependent verdict, local eligible Retry | 08–11 |
| D-18 | Dedupe/backoff recovery plus local Retry, quiet success | 08–11 |
| D-19 | Unsupported weather leaves selection/astronomy intact | 08,10 |
| D-20 | Repository envelope/provenance distinctions | 02,08,10,11 |
| D-21 | Per-slice page/React/canonical/app/source/evidence | All plans |
| D-22 | Preserve working tree, separate scoped commits, truthful checks | All plans |
| D-23 | Direct in-session verify-work design improvements | 01-02,12-03 |

## UI consideration lift

All38 explicit requirements are copied verbatim as labelled `must_haves.truths` in the following plans, not merely linked from this audit.

| Surface | Rows | Owning plans |
|---|---|---|
| S1 startup | empty,loading,error,populated,overflow,long-text (6) | 07, shared rendering06 |
| S2 location/GPS | empty,loading,error,populated,partial,overflow,zero-one-many,long-text (8) | 05, acquisition02/lifecycle04/dialog03 |
| S3 changed input | empty,loading,error,populated,partial,overflow,zero-one-many,long-text (8) | 09, tracer01/other consumers10–11 |
| S4 local availability | empty,loading,error,populated,partial,overflow,zero-one-many,long-text (8) | 08, Forecast10/object11 |
| S5 toast | empty,loading,error,populated,partial,overflow,zero-one-many,long-text (8) | 03, Home removal07 |

38 authored/38 surfaced; zero silent omissions. These are implementation acceptance requirements, not tests already passed.

## Spec-less edge fallback

The deterministic report surfaced11 rows. Eight classified rows have explicit acceptance below and are present as plan truths; three unclassified rows remain flagged unresolved in plan12. No auto-dismissal.

| Requirement/category | Resolution | Plan |
|---|---|---|
| DOC-01 adjacency | Component API/state/example and React/Flutter agree at the same acceptance boundary | 12 truth, all slice gates |
| DOC-01 empty | Actual populated source tabs/playground panels, no empty implementations | 12 truth/task1 |
| DOC-01 encoding | Canonical/app and quoted copies compare byte-for-byte | 01 truth |
| DOC-01 ordering | Website/page→canonical Flutter→app→consumer before acceptance | 12 truth |
| DOC-01 concurrency | No hand-edit source copy; interrupted sync/build preserves authored work and owner servers | 12 truth |
| DOC-02 adjacency | One user-facing slice still has separate app/site commits | 12 truth |
| DOC-02 empty | Unrun/failed check remains explicitly open, including missing screenshots | 01 truth |
| DOC-02 ordering | Explicit scoped app/site delivery order, no wholesale staging | 12 truth |
| DOC-03 unclassified | Flagged unresolved classification; baseline requirements still fully covered | 12 flagged assumption |
| RUN-01 unclassified | Flagged unresolved classification; observer requirements still fully covered | 12 flagged assumption |
| RUN-02 unclassified | Flagged unresolved classification; availability requirements still fully covered | 12 flagged assumption |

Eight resolved explicit plus three flagged unresolved equals11 surfaced. No backstop truth is silently claimed.

## Prohibition recall and projection

Recall considered coercive GPS prompts, loss of manual alternative, ignored opt-out, repeated background pressure, fictitious current location, fabricated scientific certainty, false catalogue absence, stale-value identity confusion, hidden failures, empty source examples, destructive edits and invented evidence. Precision dropped routine-engineering races/byte parity/empty panels (edge/code review owns them), generic privacy/security policy (canonical security gate owns it) and already explicit implementation details as independent new prohibitions. Two distinct product intent constraints survive: GPS/manual-choice autonomy and truthful scientific/context claims.

The two descriptor-less entries in plan12 `must_haves.prohibitions` were projected through `.agents/gsd-core/bin/lib/probe-core.cjs` `projectProhibitions`. Status remains unresolved, judgment tier, reason flagged-unverified; no check descriptors or fabricated fixture paths were wired. Verify-work must assess them explicitly. Two kept equals two authored, zero dismissed. No ASVS compliance certification is claimed.

## Capability and dependency disposition

- API detector matched internal API-reference wording; reasoned no-new-external-integration declaration is in COVERAGE.md.
- Assumption-delta detector returned detected:false; no primary identity promotion decision is required.
- No ORM/schema files or new package install tasks; no schema push/legitimacy checkpoint is manufactured.
- Waves2 and3 have disjoint declared ownership:02/03 and04/06 respectively. Shared manifests/runtime docs and later consumers serialize remaining plans.
- No one-way published contract/migration decision is planned; additions are reversible with compatibility adapters. Persisted GPS preference is costly to undo responsibly, so preserve its owned key and user intent on rollback; no destructive migration is authorized.
- Task-local costly ratings now identify the shared input/acquisition/dialog/lifecycle/spinner/startup/eligibility/Forecast/catalogue contracts and durable GPS preference, with concrete coordinated rollback rationale. No one-way decision or new approval checkpoint is introduced.
- Same-wave plans02/03 and04/06 must use separate verification copies/output, production ports and logs, or serialize their complete website build/HTTP sequences even without an owner server. Shared .next/check output is never concurrent verification ownership.
- The four research questions have explicit plan dispositions in 10-RESEARCH.md; scientific age-only weather validity and actual account access remain honest unknowns.
- Later engine event/height completion, catalogue breadth/cache/source adoption, full nightly Forecast engine, physical-device release qualification and privacy/store submission remain in their owning phases.

No tests, builds, analysis or visual checks were executed to create these plans; only plan-structure/coverage probes are appropriate planning evidence.
