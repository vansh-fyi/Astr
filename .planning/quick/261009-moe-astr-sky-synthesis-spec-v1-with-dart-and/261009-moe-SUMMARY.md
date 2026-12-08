---
status: complete
---
# Quick 261009-moe: sky synthesis spec v1.0

Delivered: docs/astr_sky_synthesis.md; scripts/astr_sky.py + test_astr_sky.py (10 tests);
lib/core/utils/astr_sky_model.dart + test (8 tests, analyzer clean); test/fixtures/astr_sky_model.vectors.json.

Findings: moon model reproduces the published 19.855 anchor; full moon at 60 deg takes a pristine site to NELM ~4.
The extinction formula reproduces the La Palma median (0.127 vs 0.130). Added a `why` output (cloud/moon/light/none).
Thresholds (cloud cuts, 3.5 NELM floor, 2 h window, 0.25 mag cause cut) are proposals; star-count slope 0.48 and the
Rayleigh/ozone constants are unverified individually.

Not done: wiring into the app, weather spec (transparency/seeing), twilight model, validation against stations.
