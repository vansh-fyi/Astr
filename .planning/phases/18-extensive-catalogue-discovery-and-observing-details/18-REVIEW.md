---
phase: 18-extensive-catalogue-discovery-and-observing-details
reviewed: 2026-12-26T08:20:33Z
depth: standard
files_reviewed: 37
files_reviewed_list:
  - docs/catalogue-spec.md
  - docs/orbit-provider-contracts.md
  - docs/runtime-contracts.md
  - lib/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart
  - lib/features/catalog/data/repositories/catalogue_name_hold.dart
  - lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
  - lib/features/catalog/data/repositories/catalogue_search_repository.dart
  - lib/features/catalog/data/repositories/celestrak_orbit_client.dart
  - lib/features/catalog/data/repositories/fixed_sky_discovery.dart
  - lib/features/catalog/data/repositories/orbit_provider_transport.dart
  - lib/features/catalog/data/repositories/satcat_discovery.dart
  - lib/features/catalog/data/repositories/sbdb_discovery.dart
  - lib/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_search_provider.dart
  - lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
  - lib/features/catalog/presentation/screens/object_detail_screen.dart
  - test/features/catalog/data/owned_cache/catalogue_detail_snapshot_test.dart
  - test/features/catalog/data/repositories/catalogue_search_repository_test.dart
  - test/features/catalog/data/repositories/fixed_sky_discovery_test.dart
  - test/features/catalog/data/repositories/orbit_provider_client_test.dart
  - test/features/catalog/data/repositories/satcat_discovery_test.dart
  - test/features/catalog/data/repositories/sbdb_discovery_test.dart
  - test/features/catalog/presentation/providers/catalogue_search_provider_test.dart
  - test/features/catalog/presentation/providers/catalogue_visibility_provider_test.dart
  - test/features/catalog/presentation/providers/object_input_state_test.dart
  - test/features/catalog/presentation/screens/catalogue_search_screen_test.dart
  - test/features/catalog/presentation/screens/object_detail_screen_test.dart
  - website/content/catalogue-paths.mdx
  - website/content/planets-sky.mdx
  - website/content/source/lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart
  - website/content/source/lib/features/catalog/data/repositories/catalogue_search_repository.dart
  - website/content/source/lib/features/catalog/data/repositories/celestrak_orbit_client.dart
  - website/content/source/lib/features/catalog/data/repositories/fixed_sky_discovery.dart
  - website/content/source/lib/features/catalog/data/repositories/satcat_discovery.dart
  - website/content/source/lib/features/catalog/data/repositories/sbdb_discovery.dart
  - website/content/source/lib/features/catalog/presentation/providers/catalogue_search_provider.dart
  - website/content/source/lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart
findings:
  critical: 1
  warning: 3
  info: 0
  total: 4
status: issues_found
---

# Phase 18 code review

This standard review covers the changes from plans 18-18 through 18-21 between `43cdb880` and `dff161b9`. It covers changed hunks and their call sites, tests and contracts. The eight scoped website source copies matched the corresponding app files. The earlier report and its finding IDs are available at `43cdb880`.

## Narrative Findings (AI reviewer)

### CR-01 — Rise and set can describe the previous version of the object

**Severity** Critical

**File** `lib/features/catalog/presentation/screens/object_detail_screen.dart:534`

**Issue** The position now uses a content-sensitive `CatalogueObjectKey`. The Rise and set section still passes a `CelestialObject` to `objectEventsStateProvider`, whose state, result and input families compare objects by ID alone. The event calculation reads right ascension and declination from the object it captured when the family instance was first created. While the observer and civil day stay the same, reloading an object with the same ID and corrected coordinates can display the new altitude beside rise and set times calculated for the old coordinates. Event Retry also resolves to the family instance with the original object. The same-ID regression test in plan 18-21 checks position and guidance, and the plan documents the remaining event issue.

**Fix** Key event computation, state and Retry by the fields that determine the event calculation. Update the shared consumers together and extend the same-ID test to assert that the event engine receives the replacement coordinates and the screen displays the resulting times.

### WR-01 — A full SATCAT name record loses a valid cooldown on cancellation

**Severity** Warning

**File** `lib/features/catalog/data/repositories/celestrak_orbit_client.dart:812`

**Issue** At 64 active name records, admitting a new name removes the oldest live entry before the new request is sent. If a supersession cancels the new request during admission, `reportNotSent` deletes only the new key at line 880. The earlier name's 12-hour cooldown is already gone even though no new request left. On restart, the earlier name can be sent again inside its advertised cadence. A successful admission for a 65th distinct name also removes a still-active deadline.

**Fix** Prune expired entries before enforcing the capacity. When all 64 slots are active, defer new names until a slot expires so bounded storage and the per-name cadence both hold. Test cancellation at capacity and repeat the oldest name after reconstructing the client from the retained record.

### WR-02 — A missing HTTP status can erase the count for a SATCAT request that reached the service

**Severity** Warning

**File** `lib/features/catalog/data/repositories/orbit_provider_transport.dart:356`

**Issue** Discovery classifies every exception before response headers as `offline`. A connection can fail while the client awaits headers even though the request reached the service. The registry forwards the `offline` fault to the CelesTrak policy, which removes the request timestamp at `celestrak_orbit_client.dart:854`–`863`. The new durable name cadence therefore permits another request after the short offline backoff in a case where the original send may already count.

**Fix** Revoke the cadence record only when the transport confirms it never sent the request. Preserve the timestamp for ambiguous pre-header failures and apply the transport backoff. Test the policy with a transport that reports an ambiguous failure while awaiting headers.

### WR-03 — A body failure can shorten a provider's stated wait

**Severity** Warning

**File** `lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart:821`

**Issue** The transport reads a response body for HTTP 300 regardless of operation. For an operation where 300 is a failure, such as Sesame, the header callback records the server's `Retry-After` deadline. If the body then fails or times out, the registry unconditionally records a transport failure and replaces the established deadline with the transport ladder's initial five seconds. The same path can shorten a generic server wait when the response omits the header.

**Fix** Preserve a wait already established by an HTTP failure status when subsequent body processing fails. Keep normal transport backoff for requests without an HTTP failure deadline. Test a non-answer status with a stated wait followed by a body error or timeout.

## Verification

- `node website/scripts/sync-source.mjs --check` passed. All 150 source copies matched.
- Dart analysis of `lib/features/catalog` and `test/features/catalog` completed with 35 and 174 informational diagnostics respectively, with no warnings or errors.
- The focused Flutter test command stopped before running tests because the SDK could not write its global `engine.stamp`.
- Website build, browser, device, screenshot and live provider checks were not run for this review.
