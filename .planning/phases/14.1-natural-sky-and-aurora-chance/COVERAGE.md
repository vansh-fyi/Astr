# API Coverage — NOAA SWPC JSON services (and the public archives used offline for D-28)

> Full coverage by default. Opt-outs are explicit, reasoned decisions.
> Surface enumerated from the products fetched and parsed on 2026-12-12 (14.1-RESEARCH.md "NOAA SWPC product inventory", 14 products measured, base `https://services.swpc.noaa.gov`), the Open-Meteo historical documentation pages named in RESEARCH "Historical inputs", and the Penticton flux table already used in Phase 14.
> Phase 14.1 decisions that shape this matrix: D-22 (solar flux from NOAA with a bundled fallback), D-25 (NOAA SWPC is the aurora source, direct from the app, no Worker route), D-26 and D-40 (Kp only, shown where it can matter), D-28 and D-29 (historical inputs for the end-to-end check), RESEARCH OQ8 (OVATION and real-time solar wind deferred) and the production-calls rule (no Worker or Astr endpoint is called).
> The Open-Meteo Air Quality API is already decided in `.planning/phases/13-air-quality-in-sky-state-and-atmospherics/COVERAGE.md`; its archive is reused here offline through Phase 14's `load_aod` and is not a new in-app integration.
> Rows prefixed `swpc:` are NOAA SWPC paths under the base URL, `openmeteo-hist:` the Open-Meteo Historical Forecast API, `openmeteo-era5:` the Open-Meteo Historical Weather API, `penticton:` the Government of Canada flux table.

| capability | decision | reason |
|---|---|---|
| swpc: products/noaa-planetary-k-index-forecast.json | INTEGRATE | in-app (plans 12 and 13): the 3-day Kp forecast with observed, estimated and predicted bins |
| swpc: products/10cm-flux-30-day.json | INTEGRATE | in-app (plans 05 and 06): the 30-day trailing 10.7 cm flux for the airglow term |
| swpc: json/solar-cycle/predicted-solar-cycle.json | INTEGRATE | release time only (plan 19, split out of plan 05): source of the bundled predicted table; not fetched by the app |
| swpc: json/solar-cycle/f10-7cm-flux.json | INTEGRATE | offline evidence only (plan 02): monthly observed flux for the R1 percentile |
| swpc: products/summary/10cm-flux.json | OPT-OUT | not needed: one latest value; the 30-day product carries the trailing window the model needs |
| swpc: json/solar-cycle/observed-solar-cycle-indices.json | OPT-OUT | not needed: 512 KB, flux is -1.0 before 2004; the monthly file is enough for the offline evidence |
| swpc: json/45-day-forecast.json | OPT-OUT | not needed: the model uses a trailing 30-day mean (Patat 2008); a forecast adds a parser and no accuracy |
| swpc: json/f107_cm_flux.json | OPT-OUT | not needed: three daily flux values per day for 41 days duplicate the 30-day product |
| swpc: products/noaa-planetary-k-index.json | OPT-OUT | not needed: the forecast file already includes the observed bins |
| swpc: json/planetary_k_index_1m.json | OPT-OUT | not needed: a 1-minute Kp estimate; the model and the 3-hour bin rule need no finer value |
| swpc: json/ovation_aurora_latest.json | OPT-OUT | explicitly out of scope: 920 KB raw, a per-cell nowcast for the next hour only, parsing it exceeds the Worker's free-plan CPU limit and the app should not fetch it per user; deferred to a phase with a hosting answer (RESEARCH OQ8) |
| swpc: json/rtsw/rtsw_wind_1m.json | OPT-OUT | explicitly out of scope: 2.9 MB raw, interleaved spacecraft, restructured in 2026 (SCN 26-21, SCN 26-66); deferred (RESEARCH OQ8) |
| swpc: json/rtsw/rtsw_mag_1m.json | OPT-OUT | explicitly out of scope: 1.7 MB raw, interleaved spacecraft, restructured in 2026; deferred (RESEARCH OQ8) |
| swpc: products/solar-wind/plasma-2-hour.json and the other legacy solar-wind files | OPT-OUT | not used: removed on or about 2026-04-30, the paths return 404 |
| swpc: alerts, watches, warnings and text forecasts | OPT-OUT | explicitly out of scope: alerts are a deferred idea in CONTEXT; the Kp bins carry the scale |
| swpc: imagery and other products not inspected this session | OPT-OUT | not needed: no screen or model term uses them |
| swpc: ETag and conditional requests | OPT-OUT | not needed yet: one small CDN-cached file per hour per user is far below any limit; revisit with real traffic |
| openmeteo-hist: cloud_cover (hourly, containing hour) | INTEGRATE | offline D-28 acquisition (plan 16): the hour's archived cloud forecast for Set B |
| openmeteo-hist: cloud_cover_low, cloud_cover_mid, cloud_cover_high | OPT-OUT | not needed: the verdict uses one total cloud fraction per hour |
| openmeteo-hist: other hourly variables | OPT-OUT | not needed: the preregistered outcome uses cloud, aerosol, Moon and flux only |
| openmeteo-era5: cloud_cover (hourly) | INTEGRATE | offline D-28 sensitivity run (plan 16): ERA5 cloud for the same Set B hours |
| openmeteo-era5: ERA5-Land and ECMWF IFS model variants | OPT-OUT | not needed: one reanalysis sensitivity set is enough and keeps the request count under the cap |
| openmeteo-era5: other hourly variables | OPT-OUT | not needed: the preregistered outcome uses cloud only from this source |
| penticton: solar_flux_data/daily_flux_values/fluxtable.txt | INTEGRATE | offline D-28 acquisition (plan 16): daily flux for the trailing 30-day mean, parsed with parse_flux |
| penticton: other flux or radio-burst products | OPT-OUT | not needed: only the daily observed flux is used |
