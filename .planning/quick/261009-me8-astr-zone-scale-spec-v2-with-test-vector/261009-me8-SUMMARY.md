---
status: complete
---
# Quick 261009-me8: Zone scale spec v2.0

Delivered:
- docs/astr_zone_scale.md rewritten as v2.0 (doubling ladder from r = 0.32, conversions, edge cases, API naming
  debt, legacy vs target chains, impact analysis, calibration and validation protocol, changelog).
- test/fixtures/astr_zone_scale.vectors.json (28 zone cases plus SQM, NELM, luminance and legacy cases).
- scripts/astr_zone.py + scripts/test_astr_zone.py (12 tests pass).
- lib/core/utils/astr_zone_scale.dart + test/core/utils/astr_zone_scale_test.dart (9 tests pass, analyzer clean).
- docs/skyglow_propagation.md corrected (production fraction 0.06, reproducible kernel table, pointers).
- docs/app_overview.md zone table replaced (unsourced star counts removed).

Findings:
- Adopting the ladder on the current zones.db: 86.4% of 37,528,537 cells keep their zone, 13.6% move by exactly one.
- Only Anchorage changes among the 25 validation cities (8 to 9, radiance 124.66 at the edge).
- API/JSON field names are misleading (bortle = zone, ratio = radiance).
- Kernel uses a fixed 5.55 km pixel (latitude distortion), excludes in-pixel self-scatter, stops at 80 km.

Not done: calibration (needs a station dataset), pipeline changes, API rename, website page.
