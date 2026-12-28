# Catalogue owner gates

Prepared 2026-12-07 for Phase 12 (plan 12-09). This is the owner's runbook for the gates only the owner can close: the physical-device runs (D-05), the Cloudflare checks O1 to O5 (D-06), the request status O7 (D-03) and the prototype core inputs. It gives every step with the operations it costs, and says where each result is recorded.

Nothing in this document was run by an agent. No value in the records it points to came from Cloudflare, a phone or a data provider.

## Rules

- Agents never call Cloudflare, any production endpoint or any third-party data provider. The owner stages every third-party input file. Every step below is the owner's.
- The Worker health and stats routes are not to be used by any catalogue step, and no catalogue step uses any Worker route at all. The Worker's zone data used to sit in about 37.5 million D1 rows, and a scan of it breached the free daily limit on 2026-10-12. D1 was retired from the Worker on 2026-12-11 and the health and stats routes now read no storage, but the catalogue still needs no Worker.
- Reply "done" with the values, or "deferred". A deferred step leaves its gate open. Deferral is a valid outcome, and Phase 12 closes without waiting for any step here.
- A deferred or unrun step is never recorded as done. The bucket-gate state is computed from the fields by `scripts/catalogue_capacity_check.py`, never typed by hand.
- Wording used across the documents. The design gives bounded exposure with a documented kill switch. Cloudflare budget alerts are informational and are not a cap. The kill switch limits further exposure and cannot refund charges already billed. This document does not promise a spend of zero.
- Keep Cloudflare credentials, tokens and account identifiers out of the repository and out of the record files.

## D-05 device runs

Name each device in the results file with:

- model
- SoC
- RAM
- storage type (eMMC, UFS or NVMe flash) and free bytes
- OS version
- network used (Wi-Fi or cellular)

The low-end reference class is defined by properties, not by model.

- iOS: the oldest hardware that can run the project's deployment target. The deployment target read from `ios/Runner.xcodeproj/project.pbxproj` is `IPHONEOS_DEPLOYMENT_TARGET = 16.0` (the same value appears in all three build configurations, and `ios/Podfile` states `platform :ios, '16.0'`). Hardware of that era is the A11 generation.
- Android: the lowest-RAM phone with eMMC storage that you can obtain, at or near the project minimum. `android/app/build.gradle.kts` states `minSdk = flutter.minSdkVersion`, so the number is resolved by the Flutter SDK (assumption A2 in the research). The installed Flutter 3.35.1 SDK was read locally (`packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`) and states `minSdkVersion: Int = 24`. The project guidance says minSdk 21, which that SDK value supersedes. Re-read it if the Flutter version changes.
- If no low-end phone exists, record the class as not measured. No emulator figure is substituted.

Rules for every run:

- Use a profile or release build only. Debug builds are not valid for timing.
- Use a physical phone. Emulator and simulator figures are rejected by the validator. Desktop timings, including `test/core/engine/database/performance_test.dart` and the desktop timings of the prototype core, are not phone figures.
- Wi-Fi and cellular are separate runs.
- Record the thermal and battery state with each run.
- Phase 20 timing is a separate later step and is not a substitute for these runs.

Steps:

