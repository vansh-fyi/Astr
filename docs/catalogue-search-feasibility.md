# Catalogue search feasibility: names, prefixes and typos

Evidence date: 2026-10-10. Research and prototypes only; no production change, deployment, new account or provider message. The owner requires all three search modes across the declared online corpus, zero catalogue operating cost, Popular plus 40 Recents, and naked-eye observing guidance. Those decisions are unchanged. **D0 remains open.**

## Finding

A no-server search experience is plausible, but simply fetching full object records and retaining 40 of them cannot provide broad discovery. Finding an object requires a searchable name/identifier source before fetching its details. Use provider search where suitable and consider small static alias indexes for uncovered modes. Those indexes are distinct from the recent-object payload cache.

A useful new candidate is **SsODNet Quaero** for solar-system name discovery. Its official API is explicitly for developer integrations, supports aliases, autocomplete, wildcard and fuzzy queries, and has `limit`/`offset`. This fills a gap left by relying on JPL alone. Test identity hand-off to JPL for orbital solutions; do not substitute Quaero's geocentric resolver output for Astr's observer-specific calculations. App request limits, freshness, caching terms and bulk alias redistribution remain unverified. [Quaero API](https://ssp.imcce.fr/webservices/ssodnet/api/quaero/), [service overview](https://ssp.imcce.fr/webservices/ssodnet/).

## Capability matrix

“Documented” is not a successful full-corpus test. Absence of documented fuzzy support does not prove the provider has no other interface.

| Family/source | Exact / aliases | Prefix / candidates | Typos | Conclusion |
| --- | --- | --- | --- | --- |
| OpenNGC core | Local alias lookup | Local indexed prefix | One-edit local prototype passes tested cases | Useful core, not the deep corpus |
| SIMBAD / Sesame | Named stars and fixed-object aliases; Sesame is a resolver | SIMBAD documents wildcards; bounded TAP prefix probe succeeded | No general typo guarantee established; literal misspelled name did not match | Use explicit query adapters; retain source coverage limits |
| Gaia DR3 via VizieR/ESA | Prior investigation demonstrated one deep source ID | Not measured for numeric prefixes | Not measured for digit errors | Full-release exact-ID lookup does not prove all search modes |
| JPL SBDB | Documented case-insensitive names, alternative designations and ambiguous lists | Wildcards documented; Query API offers pagination, but do not assume every output field is filterable | No general fuzzy-name guarantee established | Keep for identity/orbits; candidate search requires bounded design |
| Quaero | Official names and aliases | Documented wildcard/autocomplete; PANSTARRS sample worked | Documented fuzziness; PANSTARS sample worked | Evaluate as discovery adapter for small bodies |
| CelesTrak SATCAT | Catalogue IDs, international designators; alternate-name handling still needs work | Documented name substring query; ISS probe worked | No fuzzy guarantee established | Fetch identity independently of GP elements |
| PGC/XSC/deeper catalogues | Source-specific identifiers and alias exports remain to be reconciled | Requires per-catalogue query/index design | No full portfolio demonstrated | Rights, crossmatches and alias completeness remain gates |

**Status authority (Phase 12).** The table above is this note's reading at its evidence date. The authority for per-family and per-search-mode coverage, rights and route status is the generated coverage and rights matrix in [the D0 report, section 8](catalogue-d0-report.md#8-coverage-and-rights-matrix-phase-12), which labels every row prototype or candidate where it is not adopted. The measured evidence tables in this note are unchanged.

SIMBAD warns that leading wildcard searches can be slow and whole-catalogue responses can be partial. A `TOP`/`MAX` response limit is not proof of an indexed or cheap upstream query. Do not brute-force hundreds of typo variants against research services. [SIMBAD identifier guide](https://simbad.cds.unistra.fr/Pages/guide/sim-fid.htx), [Sesame](https://vizier.cds.unistra.fr/vizier/doc/sesame.htx).

JPL's `sstr` supports wildcard and ambiguous matches; its detailed endpoint does not document a result limit. The Query API has `limit` and `limit-from`, with a warning that data can change between pages. Its filter field list does not list `full_name`, even though that is an output field; an invented `full_name|RE|...` filter is not an established solution. No new JPL live request was made because a production contact User-Agent has not been configured. [SBDB](https://ssd-api.jpl.nasa.gov/doc/sbdb.html), [Query API](https://ssd-api.jpl.nasa.gov/doc/sbdb_query.html), [filter fields](https://ssd-api.jpl.nasa.gov/doc/sbdb_filter.html), [access policy](https://ssd-api.jpl.nasa.gov/doc/index.php).

## Bounded live evidence

[Measurement record](data/catalogue-search-feasibility.json) includes exact URLs, parameters, raw-payload hashes, sizes and parsed counts. Raw responses remain in `/tmp/astr-search-feasibility`. Six serial requests used six-row request limits, a 30-second timeout and 200 KB transfer cap. No load test, repeated GP download or freshness/SLA claim. HTTP headers/status and latency were not saved, so this is payload evidence, not a transport/performance qualification.

| Probe | Result |
| --- | --- |
| SIMBAD literal `NAME Sirius` and `NAME Siriuss` in one query | One row: Sirius only; literal equality provides no typo correction |
| SIMBAD prefix `NAME Siri%`, TOP 6 | Six aliases representing three internal object IDs; aliases must be deduplicated without merging separate components |
| SATCAT `NAME=ISS&MAX=6` | **Seven object rows**, including 25544, older ISS-named craft and decayed debris; provider limit cannot be trusted as the client's memory/result bound |
| Quaero comet `panstarrs`, limit 6 | Six candidates; reported total 393 |
| Quaero comet `pansta*`, limit 6 | Six candidates; reported total 394 |
| Quaero comet `panstars~1`, limit 6 | Six candidates; reported total 394; all returned sample aliases include PANSTARRS |

The differing Quaero totals are recorded, not reconciled: token matching, fuzzy expansion or changing source state may differ. Six matching samples do not verify all candidates, current discovery completeness, pagination stability or arbitrary typo recall. Clamp/validate responses locally, mark truncation and never equate a capped candidate page with a complete search. SATCAT supports identity retrieval without filtering to active/on-orbit objects; an identity can survive unavailable orbital elements. [SATCAT API](https://celestrak.org/satcat/satcat-format.php).

## Offline index experiment

[Program](../scripts/catalogue_search_feasibility.py) uses the existing OpenNGC v20260501 inputs and standard-library Python. It builds a one-edit deletion index and validates suggested terms by insertion/deletion/substitution/adjacent-transposition distance. This is a retrieval experiment, not the canonical identifier normaliser.

Results:

- 65,277 normalised alias keys; 65,762 alias-object pairs.
- 672,369 deletion keys, 809,659 postings; largest posting has 35 terms.
- 256 illustrative hash shards occupy **10,213,622 gzip bytes** in total; maximum shard 42,365 bytes.
- The tested Andromeda typo touches **15 shards / 598,848 compressed bytes**. This simplistic remote layout exceeds the proposed 100 KB search-page transfer budget if applied to index traffic; do not adopt it as-is.
- Exact alias, prefix, missing-letter, substitution and transposition examples passed, alongside negative/truncation checks and 68 comparisons against an independent edit-distance implementation.

A bounded OpenNGC core can perform this work locally. A larger online dictionary needs a more efficient partition/trie layout, compressed postings, explicit read/byte caps and recall tests on real aliases. Compression and memory behaviour cannot be extrapolated reliably to every survey. Non-ASCII names, multiple mistakes, multilingual input and arbitrary Gaia numeric-ID typos are not solved by this prototype.

At 15 uncached R2 reads per query, 10 million monthly reads support at most about 666,666 such queries before shared zone traffic, downloads and retries. For example, 10,000 daily users making four such searches/day would require 18 million reads/month. This is an operation-count scenario, not measured traffic or a bill. [R2 pricing](https://developers.cloudflare.com/r2/pricing/).

Reproduce offline without making provider calls:

```sh
python3 scripts/catalogue_search_feasibility.py --inputs /tmp/astr-d0 --output /tmp/catalogue-search-index.json
```

Input download URLs/hashes are recorded in the [D0 report](catalogue-d0-report.md). Do not rerun live probes as unit tests. No raw catalogues or published index shards were added to the repository.

## Name portions and the exact identifier route (Phase 18, plan 08)

The offline experiment above showed that a hash-sharded index is too wide for one search. [The prefix builder](../scripts/catalogue_prefix_build.py) replaces it with release-keyed portions that a phone fetches a few at a time. It reads one verified core release (Phase 15), so it adds no source of its own, and it writes nothing outside a directory or a local fake bucket. Nothing was published and no production request was made.

**What a prefix release holds.** `name/` shards the `name` aliases by the first `name_width` characters of the alias-1 key; `typo/` holds the same aliases for one-edit recovery, each in the shard of every prefix its one-deletion neighbourhood reaches (at most `typo_width + 1` shards a query needs); `identifiers/<ns>.index.json` and `.blocks` hold the sorted designation keys of Messier, NGC, IC and the PGC cross-identifiers the source itself lists; `directory.json` lists every shard page with its length and SHA-256; `manifest.json` carries versions, bounds, coverage per namespace, declared query modes and the source stamps. A page is at most 24 KiB. A prefix with more rows than a page is split into pages ordered by key, and the directory's first key per page finds the page a query starts in. A designation-only name such as `ngc 224` is left out of the shards when the identifier route carries its namespace, and the manifest counts it as excluded so that source rows equal indexed plus excluded.

**Provisional limits, none measured on a phone.** At most 3 reads and 100 KB of delivered bytes for one search, 50 rows, 24 KiB per page, a shard width chosen by an experiment rule (the smallest width from 2 to 4 whose largest shard fits one page, otherwise 4 with pages) and a typo width capped at 2 because a character deleted among the first `w` moves a name to another shard and `w + 1` shards would pass the 3-read limit. Bytes are counted as delivered (the encoding is `identity`); no HTTP compression is assumed or measured. The reads and bytes of the shared search snapshot are subtracted before a portion read, so a portion never adds to a search that is already near the cap.

**What an answer means.** A name or typo answer is never complete: the release says `coverage.complete: false`, a miss proves nothing and a result that stopped on a limit is `truncated` with a deterministic cursor (release, normaliser, namespace and key bound). A one-edit candidate is a labelled spelling suggestion the person must tap. The identifier route is different: a namespace the manifest declares `covered` (messier, ngc and ic from OpenNGC v20260501) answers a complete miss for that upstream release, a namespace declared `alias_only` (pgc) can confirm a hit and never an absence, and a namespace the manifest does not list is unsupported and reads nothing. PGC2003 is not read; `pgc` holds exactly the PGC cross-identifiers OpenNGC itself lists. AT-HYG stays a candidate that is not adopted: a release naming it is refused and the format is exercised with synthetic rows only.

**Rights.** The builder reads `docs/data/catalogue-source-matrix.json` itself, not the stamps in the core manifest, and a source-built release also needs the pipeline's acknowledged reconciliation. OpenNGC v20260501 is pinned with its stated licence (CC BY-SA 4.0), the share-alike and credit obligations and the matrix attribution text; a release derived from it records them. Only the synthetic fixture registry can reach the fake bucket without the matrix.

### Rehearsal on the fake bucket

Synthetic rows (240 objects, 590 name aliases), built, published to a local fake bucket and read back through the reference reader. This is fixture behaviour, not a calculation parity check and not a device measurement.

| Mode | Query | Reads | Bytes | Result |
| --- | --- | --- | --- | --- |
| prefix | `alder d` | 1 | 2,206 | 10 rows, not truncated, never complete |
| typo | `alder dusk cluser` | 3 | 6,618 | 2 candidates, not truncated, never complete |
| exact (covered) | `NGC1005` | 2 | 5,457 | hit, release `synthetic-fixture-fixture-1` |
| exact (covered, empty) | `NGC7000` | 2 | 4,826 | complete miss for that release |
| exact (alias only) | `PGC50000` / `PGC99999` | 2 / 2 | 1,371 | hit / miss that proves nothing |
| exact (uncovered) | `HIP1` | 0 | 0 | unsupported |

The same rules on the real OpenNGC v20260501 rows, built from the local reference copy on a laptop and never published (aggregate numbers only): 54,692 name aliases of which 12,819 designation-only names are left out, a release of 18.4 MB in 1,119 shard pages (name width 4, typo width 2), a 172 KB directory and a 4 KB manifest. A prefix read is one page (275 B for `andromeda`, up to 24.5 KB for a crowded survey prefix such as `ugc 12`, which is truncated at 50 rows); a typo read is up to 3 pages (`andromeda galxy` finds `andromeda galaxy` in 1.1 KB; a name beginning `2m`, `sdss` or `mcg ` truncates because its shard needs more pages than the 3-read limit); `NGC224` costs 2 reads and 27.6 KB because the NGC fence index is 23 KB. The identifier index sizes and the page counts are the unmeasured proposals to confirm on a phone.

**Not established.** Reads or bytes on a named device, latency, a real bucket's behaviour, the cost of 18 MB of release traffic, an HTTP compression ratio, recall on names a person actually types, a PGC route for any catalogue but the cross-identifiers OpenNGC lists, and any real AT-HYG or Hipparcos portion. A phone keeps only the pages it fetched, under its own 8 MiB ceiling; the whole 18 MB is never installed.

## Reconciliation by family and mode (Phase 18, plan 13)

The evidence above is reconciled against exact, name, alias, prefix and typo for every family in [the catalogue specification](catalogue-spec.md#phase-18-reconciliation-coverage-evidence-and-owner-gates). Of the 40 cells, 14 are gated on an owner step and 26 are open; none is built for its whole declared scope. The bounded live probes in this document are earlier, partial evidence of the services: they are not a capture of any Phase 18 adapter's own request and not a clearance. The Quaero probes show candidate lists for small bodies, but Quaero is not an adopted source and has no adapter, so small-body prefix and typo stay open. No phone budget is measured, so the byte, read and latency numbers stay proposals.

## Options for the next decision

| Option | Meets the current search ambition? | Cost/reliability tradeoff |
| --- | --- | --- |
| Provider search only | Promising for small bodies with Quaero; incomplete proof for fixed-sky/deep numeric typo search | No Astr search server; dependent on provider coverage, limits and availability |
| **Provider search plus permitted static alias indexes** | Best candidate to investigate while retaining all search modes; still unproved for the complete portfolio | Keeps serverless design; index rights, update process, read amplification and the shared storage budget must be established |
| Own hosted search service | More control over ranking, fuzzy retrieval and updates, but still needs source coverage/rights | Conflicts with the agreed no-server direction and has no established zero-cost guarantee; not selected |

Recommendation: evaluate Quaero for small-body discovery, retain JPL for authoritative object/orbit retrieval, and prototype compact search metadata for fixed-sky/satellite gaps. No source adoption or scope reduction is implied by this recommendation.

**Owner decision (2026-10-10):** a separate names/aliases-to-object-ID search index is accepted in principle. It lets search discover objects that have never been opened, and keeps them discoverable after their detail cache is evicted. This does not approve a provider, index format, full-corpus download or numerical storage budget.

The Recents rule (cap raised from 20 to 40 on 2026-12-06) stays in force: only opened object details/orbital inputs/calculations belong to that retained cache. Search indexes contain names and ID pointers, not permanently retained details for every candidate. Bundled search metadata is an app asset; any on-demand index fragments and query results need their own small, bounded transient budget and must not pin evicted object payloads. The owner subsequently approved bundled popular-object metadata plus provider search and on-demand static index portions, with a separate bounded cache, least-recently-used eviction and safe version replacement that preserves the previous usable version on failure. Index size, partition format, update frequency and measured limits remain open.

Before D0 can close: verify Quaero coverage/freshness and JPL identity mapping, validate fixed-sky and satellite alias rights, test actual static-host downloads, validate numeric-ID candidate retrieval under the agreed exact-first, explicitly selected suggestion behaviour, and demonstrate query recall/latency across the chosen releases. Broad exact lookup is achievable evidence so far; global exploratory/typo parity is still a requirement to prove.
