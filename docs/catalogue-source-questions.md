# Catalogue source questions — drafts, not sent

Prepared 2026-10-10 during D0 and revised the same day for the no-server, strictly non-commercial design (see [the D0 report](catalogue-d0-report.md); current request status is in the [generated table](#request-status-generated)). These requests describe the intended product; they do not accept terms or assert permission. Keep each provider's reply with the source register and any limits on onward redistribution. Send only after the owner reviews the wording and identifies the sender.

**Which requests are needed.** Astr runs no catalogue server. The device asks CDS, ESA, JPL and CelesTrak directly, and publishes only packs and index files on R2. Gaia and Hipparcos are used under CC BY-NC 3.0 IGO with credit, which the owner decided does not need an authorisation request. The questions below cover known publication and service-use gaps. Broad online prefix/typo search may require alias indexes or an additional discovery provider; that introduces permissions and traffic questions beyond orbit packs.

| Request | Needed when |
| --- | --- |
| ESA Gaia / Hipparcos | Optional. A written confirmation that a free, non-commercial app with no donation link needs no authorisation. |
| JPL | Before publishing SBDB-derived orbit packs or name/alias indexes. Direct requests follow fair-use policy; establish a real product/contact User-Agent. |
| CelesTrak | Before publishing elements or SATCAT-derived names/alias indexes. Direct calls follow usage policy; verify shared-IP handling and response bounds. |
| Quaero / SsODNet | Candidate only: confirm app query limits, caching, update cadence, attribution and permission before publishing derived alias indexes. |
| Deep-source rights | Before publishing any pack from PGC2003, 2MASS XSC, Legacy Surveys or Pan-STARRS. |
| Open-Meteo | Optional. Confirm the free tier applies to a free, non-commercial app. Marked unverified on the site. |

## ESA Gaia / Hipparcos (optional)

Destination: `data.licences@esa.int`, the address listed in [ESA archive terms](https://www.cosmos.esa.int/web/esdc/terms-and-conditions).

Subject: Confirmation: Gaia DR3 and Hipparcos in a free, non-commercial astronomy app

We are developing Astr, a free, open-source, non-commercial astronomy planner for Android and iOS. It has no advertising, in-app purchases, tips or donation links. We would like to use Gaia DR3 and the Hipparcos catalogue for object search and observing calculations. The app would look up Gaia sources through the public archive services (VizieR and the ESA archive) and include a small bundled bright-star subset. We would credit ESA, retain the CC BY-NC 3.0 IGO terms with any derived file, and label such files non-commercial.

We have read the archive terms requiring authorisation for use that directly or indirectly generates a financial gain. Could you confirm that this use is non-commercial and needs no authorisation? Please also confirm the attribution wording you require, and whether the Hipparcos I/239 and Hipparcos-2 I/311 releases carry the same terms.

Our app code is Apache-2.0. We will not describe ESA data as CC BY-SA.

## JPL Solar System Dynamics (only for bundled orbits)

Destination: [SSD contact page](https://ssd.jpl.nasa.gov/contact.html); confirm the current data/API contact before sending.

Note, not part of the request: an earlier draft said the [SSD FAQ](https://ssd.jpl.nasa.gov/faq.html) asks publishers for permission. That reading is out of date. The source matrix gate for `jpl-sbdb` is unchanged: G1, live-only, request unsent.

Subject: Permission to include a dated set of SBDB orbits in a free app

Astr is a free, open-source, non-commercial astronomy planner with no advertising, in-app purchases or donation links. The app looks up comets and asteroids live through the SBDB API, one request at a time, with an identifying User-Agent, caching and back-off. We would like to include a small dated set of SBDB identities and orbital solutions in the app and in optional offline packs, preserving provenance and solution dates, marking derived results and making no endorsement claim.

Your FAQ, read on 2026-12-19, says that no permissions are needed and that the site's data are considered public domain, with a recommended source citation and no implied endorsement. Could you confirm that this covers this use, including open-source users redistributing the packs? What attribution must accompany the data?

## CelesTrak (only for published elements)

Destination: current contact on [CelesTrak's webmaster page](https://celestrak.org/webmaster.php).

Subject: Redistribution of GP data in a free astronomy app

We are developing Astr, a free, open-source, non-commercial astronomy planner with no advertising, in-app purchases or donation links. The app downloads GP data directly to each device, once per update, and stops at once on any non-200 response. We would like to know whether we may also include dated GP records in offline packs. Predictions would identify the element epoch and become unavailable outside their validity interval.

Could you confirm current permission for onward distribution through packs, any underlying Space-Track requirements that apply to us, and the required attribution? We propose ordinary GP and SATCAT only.

## Deep-source rights / exports

For CDS/PGC2003 and IRSA/2MASS XSC, request or locate a release-specific licence before distribution. Ask whether derived search indexes, alias tables, hosted subsets and downloadable packs are permitted for a free, non-commercial app, and what attribution or share-alike requirements survive combination. For CDS VII/237 specifically, request an export retaining all aliases rather than the shortened HEASARC representation.

DESI Legacy Surveys should be assessed separately for the selected DR10.1/DR9 products and their constituent data: images are CC BY 4.0, but the catalogue licence was not found. Pan-STARRS1 states no licence on its archive page; ask MAST. An acknowledgement page alone does not resolve every redistribution question. Do not request blanket permission for unidentified future datasets.

## Discovery-provider and alias-index questions (draft, not sent)

For Quaero, confirm intended public mobile-app use for submitted name/prefix/one-edit fuzzy searches, expected limits, bounded paging and updates for newly designated bodies. Ask about local response caching, attribution and any permission needed for a redistributed names-only index. Keep its own identity and verified JPL mappings separate; an alias alone must not merge unrelated objects. [Official service documentation](https://ssp.imcce.fr/webservices/ssodnet/).

For CDS, CelesTrak and any deep-source export, clarify redistribution of names/aliases and ID pointers independently of physical/orbital records. Do not infer that an index is licence-free because it omits full details. Request appropriate app-traffic guidance rather than assuming each device has an independent upstream quota. These are research follow-ups; no provider was contacted.

## Phase 18 operation clearance (not a request)

The drafts above are rights and policy questions. They are not the clearance of an operation. Phase 18 registered eight discovery operations (`sesame_name`, `sesame_designation`, `vizier_gaia_dr3`, `esa_gaia_dr3`, `jpl_sbdb_exact`, `jpl_sbdb_name`, `celestrak_satcat_exact`, `celestrak_satcat_name`), and the owner clears each one by name. A reply to a draft above does not clear any of them, and a clearance does not record a reply. Production eligibility needs both the owner's permission for the exact operation and a representative live capture, recorded as two facts (see the reconciliation in `docs/catalogue-spec.md`, section 12). Today none is cleared, no request in this file was sent, and no capture exists. AT-HYG stays unavailable as a name-portion source until its licence chain is resolved, and the deferred R2 publication checks (O3 and O4) are in `docs/catalogue-owner-gates.md`.

## Request status (generated)

Generated from [catalogue-source-matrix.json](data/catalogue-source-matrix.json) by `scripts/catalogue_matrix_check.py`. The owner updates a request's status in that file after sending it; nothing is sent by Claude. An open gate stays open until a reply is recorded. Open-Meteo is not a catalogue source and has no row here.

<!-- catalogue-matrix:requests:begin -->
| Request | Destination | Source | Request status | Gate | Note |
| --- | --- | --- | --- | --- | --- |
| ESA Gaia / Hipparcos (optional) | data.licences@esa.int | `hipparcos-i239` | not-needed | G3 | Optional confirmation, non-gating (a written reply is not required for this use). |
| ESA Gaia / Hipparcos (optional) | data.licences@esa.int | `hipparcos-i311` | drafted-unsent | G1 | Question drafted inside the ESA request; not sent. |
| ESA Gaia / Hipparcos (optional) | data.licences@esa.int | `gaia-dr3` | not-needed | G1 | Optional confirmation, non-gating (a written reply is not required for this use). |
| Deep-source rights / exports | CDS (VII/237) and HEASARC | `pgc2003` | drafted-unsent | G1 | none |
| Deep-source rights / exports | IRSA | `2mass-xsc` | drafted-unsent | G1 | none |
| Deep-source rights / exports | DESI Legacy Surveys team | `legacy-surveys` | drafted-unsent | G1 | none |
| Deep-source rights / exports | MAST | `pan-starrs1` | drafted-unsent | G1 | Draft says to ask MAST; not sent. |
| Deep-source rights / exports | SDSS collaboration (no dedicated draft yet) | `sdss` | drafted-unsent | G1 | The deep-source draft names no SDSS request; recorded drafted-unsent through its generic deep-source wording only. |
| JPL Solar System Dynamics (only for bundled orbits) | JPL SSD contact page (confirm the current data/API contact) | `jpl-sbdb` | drafted-unsent | G1 | none |
| CelesTrak (only for published elements) | CelesTrak webmaster page (confirm the current contact) | `celestrak` | drafted-unsent | G1 | none |
| Discovery-provider and alias-index questions (draft, not sent) | IMCCE SsODNet (confirm the current contact) | `quaero-ssodnet` | drafted-unsent | G1 | none |
| Discovery-provider and alias-index questions (draft, not sent) | CDS Strasbourg for SIMBAD (confirm the current contact) | `simbad` | drafted-unsent | G1 | No dedicated SIMBAD draft; recorded drafted-unsent through the generic CDS wording of the discovery-provider draft only. The owner sent no request. |
<!-- catalogue-matrix:requests:end -->