1. Build the prototype core with `scripts/catalogue_core_probe.py` (see "Prototype core inputs (owner-run)"). Note in the device notes whether the core holds bright stars: `bright_stars.included` in `docs/data/catalogue-core-probe.json` says. At the time of writing it is false, with the reason that no bright-star file was supplied.
2. Host the built core as your own test object (step O3 below). Compute its SHA-256 with `shasum -a 256 <core file>`; that file hash is `ASTR_CORE_SHA256`.
3. Run the probe with the three defines. `flutter test` has no build-mode flag, so `flutter drive` is the only supported form. This form was confirmed from `flutter drive --help` (it accepts `--profile`, `--release`, `--dart-define`, `--dart-define-from-file`, `--driver` and `-d`) and was not confirmed by a device run, because no agent runs a device.

   ```
   flutter drive --driver=test_driver/integration_test.dart \
     --target=integration_test/catalogue_capacity_probe_test.dart --profile -d <device> \
     --dart-define=ASTR_CORE_URL=<https url of your test object> \
     --dart-define=ASTR_CORE_SHA256=<hex> \
     --dart-define=ASTR_DEVICE_DECLARED='<json>'
   ```

   `ASTR_DEVICE_DECLARED` is a JSON object with `soc`, `ram_mb`, `storage_type`, `free_bytes`, `class`, `network` (an object with `kind` and `note`) and `thermal_battery`. Shell quoting of that value is awkward, so you may prefer `--dart-define-from-file=<file kept outside the repository>`. The probe fails on any missing declared field and guesses nothing. It has no built-in URL.
4. Copy the single `ASTR_CAPACITY_RESULT` line from the output into `docs/data/catalogue-device-measurements.json` as `{"schema": 1, "low_end_class": "measured" or "not-measured", "runs": [...]}`. Each run keeps `recents_cap_assumed` at the shared limit of 40.
5. Validate: `python3 scripts/catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json`.

## Cloudflare steps O1-O5

UI labels below come from Cloudflare's documentation retrieved 2026-12-06 and should be checked on screen. Operation counts are derived by reading the repository and the pricing page. They are not measured, and they assume dashboard reads are not billed as Class A or Class B (assumption A7).

| Step | What the owner does | Derived operations | Where the result is recorded |
| --- | --- | --- | --- |
| O1 | Dashboard, R2, the `astr-zones` bucket, Settings. Record whether the Public Development URL (`r2.dev`) is enabled and whether a custom domain is attached. `r2.dev` is development only, rate limited and has no caching. | 0 billable operations (A7) | `o1_public_access` |
| O2 | Dashboard, R2, Metrics. Record the stored bytes and the Class A and Class B operations for the last 30 days. | 0 (A7) | `o2_usage_30d` |
| O3 | Choose the production domain and attach it to a separate bucket or prefix for the catalogue. Add a cache rule. Upload one 1,048,576-byte immutable random-content test object. Run at most 50 range requests on it, recording `cf-cache-status`, whether 206 and `Content-Range` come back, and the time to first byte from each device. Upload the prototype core as a second object and run at most 10 full downloads of it (the probe). | At most 60 Class B reads (50 range reads plus 10 full downloads), which is 0.0006 percent of the 10 million free monthly reads, and 2 Class A, one per uploaded object | `o3_range_test` |
| O4 | On a throwaway bucket, disable `r2.dev` (the Disable action asks you to type `disallow`) and remove the custom domain. Time it, then restore. | At most 2 Class A | `o4_kill_switch` |
| O5 | Set a Cloudflare budget alert. Note that it is informational only and does not pause or cap usage. | 0 | `o5_budget_alert` |

Notes:

- Whether range requests are served from the edge cache of a custom domain is unmeasured (assumption A10). O3 is the step that measures it. If they are not cached, the read counts above are still the bound, because the test is capped at 50 ranges and 10 downloads.
- The validator rejects a record whose `range_requests` is above 50.
- Record the domain name only. Never put a token, key or account identifier in the record.

Shared allowance arithmetic (assuming GB means 10^9 bytes, assumption A6):

- Catalogue ceiling 5,000,000,000 bytes plus two retained zone releases of 750,570,756 bytes each is 6,501,141,512 bytes.
- The free storage is 10 GB-month, so the headroom is 3,498,858,488 bytes.
- Illustrative read exposure from `docs/data/catalogue-budget-model.json`, assumed and not measured: 3 reads per lookup, 20 lookups a day and 30 days is 1,800 reads per install per month. The free 10 million reads cover about 5,555 installs. At 50,000 installs the model reads 90 million and bills (90 million minus 10 million) at 0.36 USD per million, which is 28.80 USD a month. Replace these with your chosen caps and the O3 results. Run `python3 scripts/catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json` to reprint them.
- Published bytes are bounded exactly. Read counts are not bounded by the design, because a public bucket can be read by anyone. The kill switch (O4) stops further exposure and cannot refund.

