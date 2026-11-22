---
status: complete
quick_id: 261122-ev1
---

# Quick 261122-ev1 Summary

**Bug:** After a failed GPS fix astrContextProvider is an AsyncError(LocationSelectionRequired). Riverpod 2.x rethrows on `.value` for an error state, so the visibilityProvider and Home listeners threw on the next manual pick (previous = error). `fetchData` never ran, so Home loaded forever (UAT phase 10, test 3).

**Fix:** `.valueOrNull` at six reads: home_screen.dart (2), visibility_provider.dart (3), bortle_provider.dart (1). Other astrContextProvider reads already use `.asData?.value`.

**Test:** test/features/dashboard/presentation/providers/visibility_context_error_test.dart. Fails without the fix (fetch never called), passes with it. Dashboard and context suites: 397 passed.

**Not confirmed on a device.** Re-run UAT tests 3 and 17 on the simulator with no location set.
