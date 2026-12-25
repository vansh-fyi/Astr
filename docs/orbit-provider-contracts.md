# Live orbit providers (Phase 16, CAT-07, D-09)

Status: 2026-12-20. The clients are built and tested with fake transports. **A refused CelesTrak request still stops the app's CelesTrak requests for good**; the recovery of decision D-04 is built and exercised with test doubles only ([Recovery after a refusal](#recovery-after-a-refusal-d-04-test-injection-only)). **One live smoke test ran on 2026-12-20** (macOS: one SBDB lookup, one CelesTrak element request, both answered). The observing service and the owned cache call them ([Runtime contracts, orbit solutions](runtime-contracts.md#orbit-solutions-phase-16-plan-06)); no screen did until 2026-12-25. From that date, opening the station's route sends this client's first request from a person's device (`CATNR=25544`, `FORMAT=CSV`, under the investigation-only policy), because the owner enabled a provisional 1 day element age for the station ([orbit qualification, section 9](iss-orbit-qualification.md#9-the-owners-provisional-iss-only-limit-2026-12-25)). The automatic retry after a 500 or 503 stays off.

## Source gates

Astr is live-only for both providers: the device asks the provider directly, and Astr hosts, mirrors and publishes none of the answers.

| Question | SBDB | Where it is recorded |
| --- | --- | --- |
| May the app call it | Yes, by the owner's approval A (2026-12-19) | [Reference and identity inputs](observing-reference-inputs.md), `sbdb-live` |
| May Astr publish the data | Not sought; declined | same |
| Rights matrix row | `jpl-sbdb`, `live-only-uncleared`, gate G1, request drafted and unsent | [Source matrix](data/catalogue-source-matrix.json) |

A request also needs, at run time, both a platform with live access and an `OrbitProviderAccess` made from the source approval and the exact contact string. Without them a client answers `unsupportedPlatform` or `notApproved` and opens nothing.

- **Contact.** `Astr/<app version> (https://github.com/vansh-fyi/Astr)`, and nothing else. Any other string, such as one carrying an email address, is refused. The app supplies its own version.
- **Web.** `createOrbitProviderTransport` returns an unsupported transport. JPL forbids embedding these APIs in a website.
- **Transport.** HTTPS to `ssd-api.jpl.nasa.gov` and `celestrak.org` only, no redirect followed, no retry inside the transport, one connection per request closed afterwards. The body is read only for status 200, within a byte and a time limit.
- **Logs.** A result's text holds the outcome and HTTP status only: no payload, element, identifier or contact.

## JPL SBDB

### Policy, as read on 2026-12-19

- [API fair use](https://ssd-api.jpl.nasa.gov/doc/index.php) (page SHA-256 `a001b7508e54e6a180a8bc8ff7a4969056901b81c45ae5a384b2dc4269a7af85`): one request at a time; cache and reuse where practical; back off on errors; identify product, version and contact; no website embedding; check the response version.
- [SSD FAQ](https://ssd.jpl.nasa.gov/faq.html) (`2480fefc0c49df0706a772822ae3497461fc0f89da72e0aa99d4b4113ef5da66`): no permission is needed to publish information from the site, the data are considered public domain, and no NASA, Caltech or JPL endorsement may be implied. It recommends a source citation. Older repository wording says the FAQ asks publishers for permission; the [source matrix](data/catalogue-source-matrix.json) and [catalogue specification](catalogue-spec.md) still record that reading, and this project keeps its live-only rule either way.
- [SBDB API 1.3](https://ssd-api.jpl.nasa.gov/doc/sbdb.html) (`a7361e4de7c45407c2d929f3ec40db3bcedd4312fd322fe8a854b37065311390`, fetched once for this plan and kept in the git-ignored cache): the fields and status codes used below.

### Request

`GET https://ssd-api.jpl.nasa.gov/sbdb.api?{spk|des}=<id>&full-prec=true&phys-par=true&nv-fmt=jd`

`<id>` is an SPK ID (7 to 9 digits) or one exact designation: a numbered asteroid, a numbered comet or fragment (`73P-C`), an unnumbered comet with its prefix (`C/2025 N1`), or a provisional or survey asteroid designation. Names and wildcards are not accepted, so no search can be made.

### What is accepted

A record is used only when all of these hold; otherwise no solution exists for the caller.

- `signature` states version `1.3` and the SBDB source.
- The object returned is the one asked: the same SPK ID, or the same designation. JPL omits the prefix of an unnumbered comet, so the prefix is restored before comparing; an asteroid never answers a comet's designation, and a fragment never answers its parent's.
- The object and orbit blocks name the same orbit solution.
- The frame is heliocentric ecliptic J2000; `q` is in au, the angles in degrees, `tp` in TDB; every element is present once, finite and in range.

The solution keeps, separately: SPK ID, designation, fragment letters and full name; orbit solution ID; osculation epoch as a TDB Julian date; the elements; condition code; data arc; first and last observation; solution time; who computed it; `not_valid_before` and `not_valid_after`; names of the fitted model parameters; H and G or M1 and K1 when both are stated; the fetch time in UTC; and the payload with its SHA-256. The payload is for the owned cache only.

When JPL states a validity limit, the small-body model now refuses dates outside it as `orbitOutsideValidity`.

### Outcomes

| Answer | Outcome |
| --- | --- |
| 200 with the matching record | the solution |
| 200 "specified object was not found" | `noRecord`: SBDB holds nothing under this identifier. It is not proof that no such object exists. |
| 200 for another object or solution | `identityMismatch` |
| 200 of another API version | `unsupportedVersion` |
| 200 in another frame or unit | `unsupportedSolution` |
| 200 unreadable | `malformed` |
| 300, or a list | `ambiguous`; no object is chosen |
| 400, 405 | `rejected` |
| any other status, redirects included | `providerError` with the status |
| body over 256 KiB | `tooLarge` |
| nothing within 20 s | `timeout` |
| no connection, or a broken answer | `offline` |

None of these states that an object is absent from the sky, and none removes an identity.

### Request discipline

- One SBDB request is open at a time across all objects. Equal requests share one answer.
- The client never retries. After a failure it waits, and the next call is the caller's.
- After a server status the wait is 1, 2, 4 … minutes up to 1 hour; a 403 waits 1 hour; a stated `Retry-After` in seconds is honoured up to 24 hours. After an outage or timeout it is 5, 10, 20 … seconds up to 15 minutes. A wait applies to every object (`backingOff`).
- An answer that would not change on repeating (`noRecord`, `ambiguous`, `rejected`, `identityMismatch`, `unsupportedSolution`, `malformed`, `tooLarge`) is repeated for 1 hour without a request. A changed API version also makes every object wait 1 hour.
- Waits are held in memory and start again with the app. The client keeps no solution; retention is the owned cache's (plan 16-06).

The wait lengths are Astr's choices; JPL states no numbers.

## CelesTrak GP and SATCAT

### Policy, as read on 2026-12-19

- [Usage policy](https://celestrak.org/usage-policy.php), updated 2026-11-16 (page SHA-256 `7c8aba3d622238f98bcaeb6df6d1ccb5812e980131a2646dbf8a9844640f930e`): download only what is needed, when it is used, once per update; GP updates every 2 hours, the SATCAT once or twice a day; use CSV and compression; software must stop on any response that is not HTTP 200 and report it to a person; after 500 or 503 nothing may be requested for at least 15 minutes; repeated errors lead to a firewall block of the address.
- [GP documentation](https://celestrak.org/NORAD/documentation/gp-data-formats.php) (`269ed74fbd6681abc3001e517d5944f0b8c00d3161a5041af85bd7085eef4234`): `CATNR` takes 1 to 9 digits; CSV omits `CENTER_NAME`, `REF_FRAME`, `TIME_SYSTEM` and `MEAN_ELEMENT_THEORY` when they are Earth, TEME, UTC and SGP4.
- [SATCAT format](https://celestrak.org/satcat/satcat-format.php) (`b001b18b3b4e418cbca91fd4e6bbbc72c347a42068319436fedda5ad220f200c`, fetched once for this plan and kept in the git-ignored cache): the query and the `DECAY_DATE` column.

| Question | CelesTrak | Where it is recorded |
| --- | --- | --- |
| May the app call it | Yes, under the usage policy and D-09 | [Reference and identity inputs](observing-reference-inputs.md), `celestrak-live` |
| May Astr publish the data | Declined | same |
| Rights matrix row | `celestrak`, `live-only-uncleared`, gate G1, request drafted and unsent | [Source matrix](data/catalogue-source-matrix.json) |

The contact string, the platform rule and the transport are those of SBDB above. The native transport asks for gzip.

### Requests

- `GET https://celestrak.org/NORAD/elements/gp.php?CATNR=<n>&FORMAT=CSV`
- `GET https://celestrak.org/satcat/records.php?CATNR=<n>&FORMAT=CSV`, only when the first one holds no element set.

`<n>` is one catalogue number of 1 to 9 digits, kept as text. The Sky Map satellite layer also requests `GET https://celestrak.org/NORAD/elements/gp.php?GROUP=active&FORMAT=CSV` on explicit opt-in. It shares the serial queue, contact, transport, two-hour GP cadence per query and global stop. The active group is capped at 8 MiB. One on-device copy in the lazy Hive box `skyMapActiveGpV1` is keyed by the UTC request timestamp. A restart inside the interval reuses only the matching copy. If it is missing, Sky Map shows the next update time on the device clock and completes the pending request once eligible while the layer is visible. A stop still blocks requests. The app sends no observer coordinates. It excludes duplicate numbers and malformed rows and does not publish the response.

### What is accepted

An individual lookup is used only with exactly one data row, unique column names, well-formed quoting and line ends, the number asked, `EPHEMERIS_TYPE` 0, any stated theory, frame, centre and time scale equal to SGP4, TEME, Earth and UTC, finite elements in range and a calendar epoch that exists. It keeps the number, name, international designator, the UTC epoch, the seven SGP4 elements, the element set counter, the fetch time and the payload with its SHA-256. The solution ID is `<number>@<epoch>`.

### Outcomes

| Answer | Outcome |
| --- | --- |
| one matching row | the element set |
| no element set, and the catalogue states a decay date | `decayed`, with name, designator and date |
| no element set, catalogued without a decay date | `noCurrentElements`, with name and designator |
| no element set and no catalogue record | `noRecord`: not proof that no such object exists |
| another number | `identityMismatch` |
| SGP4-XP, or another frame or time scale | `unsupportedSolution` |
| several rows | `ambiguous` |
| 200 unreadable | `malformed` |
| any status but 200 | `providerStopped`, with the status |
| body over 16 KiB | `tooLarge` |
| nothing within 20 s | `timeout` |
| no connection, or a broken answer | `offline` |
| no request made: waiting after a failure, or inside the update interval with no answer held | `backingOff`, `cadenceWait` |
| no request made: the record of requests cannot be read or written | `policyStateUnavailable` |

Once the element query has said there is no element set, the catalogue can only add detail. If its request fails (offline, timeout, too large, back-off, a refused status) or its answer cannot be read exactly (unreadable, another number, several rows), the object reads `noCurrentElements` without name or decay date; a refused status still stops every request. The `identityMismatch`, `ambiguous`, `malformed`, `providerStopped` and transport outcomes above therefore come from the catalogue query as `noCurrentElements`.

The decay date and the identity are only as good as the catalogue answer held in memory. If that request failed, or the app restarted within 12 hours of it, an object with no element set reads `noCurrentElements` without name or decay date.

An empty answer is recognised as a header without rows, or the texts `No GP data found` and `No SATCAT records found`. The documentation read does not state these texts. **They are still unverified:** the live check of 2026-12-20 received elements, not an empty answer. Any other text reads as `malformed`, never as absence.

### Request discipline

- One CelesTrak request is open at a time. Equal requests share one answer.
- One object's elements are asked at most once in 2 hours and its catalogue record once in 12 hours, also across restarts: the time is written **before** the request leaves. Inside the interval the client repeats its last answer, or after a restart says `cadenceWait`.
- A request that got no answer at all (`offline` before any response) is not counted, so a device that was offline can ask again once it reconnects. The transport cannot prove that such a request never reached the server. After it, or after a timeout or broken answer, all requests wait 5, 10, 20 … seconds up to 15 minutes. A timeout or broken answer still counts towards the interval.
- **Any status but 200 stops every CelesTrak request**, queued ones included. The stop records the status, the query and the time, survives restarts, and in the app never lifts by itself. If it cannot be written it is held in memory and written at the next call that can; closing the app before then loses it.
- `resumeAfterInvestigation` lifts it, given a written finding, and for 500 and 503 only after 15 minutes. The interval of the object asked still holds.
- If the record cannot be read or written, no request is made (`policyStateUnavailable`). Recovering an unreadable record first becomes a stop with the 15-minute pause.

The record (`IProviderPolicyStore`, `HiveProviderPolicyStore` for the app) holds the stop, the last finding, and catalogue numbers with the time of their last request. Each write drops the times whose interval has passed. It holds no name, element or payload. It sits outside the Recents and ownership rules, because it must survive the eviction of an object.

### Recovery after a refusal (D-04, test injection only)

| | |
| --- | --- |
| Intended (owner decision D-04, 2026-12-20) | About 24 hours after a 500 or 503 the app tries once by itself; any other refusal holds until the app is updated. No Retry button. **No person investigates before the retry.** A saved orbit keeps working inside its own limit meanwhile. |
| What runs on a device | Neither. Every refusal stops CelesTrak requests until a written finding, and nothing in the app supplies one. |
| Authorization | Open. No clarification has been obtained or requested. |
| Disposition (plan 17-10, 2026-12-21) | **Keep stopped.** No written CelesTrak clarification and no documented, owner-approved reading from the published policy exists, and an owner preference alone is not provider permission. No message was sent, no live request was made, and the production composition still passes `investigationOnly` (no file under `lib/` other than the client names `CelestrakRecoveryPolicy`). D-04 therefore stays open, and so does ISS-04 acceptance. The fake-clock tests passing says nothing about permission. |

`CelestrakOrbitClient` defaults to `CelestrakRecoveryPolicy.investigationOnly`, and the app's provider composition passes nothing else. `CelestrakRecoveryPolicy.automatic` is marked for tests only, so the analyzer warns if other app code chooses it.

**The tension.** CelesTrak's usage policy, as read on 2026-12-19, says software must stop on any response that is not 200 **and report it to a person**, and that after 500 or 503 nothing may be requested for at least 15 minutes. A 24-hour wait is well past the 15 minutes. A retry that nobody has looked into does not meet the reporting and investigation rule, and an update of the app is not an investigation either. Nothing in the app reports a refusal to anyone. Repeated errors lead to a firewall block of the person's address.

**Before the policy may run in the app**, one of these must be written down here: CelesTrak's own clarification that an unattended retry after a 500 or 503, and a new attempt after an app update, are acceptable; or an owner-approved reading that shows from CelesTrak's published policy why they comply. Owner approval to keep working is not that evidence. The change is then to choose the policy in `orbitProviderClientsProvider` and remove the test-only marker.

**No Retry.** A screen showing this stop must offer no Retry control, under either policy.

Under the test policy:

| Case | Behaviour |
| --- | --- |
| A 500 or 503 | Every request stops, as above. The record keeps the status, the query, the UTC time of the stop, the time the wait runs from and the contact string, which carries the app version. |
| A request inside 24 hours | Nothing leaves. The answer states the earliest time of an attempt. |
| The first request at or after 24 hours | One attempt leaves. It is marked spent in the same write as its request time, before it leaves. Calls queued behind it wait for its outcome. |
| The attempt gets a complete 200 | The stop is removed and requests continue. A body that cannot be read is still `malformed`. |
| The attempt gets a 500 or 503 | A new stop, and another 24 hours. |
| The attempt gets another status | A new stop that holds for this app version. |
| Any other status | Every request stops for this app version. No wait lifts it. |
| The first request of another app version | The stop ends and the request leaves. Another refusal stops that version. A build number alone, with the same version name, is not an update; an older version counts as another one. |
| An update during a 500 or 503 wait | The wait is not shortened. |
| No complete answer (offline, timeout, broken or oversized body) | The stop stands and waits 24 hours from this attempt. |
| The attempt cannot be recorded | No request leaves (`policyStateUnavailable`). |
| Its outcome is never recorded (the write fails, or the app ends first) | The stop on disk has no attempt due, so it stays until another app version. |
| A stop with no recorded version: one made under the app's policy, one of an unreadable record, or any written before this rule | Never lifted by a wait or an update. |
| A stop whose fields cannot be read | No request (`policyStateUnavailable`). |

There is no timer and no background request: an attempt leaves only when a caller asks for an element set. The update interval and the outage waits above still apply. The record stays version 1 with two optional stop fields, so an older build reads a newer stop as a plain stop. A written finding still lifts a stop under either policy.

A saved element set is served through a refusal with its original fetch time, and its element age is judged on its own: a stop neither extends nor shortens it.

### Open points

- **Decision recorded 2026-12-21 (17-10): keep stopped.** To resume, either obtain CelesTrak's written statement that an unattended retry about 24 hours after a 500 or 503 (and a new attempt after an app update) is acceptable, or write down here an owner-approved reading of the published policy that shows why it complies. Then choose the policy in `orbitProviderClientsProvider` and remove the test-only marker.
- **No route in the app calls `resumeAfterInvestigation`.** As built, one refused request on a person's device stops satellite fetching there for good. The owner has decided what should happen (D-04); whether CelesTrak's policy allows it is open ([Recovery after a refusal](#recovery-after-a-refusal-d-04-test-injection-only)).
- **Shared addresses.** The limits are kept per device. CelesTrak counts per network address, so many devices behind one address can still be blocked. Astr runs no relay, and this stays unmeasured.

## Evidence

`test/features/catalog/data/repositories/orbit_provider_client_test.dart`, with made-up payloads and fake transports; the recovery cases there and in `test/features/catalog/data/services/catalogue_orbit_integration_test.dart` use an injected clock, and no live request has exercised them. Two groups read real captures from the git-ignored cache and are skipped where they are absent: the seven SBDB responses of plan 16-03 (made without `nv-fmt=jd`; they state no validity limit) and every row of the two CelesTrak element snapshots of plan 16-09. No SATCAT or empty-answer capture exists.

These are fixture results. The one live check (plan 16-08, 2026-12-20, `integration_test/orbit_provider_native_smoke_test.dart`, macOS) got one asteroid solution and one near-Earth element set through these clients. Not established: a live comet or empty answer, phone behaviour, and whether many devices behind one address stay within the providers' limits.
