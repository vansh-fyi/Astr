---
status: complete
---
# Quick 261009-me8: LICENSE to Apache-2.0 + NOTICE

- LICENSE replaced with the canonical Apache-2.0 text (was "All Rights Reserved").
- NOTICE added: copyright, data and services in use (VNL, Open-Meteo, H3), transitional AGPL dependency (sweph),
  files not under Apache-2.0 (Satoshi, Inter, site photographs, app illustrations), planned sources.
- README licence badge and section updated.
- Not committed (owner did not ask).

Open items found while doing this:
- Satoshi font files are committed in assets/fonts and website/src/fonts; the ITF Free Font License forbids
  redistributing them, so they must leave the public repo or the typeface must change before the repo goes public.
- sweph (AGPL-3.0) is still a dependency; do not ship a store build with it (D5 replaces it).
- Provenance of assets/img illustrations and assets/db/cities.json is unrecorded.
- Confirm EOG's licence for the exact VNL 2024 product and Open-Meteo's non-commercial reading for tip-based apps.
