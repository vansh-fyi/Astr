"""Provisional SQM natural-background treatment for calibration feasibility."""

import math

# Kyba et al. (2015), Methods, use 21.6 magSQM/arcsec² as their historic
# natural sky unit. Anchoring that value to 100 SFU here is a proposal.
NATURAL_SQM_BASE = 21.6
F107_REFERENCE = 100.0  # proposal, SFU
# Proposal for SQM sensitivity. Krisciunas et al. (2007), Fig. 5, shows a
# V-band association with lagged solar flux, not a transferable SQM coefficient.
AIRGLOW_SLOPE_MAG_PER_SFU = 0.41 / 145
# Proposal. Alarcon et al. (2021), §III.2.3, use 40 degrees for TESS.
GALACTIC_B_CUT_DEG = 20
# Proposal. CTIO/Paranal V-band distributions span about 0.20 mag standard
# deviation (Krisciunas et al., Table 6). This is an uncertainty scenario,
# rather than an independent estimate for these SQM readings.
NATURAL_SIGMA_MAG = 0.20


def natural_sqm(f107):
    return NATURAL_SQM_BASE - AIRGLOW_SLOPE_MAG_PER_SFU * (f107 - F107_REFERENCE)


def signed_ratio(sqm, sqm_nat):
    return math.expm1((sqm_nat - sqm) * (0.4 * math.log(10)))


def r_measured(sqm, sqm_nat):
    return max(0.0, signed_ratio(sqm, sqm_nat))


def sigma_nat():
    return NATURAL_SIGMA_MAG
