## Deferred Items

- No route lifts a CelesTrak stop on a device (16-05)
  status: open
  **What:** `CelestrakOrbitClient.resumeAfterInvestigation` has no caller. One non-200 response stops satellite fetching on that device for good. Who may lift it, and from where, is an owner decision before satellites reach a screen (Phases 17 and 18).

- CelesTrak empty-answer texts are unverified (16-05)
  status: open
  **What:** `No GP data found` and `No SATCAT records found` come from no documentation read. Another text reads as `malformed`. Check during the live acceptance in 16-08.

- Old JPL FAQ reading is still published in three places (16-05)
  status: resolved (16-07)
  **Resolution:** Source matrix, catalogue specification, D0 report and the generated website table now carry the FAQ as read on 2026-12-19. Route, rights status and gate G1 are unchanged.
  **What:** The draft request in `docs/catalogue-source-questions.md` is corrected. `docs/data/catalogue-source-matrix.json`, `docs/catalogue-spec.md` and the generated table in `website/content/catalogue-paths.mdx` still say the FAQ asks publishers for permission. Correcting the matrix touches a signed-off gate.

- JPL permission wording is out of date (found in 16-09 Task 1)
  status: resolved (16-07)
  **Resolution:** Corrected with the item above.
  **What:** `docs/data/catalogue-source-matrix.json` (row `jpl-sbdb`), `docs/catalogue-spec.md` section 11 and `docs/catalogue-source-questions.md` still say the JPL SSD FAQ asks publishers for permission. The FAQ read on 2026-12-19 says no permission is needed and the data are considered public domain. The live-only decision for SBDB is unchanged. Not edited: outside plan 16-09's two files.

- NOTICE credits for SGP4 and JPL Solar System Dynamics (16-09 Task 2)
  status: resolved (2026-12-20 gap work, 3946de3)
  **What:** Owner approvals B and E require a citation. When plan 16-04 ports SGP4, add the AIAA 2006-6753 citation (Vallado, Crawford, Hujsak, Kelso) in source and `NOTICE`. When plan 16-02 ships the 2026-12-19 satellite names, credit NASA/JPL Solar System Dynamics with no endorsement implied. `NOTICE` was not edited: it holds other uncommitted work.

- Matched orbit windows need later manual collections (16-09 Task 2)
  status: open
  **What:** One CelesTrak snapshot (2026-12-19) is in `data/reference-cache/celestrak-gp/`. Still needed: IGS final SP3 (due from about 2026-12-31), ILRS orbit files, further element snapshots on later dates, and an orbit source for low orbits (ILRS routine products are not confirmed below about 5,800 km). Nothing is scheduled. Owner: plan 16-04.

- Deep-sky stored centres have no recorded source (16-01)
  status: resolved for M31, M42, M45 (2026-12-20 gap work, 5164eba); constellation directions stay unrecorded
  **What:** M31, M42, M45 and the constellations keep the object list's stored directions, as the plan directs. Against OpenNGC v20260501 they differ by 13 arcseconds (M31), 35 arcseconds (M42) and 6.6 arcminutes (M45). Adopting OpenNGC centres needs a CC BY-SA 4.0 credit in `NOTICE` and is a data change for the owner or a later plan.

- Hipparcos parallax not extracted (16-01)
  status: open
  **What:** Cleared in the ledger but not pinned: on 2026-12-19 VizieR answered 404 and TAPVizieR did not connect. No parallax is applied to the ten listed stars (effect under 0.8 arcseconds).

- Sirius and Procyon orbital motion is not modelled (16-01)
  status: open
  **What:** Straight-line proper motion from 1991.25 ignores the binary orbit; an error of a few arcseconds is expected and has not been compared with an orbit solution.

- Moon IDs are not lines of the ID ledger (16-02)
  status: open
  **What:** `docs/data/natural-satellite-directory.json` holds 460 permanent hosted-scope IDs minted with the ledger tool's `mint_id`. Adding them to `docs/data/catalogue-id-ledger.jsonl` needs owner approval and a namespace for a moon's source key (asteroids share moon names). Reuse the stored IDs.

- Source matrix row `jpl-ssd-satellites` and NOTICE credit (16-02)
  status: resolved (16-07 and 3946de3)
  **What:** Moon records name `jpl-ssd-satellites` as their attribution reference; `docs/data/catalogue-source-matrix.json` has no such row (16-07). The NASA/JPL Solar System Dynamics credit is still to be written in `NOTICE`.

- No satellite element-age limit is measured (16-04)
  status: open
  **What:** `SatelliteObserving.qualifiedElementAge` is empty, so the product refuses every satellite position and pass. Plan 16-08 needs precise orbits and element sets from at least three capture dates (rule in `docs/satellite-qualification.md` section 3). No source of precise low orbits is confirmed, so the class holding the ISS cannot be qualified yet.

- No verified WGS84 height source for low orbits (16-04)
  status: open
  **What:** The assumed 0 m height can be 0.71 degrees wrong for a low orbit, so low orbits require a verified height and `verifiedAstronomyHeightProvider` returns null. ISS passes need a source (for example the device's ellipsoidal altitude, or a geoid conversion) before the Phase 18 consumer can show them.

- SGP4 NOTICE credit is now due (16-04)
  status: resolved (3946de3)
  **What:** The AIAA 2006-6753 translation is committed and cited in source, in the vectors folder and in the qualification record. `NOTICE` still lacks the line (it holds other uncommitted work).

- `input_recovery_provider_test.dart` depends on machine load (16-04)
  status: open
  **What:** Its offline-recovery and foreground tests wait 20 zero-delay event-loop turns for real Hive file I/O. On 2026-12-19 they failed in three of five full-suite runs and passed every time alone. Wait for the state itself instead of a fixed number of turns.

- Satellite pass search is not isolated (16-06)
  status: open
  **What:** T-16-14 asks to isolate heavy orbital work. Inputs and the 10-day window are bounded, but `SatelliteObserving` runs a pass search on the calling isolate. The product runs none while element ages are unmeasured. Revisit when satellites are enabled (Phases 17 and 18).

- NOTICE lines are still missing (16-07)
  status: resolved (3946de3)
  **What:** The source matrix now holds the row `jpl-ssd-satellites`. The NASA/JPL Solar System Dynamics credit and the AIAA 2006-6753 SGP4 citation are still not in `NOTICE`, which holds other uncommitted work.

- No computed satellite pass is shown in the examples (16-07)
  status: open
  **What:** The satellite cases show the product's refusal. A computed pass appears only in a test with a test-only element age. Show one after element ages are measured (16-08). A web SGP4 port would also need the owner: approval B covers the app only.

- macOS deployment target no longer builds (16-08)
  status: open
  **What:** Xcode 27.2 rejects `MACOSX_DEPLOYMENT_TARGET` 10.15 (Runner and Pods). The smoke test ran with `FLUTTER_XCODE_MACOSX_DEPLOYMENT_TARGET=12.0`. Raising the target in `macos/Podfile` and the Xcode project is a project-file change for the owner. iOS was not built.

- Live provider check covered one case each (16-08)
  status: open
  **What:** One asteroid lookup and one near-Earth element set on macOS. No live comet, deep-space satellite or empty answer, so the CelesTrak empty-answer texts stay unverified. `docs/satellite-qualification.md` section 3 still says element age is "for plan 16-08 to measure"; it was not measured.
