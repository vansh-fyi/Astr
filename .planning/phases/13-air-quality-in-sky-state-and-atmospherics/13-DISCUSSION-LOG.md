# Phase 13: Air quality in sky state and Atmospherics - Discussion Log

> **Audit trail only.** Do not use as input to planning, research, or execution agents.
> Decisions are captured in CONTEXT.md — this log preserves the alternatives considered.

**Date:** 2026-12-08
**Phase:** 13-Air quality in sky state and Atmospherics
**Areas discussed:** AQI standard and badge, Missing-AOD behaviour, Aerosol model and validation, Fetch cache and refresh

---

## AQI standard

| Option | Description | Selected |
|--------|-------------|----------|
| US AQI | 0-500 scale, Open-Meteo `us_aqi` | ✓ |
| European AQI | `european_aqi`, different bands | |
| Follow device region | Two scales, switch to explain | |

**User's choice:** US AQI

## Badge content

| Option | Description | Selected |
|--------|-------------|----------|
| Always show value | "US AQI 42" with category tint | ✓ |
| Show only when not Good | Appears above 50 | |
| Category word only | No number | |

**User's choice:** Always show value

## Missing AOD

| Option | Description | Selected |
|--------|-------------|----------|
| Compute with disclosed default | Assumed AOD, result marked partial | ✓ |
| Withhold aerosol-dependent parts | No verdict until AOD arrives | |
| Treat as clean air | Zero AOD, no disclosure | |

**User's choice:** Compute with disclosed default

## Aerosol model

| Option | Description | Selected |
|--------|-------------|----------|
| Extinction plus moonlight | AOD raises k_V and the moonlight term | ✓ |
| Extinction only | Star dimming only | |
| Researcher decides | Bounded by roadmap rules | |

**User's choice:** Extinction plus moonlight

## Fetch and retention

| Option | Description | Selected |
|--------|-------------|----------|
| Separate source, same window | Own repository, today ±2 days | ✓ |
| Bundle with weather call | Couples failure states | |
| Researcher decides window | Same source, research sets window | |

**User's choice:** Separate source, same window

## Validation evidence

| Option | Description | Selected |
|--------|-------------|----------|
| Published reference + regression cases | Cited check plus vectors in three languages | ✓ |
| Also compare to measured sky data | Needs SQM/station data | |
| Researcher decides | | |

**User's choice:** Published reference + regression cases

## Stale rules

| Option | Description | Selected |
|--------|-------------|----------|
| Valid-hour match, labelled stale | Cached hour usable only if it covers the selected hour | ✓ |
| Short TTL then hide | Loses offline recovery | |
| Researcher decides | | |

**User's choice:** Valid-hour match, labelled stale

## Closing request (free text)

**User's choice:** Asked for deep academic research to formulate a scientifically grounded metric linking AQI to the sky model, with citations, published on the website sky-science docs.
**Notes:** Recorded as D-10. It conflicts with AIR-03's "AQI is not optical depth", so the researcher must decide whether a defensible mapping exists. If not, AQI stays display-only.

## Claude's Discretion

Retention period, cache budget, attribution wording, category colours, repository naming, Atmospherics layout, regression fixtures.

## Deferred Ideas

European AQI / regional switching; measured SQM validation; twilight colour and ISS stay separate.
