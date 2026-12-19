# Live orbit providers (Phase 16, CAT-07, D-09)

Status: 2026-12-19. The clients are built and tested with fake transports. **No live SBDB or CelesTrak data request has been made from them**, and nothing in the app calls them yet: plan 16-06 wires them to the observing service and the owned cache.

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

## Evidence

`test/features/catalog/data/repositories/orbit_provider_client_test.dart`, with made-up payloads and fake transports. One group reads the seven SBDB responses captured for plan 16-03 from the git-ignored cache and is skipped where they are absent; those captures were made without `nv-fmt=jd` and state no validity limit.

Not established: a live call from the app (plan 16-08, with its own opt-in), device behaviour, and whether many devices behind one address stay within the providers' limits.
