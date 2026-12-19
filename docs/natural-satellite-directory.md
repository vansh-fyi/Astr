# Natural-satellite directory (Phase 16, CAT-07)

Status: 2026-12-19. The moons of other planets are listed and can be found by identity. **No position, rise or set is computed for them.** Earth's Moon is not in this listing: it is computed by the planetary chain as before.

No screen uses the listing yet; search and object screens come with Phase 18.

## Source and rights

Credit: **NASA/JPL Solar System Dynamics**. No endorsement is implied.

| Page | Read (UTC) | SHA-256 |
| --- | --- | --- |
| [Satellite discovery circumstances](https://ssd.jpl.nasa.gov/sats/discovery.html) | 2026-12-19T15:38:58Z | `4836d801269036704bcc685000d198d92a3eb36dc9622b298b3e7c94d8c0daa5` |
| [Satellite mean elements](https://ssd.jpl.nasa.gov/sats/elem/) | 2026-12-19T15:38:55Z | `52c7f383c284bc9300fd151758d1df80c43993e3d1b1a1143554430c80032ed5` |

The owner approved shipping **names and identifiers** from these two pages as this dated snapshot, and using them in test data (input `jpl-satellite-identity`, approval E, [observing reference inputs](observing-reference-inputs.md)). The approval does not cover a newer reading or the mean elements as a position source. No discovery year, discoverer or orbital element is taken.

Open before release: the credit line has to be added to `NOTICE`, and the source matrix has no `jpl-ssd-satellites` row yet, which the records name as their attribution reference.

## What is listed

460 moons: 459 with a JPL (NAIF) code, and S/2009 S1, which the source lists without one.

| Parent | Moons |
| --- | --- |
| Mars | 2 |
| Jupiter | 115 |
| Saturn | 293 |
| Uranus | 29 |
| Neptune | 16 |
| Pluto | 5 |

The order is the discovery page's: by parent, then as that page lists them. The element page has two rows for Puck with one code, spells Megaclite and Philophrosyne differently (the discovery page's spelling is kept) and includes Earth's Moon, which is left out.

**The listing is dated, not complete.** A name it does not hold is not proof that no such moon exists, and a moon announced after the snapshot is absent.

## Identity

Each moon has its own permanent Astr ID, stored in [`data/natural-satellite-directory.json`](data/natural-satellite-directory.json). An ID was minted once with the ledger tool's random `mint_id`, is never derived from a name or code, and is kept by every rebuild.

**These 460 IDs are hosted-scope but are not yet lines of the owner-approved [ID ledger](data/catalogue-id-ledger.jsonl).** Adding them to the ledger needs the owner's approval, and has to reuse these IDs.

| Property | Value |
| --- | --- |
| Family, subtype | `solarSystem`, `naturalSatellite` |
| Display name | The IAU name, or the provisional designation |
| Aliases (namespace `name`) | Name, provisional designations, and the numbered form such as `Jupiter I` |
| JPL code | Kept as the source's identifier in provenance, not as an alias |
| Parent | The planet's own ID, a separate object |

## Capabilities

| Capability | State | Reason |
| --- | --- | --- |
| Position | Unsupported | `noEphemeris`: no satellite kernel or model is bundled |
| Rise and set | Unsupported | `noEphemeris` |
| Orbit | Unsupported | `noOrbitSolution`: the mean elements are not held |
| Brightness | Unsupported | `noPhotometry`: none is held |
| Observing window | Unsupported | `noPosition` |

Through `ICatalogueObserving`, position and daily events answer `unsupportedKernel` with no value, and nothing is computed for the parent in the moon's place.

## Lookup rules

`NaturalSatelliteLookup` wraps the installed and seed lookup path behind `catalogLookupProvider`; `naturalSatelliteDirectoryProvider` offers `list()` and `findByName(query)`.

- A name search matches a whole name or designation. ASCII case and runs of spaces are folded. There is no prefix or typo search.
- A bare number names no moon.
- A name two objects hold is ambiguous and none is chosen, for example `Atlas` when an installed release also lists the star.
- When the path behind the listing is unavailable, the bundled listing still answers its own moons; any other query stays unavailable, never not found.
- A listing that cannot be read is unresolved, never an empty success.

## Rebuilding and checking

```sh
python3 -I scripts/natural_satellite_snapshot.py --check   # no network
python3 -I scripts/natural_satellite_snapshot.py --build   # reads data/reference-cache/
```

The pages sit in the git-ignored `data/reference-cache/`. `--build` refuses a page whose hash differs. A newer snapshot needs new approval evidence, new pins and a redirect for any moon that disappears.

## Evidence

`test/features/catalog/domain/identity/natural_satellite_observing_test.dart` covers every listed moon by ID and alias, the ambiguity and outage rules, the unsupported operations, and the Moon and Jupiter through both routes (Jupiter against the Phase 11 CSPICE reference). This is model agreement for the planet and an identity check for the moons; no moon position is claimed.
