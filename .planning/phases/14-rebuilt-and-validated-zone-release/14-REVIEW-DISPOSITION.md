# Phase 14 review disposition

This follow-through implements the planning decisions from [14-REVIEWS.md](14-REVIEWS.md). The phase order and requirements remain those in the roadmap. Implementation and measurements are pending.

| Finding | Plan change | Evidence required |
|---|---|---|
| Published class edges and site-level accuracy answer different questions. | [14-03](14-03-PLAN.md) traces Astr's choices and both scales to the original references. [14-13](14-13-PLAN.md) preregisters comparisons with Lorenz and LightPollutionMap's modeled layer. | Source citations and vectors. A common-station comparison with a documented layer, epoch, extraction, units, independent ground observations and grouped uncertainty. Record any missing or blocked comparator. |
| The existing nine-zone default hides a potentially useful distinction for dark sites. | [14-09](14-09-PLAN.md) checks dark-site sample feasibility. [14-13](14-13-PLAN.md) fixes the numerical criteria before results. [14-14](14-14-PLAN.md) applies them to measured ground data. | Adopt ten only after the calibrated chain and the 8% held-out boundary gate pass. Nine remains eligible when the distinction fails or the available data are too thin. |
| The planned kernel fitting could confound amplitude and censor dark observations. | [14-09](14-09-PLAN.md), [14-13](14-13-PLAN.md), [14-14](14-14-PLAN.md) retain original observations and their natural term, fit one amplitude, and keep variant selection inside the training partition. | Known-model recovery, grouped split checks, uncensored residual tests, and reported held-out versus final refit results. |
| The global build was exposed to interruption, memory pressure and seam artefacts. | [14-15](14-15-PLAN.md) specifies tile ownership, halo propagation, bounded workers, hashed checkpoints, and a streaming merge. | Serial, parallel and interrupted/resumed outputs match byte for byte. Pilot verifies sparse coverage and seams, measures time and peak resources, and gets owner approval before the global run. |
| A finer scale changes on-wire interpretation, sparse coverage and offline compatibility. | [14-01](14-01-PLAN.md), [14-07](14-07-PLAN.md), [14-08](14-08-PLAN.md), [14-10](14-10-PLAN.md), [14-11](14-11-PLAN.md), and [14-17](14-17-PLAN.md) bind each release to its profile across the Worker, app, cache and downloads. | Test legacy nine-zone projection, legacy-compatible downloads, exact boundaries, both sparse bounds, missing coverage, and rollback across profile identities. |
| The evidence directory is ignored and the release bundle needs a capacity check. | [14-01](14-01-PLAN.md) scopes Git exceptions to published evidence. [14-02](14-02-PLAN.md) records the Free-plan package budget. | Evidence files can be tracked, raw artifacts stay ignored, and the retained releases fit the verified compressed Worker limit. |

### Claim boundaries

Use the artificial-to-natural zenith ratio as the physical quantity. Describe the selection of nine or ten display zones as Astr's classification decision. Treat the comparison maps as models and test them against measurements. Keep current ground accuracy, class agreement, website and app formula parity, and the effect of rounding or substituting a value for sparse records distinguishable in the final report. [Falchi et al. (2016), Results and Table 1](https://doi.org/10.1126/sciadv.1600377) · [Lorenz, Color Scale](https://djlorenz.github.io/astronomy/lp/colors.html) · [LightPollutionMap, Sky Brightness methods](https://www.lightpollutionmap.info/help.html).

## Code review of the gap closure (14-REVIEW.md, 2026-12-12)

CR-01 and CR-02 from the earlier code review are fixed (plans 14-27 and 14-29). The review of the gap-closure changes found 0 critical, 5 warning and 7 info findings. All are open until the owner triages them.

| Finding | Severity | Disposition |
|---|---|---|
| WR-01 Documented order "upload, then rehearsal" can no longer complete | warning | open |
| WR-02 A failure after `zones.bin` is stored leaves the release id stuck | warning | open |
| WR-03 Overwrite protection on multipart completion is untested against R2 | warning | open |
| WR-04 Accuracy bands are the previous release's zone per station, not the live one | warning | open |
| WR-05 `build` and `resume` don't validate id format or chain before a long build | warning | open |
| IN-01 `scripts/README.md` links a removed section | info | open |
| IN-02 Reference pages no longer say the release misses its accuracy targets | info | open |
| IN-03 Places data not tied to `ACTIVE_RELEASE`; two fields checked per row | info | open |
| IN-04 Rehearsal refusal reads the real repo; upload doesn't validate id format | info | open |
| IN-05 A failure part-way through `publish` uses up the id | info | open |
| IN-06 `ZonePlacesTable` builds its own markup; mid-module imports | info | open |
| IN-07 boto3/botocore not pinned | info | open |
