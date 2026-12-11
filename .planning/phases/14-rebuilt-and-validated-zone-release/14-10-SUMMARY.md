---
phase: 14-rebuilt-and-validated-zone-release
plan: "10"
subsystem: app-release-cache
requirements-completed: ["ZREL-03", "ZREL-04"]
completed: 2026-12-09
status: complete
---

# Plan 14-10 summary

Versioned cache entries retain their own release and profile. The design discovers the active release on first lookup and after one day, because a pinned prior release may remain bundled and never return 409. It pins other reads, handles 409 rediscovery and backs off after persistence failures. Eight isolated rehearsal tests exercise activation, interrupted prune, storage full, prefs failure, corrupt release, cross-profile rollback, authoritative missing coverage and a late response after clearing. Saved SQLite, Hive locations, GetStorage and unrelated prefs matched in every scenario.