## Requests O7

The drafts are in `docs/catalogue-source-questions.md`. Reviewing and sending them is the owner's step, from the owner's own identity. Claude sends nothing.

1. Review each draft and decide which to send. The ESA confirmation is optional and non-gating.
2. After sending, tell Claude which were sent and on what date.
3. Claude updates `request_status` in `docs/data/catalogue-source-matrix.json` and regenerates the status table with `python3 scripts/catalogue_matrix_check.py --write-docs`.
4. If you send none, the requests stay recorded as unsent. Phase 12 closes without waiting for any reply.

## Prototype core inputs (owner-run)

Claude runs none of these commands and makes no request to any data provider. You run them from your own shell. Each is a bounded, read-only public data read: one GitHub raw GET per OpenNGC file, and at most two requests to the CDS VizieR TAP service for the optional Hipparcos file. They are not licensing requests, need no credentials and need no contact address.

The commands below are copied from the output of `python3 scripts/catalogue_core_probe.py --help`, whose epilog is the source of truth. Re-read that output if the script changes.

A (stage the directory):

```
mkdir -p "${ASTR_D0_INPUTS:-/tmp/astr-d0}"
```

B (required OpenNGC files, from `docs/catalogue-d0-report.md` section 7). They produce `NGC.csv` and `addendum.csv`, and the build rejects a wrong file because both are pinned by SHA-256:

```
curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/NGC.csv' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/NGC.csv"
curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/addendum.csv' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/addendum.csv"
```

C (optional, one read-only column check of the VizieR table I/239/hip_main):

```
curl -fL --get 'https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync' --data-urlencode 'REQUEST=doQuery' --data-urlencode 'LANG=ADQL' --data-urlencode 'FORMAT=csv' --data-urlencode "QUERY=SELECT column_name, unit, description FROM TAP_SCHEMA.columns WHERE table_name = 'I/239/hip_main'"
```

D (optional, one bounded query for V at most 6.5, the proposed depth in the D0 report). It writes `bright-stars.csv` with the header `hip,ra_deg,dec_deg,vmag`:

```
curl -fL --get 'https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync' --data-urlencode 'REQUEST=doQuery' --data-urlencode 'LANG=ADQL' --data-urlencode 'FORMAT=csv' --data-urlencode 'MAXREC=50000' --data-urlencode 'QUERY=SELECT HIP AS hip, RAICRS AS ra_deg, DEICRS AS dec_deg, Vmag AS vmag FROM "I/239/hip_main" WHERE Vmag <= 6.5' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/bright-stars.csv"
```

E (record the hash and the date):

```
shasum -a 256 "${ASTR_D0_INPUTS:-/tmp/astr-d0}/bright-stars.csv"
date +%F
```

Notes:

- The expected output filenames under `${ASTR_D0_INPUTS:-/tmp/astr-d0}` are `NGC.csv`, `addendum.csv` and, optionally, `bright-stars.csv`.
- The Hipparcos column names in D (`HIP`, `RAICRS`, `DEICRS`, `Vmag`) are expected VizieR names that have not been verified. C is how you confirm them: choose the columns that C describes as ICRS right ascension and declination in degrees and the V magnitude. The aliases after `AS` must stay exactly `hip`, `ra_deg`, `dec_deg` and `vmag`.
- A file with exactly 2000 data rows is rejected as a truncated download.
- The Hipparcos data carry the CC BY-NC 3.0 IGO position, with the required credit "Credit: ESA" (see the `hipparcos-i239` row of `docs/data/catalogue-source-matrix.json`). The file stays outside the repository and is never copied into it.
- The bright-star file is optional. When it is absent, `docs/data/catalogue-core-probe.json` says `bright_stars` included false, with its reason, and nothing is substituted.

