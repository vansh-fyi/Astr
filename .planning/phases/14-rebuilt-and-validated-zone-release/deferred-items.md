# Phase 14 deferred items

Out-of-scope findings logged during execution. Not fixed by the plan that found them.

## From 14-20 (2026-12-11)

- **flutter analyze (scoped to data_layer, dashboard, splash and their tests) exits 1.** 0 errors, 2 warnings, 501 infos.
  - Warnings: `strict_raw_type` at `lib/features/dashboard/data/datasources/open_meteo_weather_service.dart:13`, `unused_import` at `lib/features/data_layer/providers/coordinate_validation_service_provider.dart:3`. Both files were last changed 2026-10-11, before Phase 14.
  - Infos: lint style, mostly `always_specify_types` (241), `prefer_int_literals` (115), `directives_ordering` (37). A few sit in Phase 14 zone code (`curly_braces_in_flow_control_structures` at `remote_zone_service.dart:142, 150, 153`).
  - Blocks `nyquist_compliant: true` in 14-VALIDATION.md.
- **Turbopack build warning** in `website/src/lib/web-source.ts:11` ("Dynamic filesystem access causes tracing of the whole project"). Pre-existing; the build exits 0.
- **Root `CLAUDE.md` still says "Cloudflare Workers + R2/D1"** for zone data. D1 was retired on 2026-12-11. Owner file; not edited.
