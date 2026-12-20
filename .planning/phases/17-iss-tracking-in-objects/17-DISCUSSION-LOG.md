# Phase 17: ISS tracking in Objects - Discussion Log

> **Audit trail only.** Decisions are in 17-CONTEXT.md.

**Date:** 2026-12-20
**Areas discussed:** Trusting the orbit, Observer height, ISS page and pass list, Likely visible

## Trusting the orbit

**Orbit-data age limit**
- ✓ Measure against NASA
- Set a stated limit
- Build now, stay off

**Manoeuvres**
- ✓ Note plus refresh
- Detect jumps
- Science page only

**After a CelesTrak error (user first asked what people would see)**
- ✓ Long cool-off
- Resume on app update
- Manual retry

**If NASA files are unusable**
- ✓ Stop and ask me
- Use a stated limit
- Ship without ISS

## Observer height

**Height source**
- ✓ Weather elevation
- Phone GPS first
- Assume sea level

**No elevation available**
- ✓ --:-- with pill
- Assume sea level

## ISS page and pass list

**Page lead**
- ✓ Next visible pass
- Live position
- Pass list first

**Days ahead**
- ✓ As far as trusted
- Tonight only
- Always 10 days

**Unseen passes**
- ✓ Visible first, rest hidden
- All in one list
- Two sections

**Pass row**
- ✓ Compact, expands
- Everything visible
- Time and height only

## Likely visible

**Darkness**
- ✓ Sun 6 degrees below
- Sun 18 degrees below
- Sun 12 degrees below

**Cloud**
- ✓ Keep it, show cloud
- Downgrade it
- Ignore cloud

**Low passes**
- ✓ At least 10 degrees
- At least 20 degrees
- Any height

## Claude's Discretion
Shadow model, partial-shadow labelling, update rate, loading and no-pass states.

## Deferred Ideas
None.