To include bright stars later, supply the file and then re-run the build and the check. Both are offline.

```
python3 scripts/catalogue_core_probe.py --inputs "${ASTR_D0_INPUTS:-/tmp/astr-d0}" --core-out "${ASTR_D0_INPUTS:-/tmp/astr-d0}/astr-core-prototype.db" --record docs/data/catalogue-core-probe.json --bright-stars "${ASTR_D0_INPUTS:-/tmp/astr-d0}/bright-stars.csv"
python3 scripts/catalogue_core_probe.py --check --inputs "${ASTR_D0_INPUTS:-/tmp/astr-d0}"
```

Then tell Claude, so the changed record can be committed with `git add -f docs/data/catalogue-core-probe.json`.

## D-03 meteor shower source (Phase 19, plan 19-22)

Recorded 2026-12-28. Outcome: **not cleared**. No meteor shower table ships in the app.

| Field | Record |
| --- | --- |
| Source named by the owner | Arlt and Rendtel, "A new Working List of meteor showers", WGN, Journal of the International Meteor Organization, vol. 34 no. 3 (2006), pp. 77-84 |
| Publisher | International Meteor Organization (IMO) |
| Terms or written permission | None supplied. The IMO Working List and calendar state no reuse licence (copyright International Meteor Organization, permission contact in the calendar) |
| Attribution wording | None recorded, because no terms exist |
| File supplied | None, so no SHA-256 exists and no value was read from the paper |
| Equinox convention of the solar longitudes | Not recorded (no file was read) |
| Retrieval date | None (nothing was retrieved) |
| Decision date | 2026-12-28 |

Sources examined and found uncleared: the IMO Working List and calendar (no reuse licence); the CAMS meteor shower look-up table (CC BY NC 3.0 with text and data mining reserved, and it lacks radiant, ZHR and a peak per shower); the NASA Meteor Streams page (no licence stated, only a peak date); the IAU Meteor Data Center (no terms stated). Silence about terms is not permission.

What clearing needs: written permission from the publisher (for example the IMO) or a source whose licence allows redistribution in a non-commercial open-source app, together with the paper or table so its SHA-256 can be recorded, the attribution wording the terms require, and the equinox convention of its solar longitudes. Then reply "cleared" with those and the asset can ship (plan 19-35 confirmed on 2026-12-28 that none ships today: the asset is absent, the flag is false and `NOTICE` has no shower entry). The engine is already built and tested on a synthetic table (never bundled), so clearing needs no engine work.

Display and rating rules are owner decision OQ-4B in `.planning/phases/19-forecast-and-migrated-screen-acceptance/19-OWNER-DECISIONS.md`: peak night only, minimum radiant altitude 20 degrees, limiting magnitude 5.0, shares 75, 50, 25 and 10 percent.

## Recording results

| Result | File |
| --- | --- |
| Device runs (D-05) | `docs/data/catalogue-device-measurements.json` |
| O1 to O5 Cloudflare results | `docs/data/catalogue-bucket-gate.json` (fill the fields, set `recorded_by` and `recorded_on`, and leave `state` for the validator; it must match the computed state) |
| O7 request status | `request_status` in `docs/data/catalogue-source-matrix.json`, updated by Claude after you report |
| Bright-star inclusion | `docs/data/catalogue-core-probe.json`, regenerated by the build command above |

Validate with these three commands:

```
python3 scripts/catalogue_capacity_check.py --measurements docs/data/catalogue-device-measurements.json
python3 scripts/catalogue_capacity_check.py --bucket-gate docs/data/catalogue-bucket-gate.json
python3 scripts/catalogue_matrix_check.py --check
```

The bucket-gate validator prints one JSON line with the state `open`, `partial`, `recorded` or `invalid`. A file that is all null reads `open`, so a deferred gate is visible as open and cannot be mistaken for a recorded one.
