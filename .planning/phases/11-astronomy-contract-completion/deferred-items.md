## Deferred Items

- docs/astronomy-replacement.md: the status table row for `observingEphemerisProvider` still lists "Typed event outcomes in the interface; observer height" as remaining work
  status: resolved
  **Resolved:** 11-13 (commit 162a60c) rewrote the inventory rows and the status line.
  **What:** Stale since 11-01 (typed outcomes) and 11-07 (one typed interface and provider). The doc is outside 11-07's files; the owner's investigation doc should get a one-line status update.
  **Found during:** 11-07 Task 1 inventory
- Website docs chrome shows App Store, Google Play and "Buy me a coffee" / "Support me" buttons
  status: open
  **What:** Seen in the 11-07 screenshots of /planets-sky (right column and mobile header). website/AGENTS.md product context rules out donation links. Already committed and outside 11-07's scope; owner decision.
  **Found during:** 11-07 Task 2 screenshot review
- Repository-wide `flutter analyze` exits 1 with 2,780 errors, all in `website/content/source/` (2,778, mirrored copies whose relative imports point at files that are not mirrored) and `archive/` (2)
  status: open
  **What:** Found by 11-13, which changed no Dart file. `flutter analyze lib test scripts` has 0 errors, 35 warnings and 1,267 infos. Excluding the mirror and archive folders in `analysis_options.yaml` is a config decision for the owner.
  **Found during:** 11-13 Task 2
- App licence registry (`lib/main.dart`) registers only Inter; the ERFA (BSD-3) and Astronomy Engine (MIT) notices ship in binaries since 2026-10-12 but are not shown on the app's licence screen
  status: open
  **What:** NOTICE and the Planets page now state it. Needs an app change (bundle or inline the two notices and register them) before any store build; Phase 20/21 release gate.
  **Found during:** 11-13 Task 1
- scripts/ephemeris/README.md opens with "The app does not use this reader yet. Swiss removal is still pending." and points the Phase 11 commands at the NAIF URL of a kernel NAIF withdrew on 2026-12-03
  status: open
  **What:** Outside 11-13's files. The reproduction needs the preserved `earth_000101_270227_261201.bpc` (SHA-256 28a5b236...f882); the README should say so.
  **Found during:** 11-13 Task 2
- Earth-rotation support ends 2027-02-27 (JplOperationCoverage.rotationEndUtc), 85 days after 2026-12-04
  status: open
  **What:** From that date every topocentric operation is unsupported. Extending it needs a newer NAIF Earth-orientation kernel and IERS rows qualified as a new comparison. Owner/roadmap decision before release.
  **Found during:** 11-13 Task 1
