---
phase: "13"
slug: "air-quality-in-sky-state-and-atmospherics"
status: verified
# threats_open = count of OPEN threats at or above workflow.security_block_on severity (the blocking gate)
threats_open: 0
asvs_level: 1
created: "2026-12-09"
---

# Phase 13 — Security

> Per-phase security contract: threat register, accepted risks, and audit trail.

---

## Trust Boundaries

| Boundary | Description | Data Crossing |
|----------|-------------|---------------|
| App to Open-Meteo air-quality API | Hourly CAMS air quality and aerosol data over HTTPS | Coordinates out; AQI and AOD in |
| Cache to screens | Local Hive cache read by keyed providers | Place-keyed hourly values |
| Website to app mirror | Design source mirrored byte for byte | Component source |

---

## Threat Register

| Threat ID | Category | Component | Severity | Disposition | Mitigation | Status |
|-----------|----------|-----------|----------|-------------|------------|--------|
| T-13-01 | Tampering | OpenMeteoAirQualityService response parsing | high | mitigate | Per-field type, unit, bound and grid checks; typed failures | closed |
| T-13-02 | Tampering | AOD constants and formulas | high | mitigate | Named proposal constants, shared vectors file read by Python, Dart and TS | closed |
| T-13-03 | Information Disclosure | Missing AOD shown as clean air | medium | mitigate | aerosolDefaultedHours counted and disclosed | closed |
| T-13-04 | Tampering | Datasource response validation | high | mitigate | Hour cap 200, equal lengths, quarter-hour strict stamps, exact units | closed |
| T-13-05 | Denial of Service | Source-boundary error handling | medium | mitigate | 10 s timeouts; every failure maps to a typed reason | closed |
| T-13-06 | Information Disclosure | Coordinates sent to a third party | low | accept | HTTPS only, no identifiers; disclosed in the Privacy Policy | closed |
| T-13-07 | Spoofing | Cross-place or cross-hour air quality shown as current | high | mitigate | Place-keyed entries, epoch checks, grid-id guard (see Warnings, item 1) | closed |
| T-13-08 | Tampering | Corrupt local cache entry | medium | mitigate | _decode validates; a bad entry is deleted alone | closed |
| T-13-09 | Denial of Service | Request hammering or rate-limit exhaustion | medium | mitigate | One in-flight request per place, backoff ladders, 3 h gate (see WR-01) | closed |
| T-13-10 | Information Disclosure | Verdict on assumed clear air shown as measured | high | mitigate | Partial availability and hero note from aerosolDefaultedHours | closed |
| T-13-11 | Denial of Service | Air-quality outage degrading the hero | medium | mitigate | Forecast watched as AsyncValue, never awaited, never a limit | closed |
| T-13-12 | Tampering | Vectors, hashes and checks edited to pass | high | mitigate | Vectors diff additions only; globals.css hash matches | closed |
| T-13-13 | Repudiation | Unverified claims presented as fact | high | mitigate | Proposal and unverified labels; out-of-range claim narrowed to the HAZE readout | closed |
| T-13-14 | Repudiation | Attribution or licence omitted for CAMS and Open-Meteo data | high | mitigate | NOTICE entry; credit and link in the info dialog on the AIR QUALITY and HAZE readouts; Settings > Accreditation page; SHIP-02 flag | closed |
| T-13-15 | Information Disclosure | Docs overstate the science | medium | mitigate | Proposal and unverified labels, clean-air wording | closed |
| T-13-16 | Tampering | Colour stops, scale or check edited to pass | high | mitigate | Tokens only; globals.css hash check | closed |
| T-13-17 | Information Disclosure | AQI meaning by hue alone | medium | mitigate | Number and category in words and spoken label | closed |
| T-13-18 | Information Disclosure | AQI meaning lost under the red overlay | medium | mitigate | Words carry meaning; tint supplementary | closed |
| T-13-19 | Denial of Service | Double Retry press hammering the source | low | mitigate | retryBusy draws loading with no Retry; Retry only when a request can run | closed |
| T-13-20 | Tampering | Colour stops, scale or check edited to pass | high | mitigate | Tokens only; hash check | closed |
| T-13-21 | Tampering | Mirror drift between website and lib/core/design | medium | mitigate | Byte mirror, diff -q, token mirror and guard tests | closed |
| T-13-22 | Information Disclosure | Unreadable badge text or hue-only meaning | medium | mitigate | Measured contrast at least 4.5 to 1; words carry meaning | closed |
| T-13-23 | Spoofing | Previous place's AQI shown under the current key | high | mitigate | Screens read only the keyed input provider (see Warnings, item 1) | closed |
| T-13-24 | Tampering | External link target | low | mitigate | Single https constants in ExternalUrls, none user-supplied (the info dialog and Settings rows) | closed |
| T-13-25 | Repudiation | Missing attribution beside displayed data | high | mitigate | One tap from the data: the info button on each readout opens a dialog with the credit and a link | closed |
| T-13-26 | Repudiation | Verification reported passing when not run | high | mitigate | Each step recorded as run or not run | closed |
| T-13-27 | Tampering | Stale source copies on the docs site | medium | mitigate | sync-source plus npm run check | closed |
| T-13-28 | Denial of Service | Production or provider endpoints hit by verification | high | mitigate | Recorded fixtures only; no Worker or live call | closed |
| T-13-SC | Tampering | npm/pip/cargo installs | high | mitigate | No package added in the phase | closed |

*Status: open · closed · open — below high threshold (non-blocking)*
*Severity: critical > high > medium > low — only open threats at or above workflow.security_block_on count toward threats_open*

---

## Accepted Risks Log

| Risk ID | Threat Ref | Rationale | Accepted By | Date |
|---------|------------|-----------|-------------|------|
| AR-13-01 | T-13-06 | Coordinates go to a third party over HTTPS with no identifier, as the weather request already does; disclosed in the Privacy Policy | planned in 13-02 | 2026-12-08 |
| AR-13-02 | T-13-14, T-13-25 | Residual only: whether the dialog and Accreditation credit meet Open-Meteo's placement request, the Copernicus attribution sentence and the commercial-use terms are unconfirmed; all deferred to the SHIP-02 release check | pending owner at SHIP-02 | 2026-12-09 |

---

## Warnings

All three audit warnings were fixed on 2026-12-09:

1. Hero verdict cross-place transient: `usableAirQuality` in sky_verdict_provider.dart ignores a forecast held over a place switch unless it is the same grid cell (test added).
2. WR-01: a cache write failure now backs off for the refresh interval and does not notify, so rebuilds cannot loop (test added).
3. NOTICE now says the global product (`cams_global`).

---

## Security Audit Trail

Audit 2026-12-09 by gsd-security-auditor (ASVS 1, block_on high): 28 threats plus T-13-SC reviewed. T-13-14 and T-13-25 were first reported open because the in-app source row was removed; the owner then replaced the row with an info-button dialog carrying the credit and link, and both were re-checked as mitigated.

| Audit | Threats found | Closed | Open |
|-------|---------------|--------|------|
| 2026-12-09 | 29 | 29 | 0 |
