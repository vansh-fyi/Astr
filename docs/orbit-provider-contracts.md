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
- **Transport.** HTTPS to `ssd-api.jpl.nasa.gov` and `celestrak.org` only, no redirect followed, no retry inside the transport, one connection per request closed afterwards. The body is read only for status 200 (and, for a catalogue discovery request, for the HTTP 300 that is JPL's list of several matches), within a byte and a time limit.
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
- After a server status the wait is 1, 2, 4 … minutes up to 1 hour; a 403 waits 1 hour; a stated `Retry-After` is honoured up to 24 hours, whether it is given as whole seconds or as an HTTP date (`Wed, 21 Oct 2026 07:28:00 GMT`, read as the time from now). A stated zero, a date that is already past, a signed or fractional value, a list, an obsolete date form or anything else is read as no wait stated, so the generic step applies and a back-off is never shortened; a value of more than 7 days is cut to 7 days before the 24 hour cap. After an outage or timeout it is 5, 10, 20 … seconds up to 15 minutes. A wait applies to every object (`backingOff`).
- An answer that would not change on repeating (`noRecord`, `ambiguous`, `rejected`, `identityMismatch`, `unsupportedSolution`, `malformed`, `tooLarge`) is repeated for 1 hour without a request. A changed API version also makes every object wait 1 hour.
- Waits are held in memory and start again with the app. The client keeps no solution; retention is the owned cache's (plan 16-06).
- Since plan 18-06 the app builds this client with the search's registry, so the catalogue search's JPL requests and this client's share the queue and the wait ([Catalogue discovery operations](#catalogue-discovery-operations-phase-18-plan-04), "JPL small-body discovery"): one SBDB request is open at a time whoever asked.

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

`<n>` is one catalogue number of 1 to 9 digits, kept as text. The Sky Map satellite layer also requests `GET https://celestrak.org/NORAD/elements/gp.php?GROUP=active&FORMAT=CSV` on explicit opt-in. It shares the serial queue, contact, transport, two-hour GP cadence per query and global stop. The active group is capped at 8 MiB. One on-device copy in the lazy Hive box `skyMapActiveGpV1` is keyed by the UTC request timestamp. The request timestamp controls download cadence. Sky Map can separately read the last successful copy across restarts and failed downloads, while each orbit must still be usable at the selected sky time. With no copy during a cadence wait, Sky Map shows the next update time on the device clock and completes the pending request once eligible while the layer is visible. A stop still blocks requests. The app sends no observer coordinates. It excludes duplicate numbers and malformed rows and does not publish the response. The Objects search may read that one copy without causing a request ([Catalogue discovery operations](#catalogue-discovery-operations-phase-18-plan-04), "Active satellites from the map's saved copy").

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
- A request counted and then cancelled before it left (the catalogue search superseding its own request) is forgotten again and starts no wait. A request that got no answer at all (`offline` before any response) is not counted, so a device that was offline can ask again once it reconnects. The transport cannot prove that such a request never reached the server. After it, or after a timeout or broken answer, all requests wait 5, 10, 20 … seconds up to 15 minutes. A timeout or broken answer still counts towards the interval.
- **One record for every CelesTrak request of the app.** The catalogue search (SATCAT discovery, plan 18-07), element refreshes, the catalogue detail and the Sky Map's active group take turns in one queue, count their requests in this record and answer to this one stop ([CelesTrak SATCAT discovery](#catalogue-discovery-operations-phase-18-plan-04)).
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

## Catalogue discovery operations (Phase 18, plan 04)

The Objects search can ask the same services for an object that is not on the device. Each request is one **registered operation** with a fixed host, port 443, a fixed path and a short list of query parameters (`lib/features/catalog/data/repositories/catalogue_search_provider_registry.dart`). An adapter names an operation and passes parameters; it never builds an address. The table is a proposal: each adapter plan (18-05 to 18-07) confirms its operation against the service's own documentation and this table changes with it.

| Operation | Service queue | Host and path | Parameters | Stops on any non-200 |
| --- | --- | --- | --- | --- |
| `sesame_name` | `sesame` | `cds.unistra.fr/cgi-bin/nph-sesame/-oI/SNV` | the text, as the whole query | no |
| `sesame_designation` | `sesame` | same | the text, as the whole query | no |
| `vizier_gaia_dr3` | `vizier_gaia_dr3` | `tapvizier.cds.unistra.fr/TAPVizieR/tap/sync` | `request`, `lang`, `format`, `query` | no |
| `esa_gaia_dr3` | `esa_gaia_dr3` | `gea.esac.esa.int/tap-server/tap/sync` | `REQUEST`, `LANG`, `FORMAT`, `QUERY` | no |
| `jpl_sbdb_exact` | `jpl_sbdb` | `ssd-api.jpl.nasa.gov/sbdb.api` | `des`, `spk`, `full-prec`, `alt-des` | no; HTTP 300 is an ordinary answer |
| `jpl_sbdb_name` | `jpl_sbdb` | same | `sstr`, `full-prec`, `alt-des` | no; HTTP 300 is an ordinary answer |
| `celestrak_satcat_exact` | `celestrak_satcat` | `celestrak.org/satcat/records.php` | `CATNR`, `FORMAT` | yes |
| `celestrak_satcat_name` | `celestrak_satcat` | same | `NAME`, `FORMAT`, `MAX` | yes |

**Clearance.** Every operation is off until the owner clears that one operation by name (`CatalogueSearchClearance`). Clearing `sesame_name` clears nothing else, and nothing here follows from the orbit providers' approval above. The app's composition clears none. An uncleared operation is visibly unavailable (source state `unavailable`, reason `denied`), makes no request and opens no connection. A missing or malformed contact string (the same `Astr/<version> (https://github.com/vansh-fyi/Astr)` form as above) counts as not cleared. On the web every operation is unsupported.

**One request at a time per service.** Exchanges of one service wait in a queue. A search that is superseded, cleared or disposed cancels its exchanges: one still waiting is removed and **never sent**; one on the wire is aborted, which closes only the connection that exchange opened (each exchange has its own client, so an orbit request in flight is unaffected). A source the repository gave up on at its own limit (25 seconds in the app, a proposal; the gate's own request limit is 10 seconds) is cancelled like a superseded one, through a child token of its own that does not cancel the sibling sources: a queued request is removed and **never sent**, an active one is aborted, so a timed-out source is never dispatched or counted against a cadence or stop record later, and Retry asks afresh. A Retry or Load more guard belongs to the search that took it, so a replaced search's late finish frees nothing of the new one. The query text and the device's network address reach a service the moment its request leaves; a cancelled request may therefore already have been seen.

**Accounting survives cancellation.** The status a service sent is recorded as soon as it is seen, before the body is read, and counts whatever happens next (cancelled, interrupted, over the byte limit). The transport reads the `Retry-After` header with the status and hands the stated wait to the status callback in the same call, so the registry records the status together with its stated wait as soon as the headers arrive; a wait stated on a response that is then cancelled still counts. If the status starts a wait or stop, a subsequent body failure preserves it. A failed body on an otherwise successful status starts the transport backoff. The status is recorded once: a later report of the same status, such as the response itself, adds a stated wait the first lacked but makes no second notification and no second step of the generic ladder. For CelesTrak operations any status but 200 stops every discovery request of that service for the rest of the run, queued ones included, and a screen offers no Retry. For the others a status starts a wait of 1, 2, 4 minutes up to an hour (a 403 waits an hour; a stated `Retry-After` is honoured up to a day); a failure with no status waits 5, 10, 20 seconds up to 15 minutes. These are the numbers of the orbit clients above, held in memory; the registry reports each status through `onStatus` and `recordStatus`, so the adapter plans can join them to the durable orbit records (the CelesTrak stop record, the SBDB wait). **The SBDB wait is now one record (plan 18-06, below), and so are the CelesTrak stop and cadence (plan 18-07, below): the search joins the orbit client's durable record instead of keeping its own.**

**Sesame (plan 18-05).** The two Sesame operations send the text as the whole query (`?M31`); the answer is read as the documented plain text with every resolver (`#=S=`, `#=N=`, `#=V=`), `%I.0` main identifier, `%I` identifiers, `%C.0` type and `%J` position, and counts only when it ends with `#====Done`. A line `#!<R>!:` with a "Nothing found" or "No known catalog" text is that resolver's empty answer; any other error text is a service error carried by HTTP 200. The text of these lines, the `-oI` form and the Done line are taken from the service's documented format and are **not confirmed by a live capture**; until one is made, a real answer that differs reads as `invalidResponse`, never as a miss. A name search is repeated from the same short in-memory hold as a JPL name search (5 minutes, 16 entries, per family; see "A short hold for a name answer" below); a designation is never held.

**Gaia DR3 (plan 18-05).** VizieR is asked `SELECT "Source","RA_ICRS","DE_ICRS","Gmag" FROM "I/355/gaiadr3" WHERE "Source"=<id>` as CSV; the ESA archive is asked `SELECT source_id,ra,dec,phot_g_mean_mag FROM gaiadr3.gaia_source WHERE source_id=<id>` as CSV, after a recoverable VizieR failure only. The selected columns follow the repository's earlier probes (`docs/data/catalogue-paths-measurements.json`, which records the queries and sizes, not the bodies); no CSV from either service is stored here, and the fixtures are made up. A real answer with another header reads as `invalidResponse`, never as a miss.

**JPL small-body discovery (plan 18-06).** `SbdbDiscovery` sends two registered operations. `jpl_sbdb_exact` sends `des=<designation>` for one recognised designation in the syntax the orbit client's `SbdbTarget` accepts (`C/2025 R3`, `73P-B`, `2004 MN4`, a number; `3I/ATLAS` is sent as `3I`; `A/` designations are not sent). `jpl_sbdb_name` sends `sstr=<name>` for a name of 2 to 64 characters with no `*`, `?`, `%`, `~` or backslash, only after the person chose Small bodies. Neither asks for physical parameters. The reader needs the documented signature (version 1.3 and the SBDB source): one `object` (SPK ID, primary designation with an unnumbered comet's letter restored, full name, kind) is one identity; a `list` of `pdes` and `name` is several candidates (HTTP 300 as documented, or 200); `message` "specified object was not found" without an orbit is an empty answer with no release; any other message, `code` or `error` in an HTTP 200 body is a service error; anything else, including another version, an empty list, two entries for one designation and more than 1000 entries, is unreadable. The transport reads the body of an HTTP 300 for discovery requests only (the byte limit holds), and the registry counts a 300 on these two operations as a success for the wait record, not as a failure.

*Exact.* One object is an exact row only when its own primary designation equals the one sent; an object with another primary designation (an alias that JPL resolved) is a labelled possible match under its own identity, because a correction needs the person's selection. A list answer to an exact request keeps every candidate and chooses none. *Name.* One object is JPL's own resolution; several are candidates that are never exact, keep JPL's `pdes` and full name, and keep a comet's fragments apart from the parent. The list has no continuation: over 50 rows is cut, an entry whose designation cannot be sent back is withheld, and both mark the answer truncated; an answer over 100 KB reads `unsupported` and truncated. *Selection.* `SbdbDiscovery.follow` sends one exact request for the tapped candidate's designation and refuses a candidate from another source, another namespace or with no sendable designation, sending nothing. A list starts no request per row.

*One queue and one wait with the orbit client.* `SbdbOrbitClient` takes the registry (`sharedWith`; the app composes it so). Its requests then run as turns in the `jpl_sbdb` queue, so **one SBDB request is open at a time whoever asked** (a search waits for an orbit refresh in flight and the reverse); a status or failure it sees (a server status, a timeout or no connection) is reported to the registry with the client's own time, and a wait that either starts holds the other back (`backingOff` for the orbit client, `rateLimited` for the search) until it ends. The orbit client keeps its own approval, held answers and 400/405/300 handling: it does not ask the registry's clearance, and a search wait never clears an orbit wait. Built without the registry (as in older tests) it keeps its own queue and wait unchanged. The waits stay in memory and are not durable; the 1, 2, 4 minute and 5, 10, 20 second rules are the ones above, with one difference: a stated `Retry-After` replaces the registry's own step (up to a day) instead of only lengthening it, and it is reached from a discovery search as well as from the orbit client. A 400 or 405 on a discovery request reads `unsupported` for that search but, like any other non-answer status here, starts the service's 1 minute wait; the orbit client does not wait after a 400 or 405.

*A short hold for a name answer (plan 18-19, WR-06).* A JPL name search and a Sesame name search are repeated from an in-memory hold of 5 minutes and 16 entries (both proposals; `catalogue_name_hold.dart`) when the last answer to the same operation, family and text was a match or a clean no match. The repeat sends no request and reports zero bytes, so the 100 KB accounting does not grow. An outage, a rate limit, a timeout, no connection, an unsupported or unreadable answer and a cancelled search are never held, so a Retry after one asks again once the service's own wait has ended. An exact designation and a followed JPL candidate never read or keep the hold. The hold lives in memory only and ends with the process; nothing is stored.

Evidence: `test/features/catalog/data/repositories/sbdb_discovery_test.dart` (answers written from the documented JSON, a fake transport, the real gate and fake clocks; no recorded JPL answer) and the 300-body case in `orbit_provider_client_test.dart`. **Not established:** that a live `sstr` or `des` answer matches the documented shape (no list capture exists), what JPL returns for `PANSTARRS` or `C/2025 R3` (owner-gated; no live request was made and no fixture orbit was invented), and whether a name search past 100 KB happens in practice.

**CelesTrak SATCAT discovery (plan 18-07).** `SatcatDiscovery` sends two registered operations. `celestrak_satcat_exact` sends `CATNR=<n>&FORMAT=CSV` for an explicit `NORAD n` or `SATCAT n` (1 to 9 digits; both name CelesTrak's one catalogue number). `celestrak_satcat_name` sends `NAME=<text>&FORMAT=CSV&MAX=50` for a name of 2 to 64 characters, only after the person chose Satellites. Neither sends a GP request, and no candidate causes one. The reader keeps only `OBJECT_NAME`, `OBJECT_ID`, `NORAD_CAT_ID` and `DECAY_DATE` of each row, so a record is an identity whether or not the object has a current element set: an object with a decay date is shown as decayed, one without as catalogued, and neither is a miss.

| Answer | Meaning |
| --- | --- |
| one row for the number sent | an exact row with the name, the designator and the decay date if any; the station keeps its own Astr ID, every other number is `norad:<number>` until one is bound |
| another number, several rows for one number, a repeated number, a name or designator past its bound, a bad decay date, a changed header, other text | `invalidResponse`; never a candidate and never a miss |
| `No SATCAT records found` | an empty answer with no release, so it never confirms that an object does not exist (and the text itself is unverified, above) |
| a name answer | separate candidates in CelesTrak's order, never exact, each with its own identity; cut at 50 whatever `MAX` did (an earlier probe returned seven rows when asked for six); a list that reaches 50 is marked truncated, because nothing proves there were no more; nothing pages |
| any status but 200 | `rateLimited` (a pause, with no Retry), because the status stops every CelesTrak request |
| an answer over 100 KB | `unsupported` and truncated for a name (refine the search), `invalidResponse` for a number |

*One record, one queue, one stop.* `CelestrakOrbitClient` takes the registry (`sharedWith`; the app composes it so) and is itself the gate's policy record for `celestrak_satcat` (`ICatalogueServicePolicy`). Its element requests, catalogue requests and the map's group are turns in the registry's queue, so **one CelesTrak request is open at a time whoever asked**. At its turn each discovery exchange asks the record first, and the record decides before any connection opens: a stop it holds (also one made before this run, so a restart does not forget it, and one made while the exchange was queued) refuses it; a wait after a failure that gave no answer refuses it; a catalogue number or a name asked for inside 12 hours refuses it; a record that cannot be read or written refuses it. A request the record allows is counted in the same write, before it leaves. The status a request got is written to the record whatever happens to the exchange afterwards (finished, failed, cancelled or superseded) and before the exchange settles; three cases end a request without a status and are told apart. A request that was counted and then cancelled before it left (a quick supersession of one search by the next) is forgotten again and starts **no wait**: it reached nothing, so it is no evidence about the network and is never reported as an outage (`reportNotSent`). A request that the discovery transport confirms could not reach the network is forgotten and starts the wait of 5 seconds doubling to 15 minutes for every CelesTrak request. A timeout or interruption stays counted and starts that same wait, including a failed send with no headers when the transport cannot tell whether the provider saw the request. A stop is written the way an element request writes one (no retry time, no app version, so no later build lifts it) and a stop that an element request makes refuses a discovery request, queued ones included.

Discovery never takes the recovery attempt of the test-only automatic policy: a stop is a stop to it, and only a written finding lifts it ([Request discipline](#request-discipline-1)). A search that is superseded is cancelled in the queue or on the wire, and a status already seen still counts. A name search is counted in the same durable record as a number (plan 18-19, WR-06), under a SHA-256 digest of its lowercased, whitespace-collapsed text (`CelestrakOrbitClient.nameRecordKey`: the key `satcat:name:` and 64 hex digits). The record holds no text. A name is asked of CelesTrak once in 12 hours; the record holds at most 64 active name records (a proposal). A new name waits when all slots are active, and a slot becomes available as soon as its deadline expires. Every write prunes expired names and numbers. The record keeps its version 1 shape: an older build reads a name key as one more catalogue request time and prunes it at the same 12 hours, so nothing migrates in either direction. A name search is also limited by the queue, the stop and the wait, by the person's explicit choice of Satellites and by an in-memory repeat of the last answers for 12 hours (32 entries) that costs no request; the durable record is the authority and the memory only repeats an answer inside it. After a restart, or once the memory has dropped an answer, the same name inside 12 hours reads as a pause (`rateLimited`, with no Retry), exactly as the same number does. A name request confirmed to have stayed off the network is forgotten. A timeout or interruption stays counted because it may have reached CelesTrak, so Retry reads as a pause. A SHA-256 digest of a short common name is not secret-grade, which is accepted because the record is private app storage. A number is repeated the same way from memory, and after a restart, with no answer to repeat, it reads as a pause until 12 hours after its request. A number an element refresh already asked the catalogue for, and the reverse, count against the same interval.

*Active satellites from the map's saved copy (plan 18-07, D-08).* The Objects search reads the copy in `skyMapActiveGpV1` through `CelestrakOrbitClient.savedActiveGroup` and `savedActiveGroupRequestedAt`, which only read. They send no request, write nothing, take no turn in the queue, do not look at a stop (a copy already on the device is not a request) and leave the map's in-memory copy, its request time and its cadence as they were: the map's next `activeGroup()` asks, or waits, exactly as it would have without Objects. A copy is eligible only under the request time the record holds, inside the two hours of that request, non-empty and at most 8 MiB; anything else (no record, an expired, missing, empty or oversize copy, an unreadable record or box) is none, and Objects then has only the explicit SATCAT search. The names and numbers are read with the map's own header and repeat rules (`CelestrakParser.activeIdentities`: a repeated number leaves, a short row and a bad number are skipped, the elements are not read) and indexed off the UI isolate for one request time. The index claims no release and no completeness, so a miss in it is never a confirmed miss, and a hit merges by the identity SATCAT uses (`norad:<number>`, the station's own Astr ID for 25544).

Evidence: `test/features/catalog/data/repositories/satcat_discovery_test.dart` (answers written from the documented SATCAT columns, a fake transport, an in-memory record, the real gate and a fake clock; no recorded CelesTrak answer) and the policy-record cases in `orbit_provider_client_test.dart`. **Not established:** that a live `CATNR` or `NAME` answer matches the documented columns (no SATCAT capture exists), the text CelesTrak answers for an empty query, what `NAME` matches (substring is documented; case and punctuation are not), and whether many devices behind one address stay within CelesTrak's limits. Each live check needs the owner's clearance of the operation first, and none was made.

**Limits.** HTTPS, no redirect followed, no retry, 10 seconds, at most 100 KB per response (the whole search is also bounded at 100 KB), a declared length over the limit refused before reading, a streamed body cut at the limit. A parameter value is 1 to 1024 characters with no control character. Failures keep only their kind: no address, header, query or payload reaches a result, a log or an error text.

## Evidence

`test/features/catalog/data/repositories/orbit_provider_client_test.dart`, with made-up payloads and fake transports; the recovery cases there and in `test/features/catalog/data/services/catalogue_orbit_integration_test.dart` use an injected clock, and no live request has exercised them. Two groups read real captures from the git-ignored cache and are skipped where they are absent: the seven SBDB responses of plan 16-03 (made without `nv-fmt=jd`; they state no validity limit) and every row of the two CelesTrak element snapshots of plan 16-09. No SATCAT or empty-answer capture exists.

These are fixture results. The one live check (plan 16-08, 2026-12-20, `integration_test/orbit_provider_native_smoke_test.dart`, macOS) got one asteroid solution and one near-Earth element set through these clients. Not established: a live comet or empty answer, phone behaviour, and whether many devices behind one address stay within the providers' limits.
