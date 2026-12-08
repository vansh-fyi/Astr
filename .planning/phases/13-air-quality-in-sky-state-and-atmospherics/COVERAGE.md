# API Coverage — Open-Meteo Air Quality API (CAMS)

> Full coverage by default. Opt-outs are explicit, reasoned decisions.
> Surface enumerated from https://open-meteo.com/en/docs/air-quality-api on 2026-12-08 (17 request parameters, 32 hourly/current variables, 3 domain options, 9 response fields). Endpoint: `https://air-quality-api.open-meteo.com/v1/air-quality`, free, keyless, CC BY 4.0, non-commercial.
> Phase 13 decisions that shape this matrix: D-01 (US AQI only), D-07 (AQI is display-only), D-08 (separate source, same window as weather), D-10 (research scope is AOD550). RESEARCH OQ1 (domain pin) is a proposal, so the domain rows below are flagged assumptions.

| capability | decision | reason |
|---|---|---|
| us_aqi | INTEGRATE | |
| aerosol_optical_depth | INTEGRATE | |
| hourly | INTEGRATE | |
| latitude | INTEGRATE | |
| longitude | INTEGRATE | |
| timezone | INTEGRATE | |
| timeformat | INTEGRATE | |
| past_days | INTEGRATE | |
| forecast_days | INTEGRATE | |
| domains=cams_global | INTEGRATE | |
| response latitude, longitude (grid identity) | INTEGRATE | |
| response hourly_units | INTEGRATE | |
| response elevation | INTEGRATE | |
| response utc_offset_seconds, timezone, timezone_abbreviation | INTEGRATE | |
| response generationtime_ms | OPT-OUT | not needed: a server timing figure, not data about the place or time |
| domains=auto | OPT-OUT | explicitly out of scope: mixes two models per variable and never names the model, so provenance is ambiguous (RESEARCH OQ1, proposal) |
| domains=cams_europe | OPT-OUT | explicitly out of scope: returns no aerosol optical depth and fails over the Canary Islands (RESEARCH OQ1, proposal); recorded only as a test fixture |
| current | OPT-OUT | not needed: the hourly window already holds the selected hour and keeps one request per place |
| past_hours | OPT-OUT | not needed: past_days plus forecast_days cover the weather window |
| forecast_hours | OPT-OUT | not needed: past_days plus forecast_days cover the weather window |
| start_date | OPT-OUT | not needed: the window follows the weather window, not a date range |
| end_date | OPT-OUT | not needed: the window follows the weather window, not a date range |
| start_hour | OPT-OUT | not needed: hourly values are requested for the whole window |
| end_hour | OPT-OUT | not needed: hourly values are requested for the whole window |
| cell_selection | OPT-OUT | not needed: the default land cell matches the weather request; revisit only if the owner asks |
| apikey | OPT-OUT | not needed: the free tier is keyless and the owner's Worker is deliberately not used |
| us_aqi_pm2_5 | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| us_aqi_pm10 | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| us_aqi_nitrogen_dioxide | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| us_aqi_ozone | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| us_aqi_sulphur_dioxide | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| us_aqi_carbon_monoxide | OPT-OUT | not needed: D-01 shows the consolidated US AQI only |
| european_aqi | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| european_aqi_pm2_5 | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| european_aqi_pm10 | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| european_aqi_nitrogen_dioxide | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| european_aqi_ozone | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| european_aqi_sulphur_dioxide | OPT-OUT | explicitly out of scope: European AQI is a deferred idea in CONTEXT |
| pm10 | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07); raw pollutants feed no screen |
| pm2_5 | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07); raw pollutants feed no screen |
| carbon_monoxide | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07) |
| nitrogen_dioxide | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07) |
| sulphur_dioxide | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07) |
| ozone | OPT-OUT | not needed: AQI is display-only and is delivered consolidated (D-07) |
| carbon_dioxide | OPT-OUT | not needed: no screen or model term uses it |
| ammonia | OPT-OUT | not needed: no screen or model term uses it |
| methane | OPT-OUT | not needed: no screen or model term uses it |
| dust | OPT-OUT | not needed: AOD550 is the total-column optical depth and already includes dust; adding it would count the same haze twice (D-06) |
| uv_index | OPT-OUT | explicitly out of scope: not part of the sky-state or AQI scope of this phase |
| uv_index_clear_sky | OPT-OUT | explicitly out of scope: not part of the sky-state or AQI scope of this phase |
| alder_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
| birch_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
| grass_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
| mugwort_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
| olive_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
| ragweed_pollen | OPT-OUT | explicitly out of scope: pollen is not part of this phase |
