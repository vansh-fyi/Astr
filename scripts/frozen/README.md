# Frozen sky model snapshot

`astr_sky_uncalibrated_50784cd.py.txt` is a byte-identical copy of `scripts/astr_sky.py` before calibration, at commit
`50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6`. Its SHA-256 is
`3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926`, as pinned by
`docs/data/verdict/preregistration.json`. The snapshot preserves those bytes if a squash merge drops the original commit.

The app, the website and other live code use `scripts/astr_sky.py`. The frozen snapshot is never imported. Its `.txt`
suffix keeps it out of Python imports, and adding a header would change its hash. Treat the snapshot as read-only.
Git does not store a read-only bit, so the tests enforce its hash. Never edit, reformat, regenerate or rename it.

`scripts/test_frozen_snapshot.py`, `scripts/test_verdict_prereg.py` and `scripts/test_calibration_before_after.py` read the
snapshot. To reproduce the frozen studies, copy it into a throwaway root as `scripts/astr_sky.py` and copy
`test/fixtures/astr_sky_model.uncalibrated.vectors.json` there as `test/fixtures/astr_sky_model.vectors.json`. The vectors
have the preregistered SHA-256 `59a3b391081abbaffe726917a755d92d82295e4ae127bcfe85d976a5e7c577b1`. See
[the reproduction recipe](../calibration_research_note.md#what-reproduces-where).
