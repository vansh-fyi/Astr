"""Execute the approved regional holdout, preserving matched ground targets."""

from collections import Counter, defaultdict
from datetime import date
import hashlib
import json
import math
from statistics import fmean, median

import numpy as np
from scipy.optimize import least_squares

import astr_zone
from calibrate_zones import (
    CalibrationError, EVIDENCE, REGIONS, ROOT, TREATED, checked_records, json_file,
    predicted_sqm, read_csv, read_stations, reference_luminance, write_json,
)
import zone_profiles
from zone_profiles import PROFILES
from zone_release_format import load_profile, sha256_file
from zone_ground.natural_sky import NATURAL_SQM_BASE

BOOTSTRAPS = 10_000
# Version 1 (14-14) fallback: the production scatter parameters. Version 2 reads fallbackRecipe instead.
LEGACY_CONFIGURATION = {"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80}
# The 2024 report (plan 14-21), read for previousVintage only after its SHA-256 matches.
PREVIOUS_REPORT = EVIDENCE / "calibration-report-2024.json"
PREVIOUS_REPORT_SHA256 = "651fcb5d03458c84e8b4c444c50b16c9ff9bd79c686478b77cb6e6cfff1163d6"
# Raster year recorded for the pinned previous report. Used only after the file's SHA-256 matches; the archived
# report's input is not looked up in the VNL registry (owner decision 2026-12-10 removed it).
PREVIOUS_REPORT_YEAR = 2024
VINTAGE_METRICS = ("n", "nGroups", "bias", "mae", "rmse", "exact", "withinOne")
VINTAGE_SETS = ("overall", "allScored")


def region_folds(stations, regions):
    for region in regions:
        train = [station for station in stations if station["region"] != region]
        test = [station for station in stations if station["region"] == region]
        if not test:
            continue
        if not train or {station["cluster"] for station in train} & {station["cluster"] for station in test}:
            raise CalibrationError(f"No independent training split for {region}")
        yield region, train, test


def profile_signal(profile, radius):
    return float(profile["weighted"][profile["upperEdges"] <= radius].sum())


def training_arrays(stations, profiles, radius):
    signal, natural, observed, weight = [], [], [], []
    group_counts = Counter(station["cluster"] for station in stations)
    for station in stations:
        exposure = profile_signal(profiles[station["h3"]], radius)
        days = station["perDay"]
        for rows in days.values():
            for row in rows:
                signal.append(exposure)
                natural.append(float(row["naturalLuminance"]))
                observed.append(float(row["sqm"]))
                weight.append(1 / (group_counts[station["cluster"]] * len(days) * len(rows)))
    return tuple(np.asarray(items, dtype=np.float64) for items in (signal, natural, observed, weight))


def fit_amplitude(stations, profiles, radius, model):
    signal, natural, observed, weight = training_arrays(stations, profiles, radius)
    if not len(signal) or not np.any(signal > 0):
        raise CalibrationError("Training fold has no nonzero profile signal")
    optimum = least_squares(
        lambda x: np.sqrt(weight / weight.mean()) * (22 - 2.5 * np.log10(natural + x[0] * signal) - observed),
        x0=[model["k"]["initial"]], bounds=model["k"]["bounds"],
        loss=model["loss"], f_scale=model["fScaleMag"],
    )
    if not optimum.success or not np.isfinite(optimum.x[0]):
        raise CalibrationError("Calibration optimizer did not converge")
    return float(optimum.x[0])


def evaluate_station(station, ratio):
    per_day = []
    for readings in station["perDay"].values():
        residuals = [predicted_sqm(float(row["naturalLuminance"]), ratio) - float(row["sqm"]) for row in readings]
        per_day.append([fmean(residuals), fmean(abs(x) for x in residuals), fmean(x*x for x in residuals)])
    observed = astr_zone.zone_from_ratio(max(0, station["centre"]))
    predicted = astr_zone.zone_from_ratio(ratio)
    return np.asarray([*map(fmean, zip(*per_day)), observed == predicted, abs(observed-predicted) <= 1]), observed, predicted


def legacy_ratio(station):
    return astr_zone.legacy_ratio_from_radiance(station["legacy"].get("radiance", 0))


def candidate_ratio(station, profiles, radius, amplitude):
    return profile_signal(profiles[station["h3"]], radius) * amplitude


def group_metrics(items):
    values = defaultdict(list)
    confusion = np.zeros((9, 9), dtype=int)
    for station, (measures, observed, predicted) in items:
        values[station["cluster"]].append(measures)
        confusion[observed - 1, predicted - 1] += 1
    if not values:
        raise CalibrationError("No held-out results for the eligible groups")
    averages = np.array([np.mean(values[cluster], axis=0) for cluster in sorted(values)])
    bias, mae, mse, exact, near = averages.mean(axis=0)
    return {
        "n": len(items), "nGroups": len(values), "bias": float(bias), "mae": float(mae),
        "rmse": math.sqrt(mse), "exact": float(exact), "withinOne": float(near),
        "confusion": confusion.tolist(),
    }, averages


def select_radius(train, profiles, plan):
    variants = plan["variants"]["radiusKm"]
    regions = sorted({station["region"] for station in train})
    if len(regions) < 3:
        return 195, None
    scores = {}
    for radius in variants:
        held_out = []
        for _, inner_train, inner_test in region_folds(train, regions):
            amplitude = fit_amplitude(inner_train, profiles, radius, plan["model"])
            held_out.extend((s, evaluate_station(s, candidate_ratio(s, profiles, radius, amplitude))) for s in inner_test)
        scores[radius] = group_metrics(held_out)[0]["rmse"]
    return min(variants, key=lambda radius: (scores[radius], -radius)), scores


def grouped_interval(values, seed, transform=None):
    if len(values) < 2:
        return None
    rng = np.random.default_rng(seed)
    samples = rng.integers(0, len(values), size=(BOOTSTRAPS, len(values)))
    means = values[samples].mean(axis=1)
    if transform is not None:
        means = transform(means)
    return np.quantile(means, [0.025, 0.975], axis=0).T.tolist()


def paired_summary(entries, seed):
    candidate, c = group_metrics([(s, evaluate_station(s, ratio)) for s, ratio in entries])
    legacy, l = group_metrics([(s, evaluate_station(s, legacy_ratio(s))) for s, _ in entries])
    intervals = grouped_interval(np.column_stack((c, l)), seed, paired_transforms)
    return {"candidate": candidate, "legacy": legacy, "groupBootstrap95": intervals,
            "stations": [s["h3"] for s, _ in entries]}


def paired_transforms(means):
    candidate, legacy = means[:, :5].copy(), means[:, 5:].copy()
    candidate[:, 2] = np.sqrt(candidate[:, 2])
    legacy[:, 2] = np.sqrt(legacy[:, 2])
    return np.column_stack((candidate, legacy, candidate - legacy))


def summarize_strata(entries, seed):
    strata = defaultdict(list)
    for row in entries:
        station = row[0]
        strata[(station["region"], station["band"], station["source"])].append(row)
    return {"/".join(stratum): paired_summary(rows, seed) for stratum, rows in sorted(strata.items())}


def dark_edge_stats(entries, config, seed):
    grouped = defaultdict(list)
    window = config["observedWindow"]
    for station, ratio in entries:
        if window["lowerSignedRatio"] <= station["centre"] <= window["upperSignedRatio"]:
            grouped[station["cluster"]].append((station, ratio))
    regions = defaultdict(Counter)
    below, above = [], []
    for observations in grouped.values():
        categories = {station["darkCategory"] for station, _ in observations}
        region = observations[0][0]["region"]
        if len(categories) != 1 or "ambiguous" in categories:
            regions[region]["ambiguous"] += 1
            continue
        label = categories.pop()
        regions[region][label] += 1
        predicted_above = median(ratio for _, ratio in observations) >= config["ratio"]
        (above if label == "above" else below).append(predicted_above == (label == "above"))
    sensitivity = fmean(above) if above else None
    specificity = fmean(below) if below else None
    balanced = None
    lower = None
    if above and below:
        balanced = (sensitivity + specificity) / 2
        rng = np.random.default_rng(seed)
        samples = [
            np.asarray(side)[rng.integers(len(side), size=(BOOTSTRAPS, len(side)))].mean(axis=1)
            for side in (above, below)
        ]
        lower = float(np.quantile((samples[0] + samples[1]) / 2, 0.05))
    qualifying = sum(min(counts["below"], counts["above"]) >= config["minGroupsPerSidePerRegion"]
                     for counts in regions.values())
    failed = []
    if min(len(above), len(below)) < config["minGroupsPerSide"]:
        failed.append("independent groups per side")
    if qualifying < config["minRegions"]:
        failed.append("regions with independent support on both sides")
    for name, actual, threshold in (("sensitivity", sensitivity, config["minSensitivity"]),
                                     ("specificity", specificity, config["minSpecificity"]),
                                     ("lower confidence bound", lower, config["minLowerBound"])):
        if actual is None or (actual <= threshold if name == "lower confidence bound" else actual < threshold):
            failed.append(name)
    return {"groupsBelow": len(below), "groupsAbove": len(above),
            "ambiguous": sum(counts["ambiguous"] for counts in regions.values()),
            "byRegion": {key: {side: counts[side] for side in ("below", "above", "ambiguous")}
                         for key, counts in sorted(regions.items())},
            "sensitivity": sensitivity, "specificity": specificity,
            "balancedAccuracy": balanced, "lowerConfidenceBound95": lower,
            "failedConditions": failed}


def paired_sensitivity(primary, alternate, seed):
    by_group = defaultdict(list)
    for station, prediction in primary:
        peer = alternate.get((station["h3"], station["source"]))
        if peer is not None:
            index = station["cluster"]
            by_group[index].append(evaluate_station(peer, prediction)[0][0] -
                                   evaluate_station(station, prediction)[0][0])
    shifts = np.asarray([fmean(by_group[group]) for group in sorted(by_group)])
    interval = grouped_interval(shifts, seed)
    supported = len(shifts) >= 20 and interval[0] >= -0.10 and interval[1] <= 0.10
    return {"matchedGroups": len(shifts), "meanShift": float(shifts.mean()) if len(shifts) else None,
            "interval95": interval, "status": "supported" if supported else "inconclusive" if len(shifts) < 20 else "outside equivalence margin"}


def year_slice(rows, year):
    """Readings dated in one calendar year (UTC)."""
    return (f"{year} only", [row for row in rows if row["utc"].startswith(f"{int(year)}-")])


def sensitivity_reports(entries, plan, regions, records):
    """Reference-atmosphere sensitivity. The AOD cutoffs and the window.sensitivity year slices gate
    adoption (referenceSensitivity). window.reportOnlySlices are reported under
    referenceSensitivityReportOnly, which adoption_decision never reads."""
    all_treated = read_csv(TREATED)
    scenarios = []
    selected = plan["referenceAtmosphere"]["source"]["cutoff"]
    for threshold in plan["referenceAtmosphere"]["source"]["sensitivityCutoffs"]:
        records_at_cutoff = [
            {**row, "kept": "True"} for row in all_treated
            if row["excludedReason"] in ("", "haze") and row["aod550"] and float(row["aod550"]) <= threshold
        ]
        scenarios.append((f"AOD≤{threshold:.2f}", records_at_cutoff))
    scenarios += [year_slice(all_treated, year) for year in plan["window"]["sensitivity"]]
    report_only = [year_slice(all_treated, year) for year in plan["window"].get("reportOnlySlices", [])]
    seed = plan["cv"]["seed"]

    def paired_reports(cases):
        reports = {}
        for name, rows in cases:
            peers = {(s["h3"], s["source"]): s for s in read_stations(regions, records, rows) if not s["boundary"]}
            reports[name] = paired_sensitivity(entries, peers, seed)
        return reports

    reports = paired_reports(scenarios)
    extra = {"referenceSensitivityReportOnly": paired_reports(report_only)} \
        if "reportOnlySlices" in plan["window"] else {}
    dark = {}
    for name, magnitude_shift in (("anchor minus 0.20", -0.20), ("anchor plus 0.20", 0.20), ("zero solar slope", None)):
        rows = []
        for row in all_treated:
            if row["kept"] != "True":
                continue
            natural_sqm = NATURAL_SQM_BASE if magnitude_shift is None else float(row["sqmNat"]) + magnitude_shift
            natural = reference_luminance(natural_sqm)
            signed = reference_luminance(float(row["sqm"])) - natural
            rows.append({**row, "sqmNat": natural_sqm, "naturalLuminance": natural,
                         "signedRatio": signed, "rMeas": max(0, signed)})
        peers = {(s["h3"], s["source"]): s for s in read_stations(regions, records, rows) if not s["boundary"]}
        tested = [(peers[s["h3"], s["source"]], ratio) for s, ratio in entries]
        dark[name] = dark_edge_stats(tested, plan["darkEdge"], seed)
    return {"primaryCutoff": selected, "referenceSensitivity": reports, **extra, "naturalSensitivity": dark}


def adoption_decision(summary, sensitivity, plan):
    """Gates on the referenceSensitivity scenarios only; report-only slices never gate."""
    candidate, legacy = summary["candidate"], summary["legacy"]
    margin = max(plan["margin"]["minMag"], legacy["rmse"] * plan["margin"]["minFraction"])
    failed = []
    if abs(candidate["bias"]) > plan["targets"]["absBias"]:
        failed.append("absolute held-out bias")
    if candidate["rmse"] > plan["targets"]["rmse"]:
        failed.append("held-out RMSE")
    if candidate["rmse"] > legacy["rmse"] - margin:
        failed.append("held-out improvement margin")
    if not all(value["status"] == "supported" for value in sensitivity["referenceSensitivity"].values()):
        failed.append("reference-atmosphere equivalence")
    return failed, margin


def scale_decision(adopted, dark, sensitivity, commit):
    reasons = list(dark["failedConditions"])
    if not adopted:
        reasons.insert(0, "calibrated chain did not meet the adoption gate")
    if any(case["failedConditions"] for case in sensitivity["naturalSensitivity"].values()):
        reasons.append("dark edge did not pass all natural-sky sensitivity scenarios")
    model = ("astr-zone-calibrated-10-1" if not reasons else
             "astr-zone-calibrated-1" if adopted else "astr-zone-legacy-ladder-1")
    profile = load_profile(model)
    return {"profile": profile["id"], "modelVersion": model, "edges": profile["edges"],
            "implicitUpperBound": profile["implicitUpperBound"], "preregistrationCommit": commit,
            "decisionReasons": reasons or ["calibrated adoption and dark-edge gates passed"]}


def load_profiles(commit, plan):
    """Profiles written under this preregistration commit from the registered raster for
    inputs.vnlGzipSha256; version 2 also pins the tiled raster hash."""
    inputs = plan["inputs"]
    try:
        tiled = zone_profiles.vnl_source(inputs["vnlGzipSha256"])["tiled"]
    except ValueError as error:
        raise CalibrationError(f"Profile provenance does not match preregistration: {error}") from error
    receipt = json_file(PROFILES.with_suffix(".json"))
    if (receipt["preregistrationCommit"] != commit or receipt["profilesSha256"] != sha256_file(PROFILES)
            or receipt["sourceSha256"] != inputs["vnlGzipSha256"]
            or ("vnlDerivedSha256" in inputs and receipt["derivedSha256"] != inputs["vnlDerivedSha256"])
            or receipt["derivedSha256"] != sha256_file(tiled)):
        raise CalibrationError("Profile provenance does not match preregistration")
    with np.load(PROFILES, allow_pickle=False) as vectors:
        if vectors["edges"].tolist() != plan["profiles"]["annulusEdgesKm"]:
            raise CalibrationError("Profile annuli differ from preregistration")
        profiles = {
            str(cell): {"weighted": weighted, "upperEdges": vectors["edges"][1:], "covered": bool(covered)}
            for cell, weighted, covered in zip(vectors["cells"], vectors["weighted"], vectors["covered"], strict=True)
        }
    return receipt, profiles


def adoption_record(failed, margin, decision, configuration, plan):
    """The builder's chain. A failed adoption uses the preregistered fallbackRecipe (version 2) or the
    14-14 production constants (version 1)."""
    record = {"adopted": not failed, "failedConditions": failed, "requiredRmseImprovement": margin,
              "chain": "legacy-ladder" if failed else "calibrated", "modelVersion": decision["modelVersion"],
              "parameters": configuration}
    if failed:
        recipe = plan.get("fallbackRecipe")
        record["parameters"] = dict(recipe["parameters"]) if recipe else dict(LEGACY_CONFIGURATION)
        if recipe:
            record["recipe"] = recipe["id"]
    return record


def report_lineage(plan):
    """preregistrationVersion, and for version 2 the version 1 preregistration and report it supersedes."""
    lineage = {"preregistrationVersion": plan["version"]}
    supersedes = plan.get("supersedes")
    if supersedes:
        lineage["supersedes"] = {
            "preregistration": {key: supersedes[key] for key in ("version", "commit", "sha256")},
            "report": {key: supersedes["resultsReport"][key] for key in ("path", "sha256")},
        }
    return lineage


def self_scatter(plan):
    """D-06 self-scatter. Version 2 reports both chains: the candidate kernel and the fallback's near field."""
    candidate = {"status": "fixed in candidate", "detail": plan["variants"]["innerAnnulus"]}
    recipe = plan.get("fallbackRecipe")
    if not recipe:
        return candidate
    return {
        "candidate": {**candidate, "rule": "Kernel applied to every native pixel at its true geodesic distance "
                                           "(zone_profiles.radial_profile), unchanged from version 1."},
        "fallback": {"status": "measured by plan 14-25", "recipe": recipe["id"],
                     "rule": recipe["nearField"]["rule"], "evaluationStep": "F6",
                     "measurement": recipe.get("measurement")},
    }


def vintage_year(report):
    """Raster year of a report: its recorded inputHashes.vnlSource.year, else the registry year of its gz hash."""
    source = report["inputHashes"].get("vnlSource") or {}
    if source.get("year") is not None:
        return int(source["year"])
    return zone_profiles.vnl_source(report["inputHashes"]["vnlGzipSha256"])["year"]


def previous_vintage(report):
    """Compare this report with the 2024 report. The 2024 file is parsed only after its SHA-256 matches."""
    data = PREVIOUS_REPORT.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if digest != PREVIOUS_REPORT_SHA256:
        raise CalibrationError(f"{PREVIOUS_REPORT.name} SHA-256 {digest} is not the pinned {PREVIOUS_REPORT_SHA256}")
    declared = report.get("supersedes", {}).get("report", {}).get("sha256", digest)
    if declared != digest:
        raise CalibrationError(f"Preregistration supersedes.resultsReport.sha256 {declared} is not {digest}")
    previous = json.loads(data)
    years = [PREVIOUS_REPORT_YEAR, vintage_year(report)]
    if years[0] == years[1]:
        raise CalibrationError(f"Previous vintage has the same raster year {years[0]}")
    old, new = (str(year) for year in years)
    pair = {old: previous, new: report}

    def side_by_side(read):
        return {year: read(document) for year, document in pair.items()}

    metrics = {}
    for name in VINTAGE_SETS:
        metrics[name] = {}
        for chain in ("candidate", "legacy"):
            values = side_by_side(lambda d: {key: d["heldOut"][name][chain][key] for key in VINTAGE_METRICS})
            values["difference"] = {key: values[new][key] - values[old][key] for key in VINTAGE_METRICS}
            metrics[name][chain] = values
    identical, differences = {}, {}
    for name in VINTAGE_SETS:
        before, after = previous["heldOut"][name]["stations"], report["heldOut"][name]["stations"]
        key = str(len(before))
        identical[key] = sorted(before) == sorted(after)
        if not identical[key]:
            differences[key] = {"onlyPrevious": sorted(set(before) - set(after)),
                                "onlyCurrent": sorted(set(after) - set(before))}
    try:
        path = PREVIOUS_REPORT.relative_to(ROOT).as_posix()
    except ValueError:
        path = str(PREVIOUS_REPORT)
    adoption = side_by_side(lambda d: {"adopted": d["adoption"]["adopted"], "chain": d["adoption"]["chain"]})
    profile = side_by_side(lambda d: d["scaleDecision"]["profile"])
    return {
        "report": {"path": path, "sha256": digest}, "years": years,
        "adoption": adoption, "failedConditions": side_by_side(lambda d: d["adoption"]["failedConditions"]),
        "scaleProfile": profile, "metrics": metrics,
        "heldOutStationsIdentical": identical, "heldOutStationDifferences": differences,
        "legacyMetricsIdentical": all(previous["heldOut"][name]["legacy"] == report["heldOut"][name]["legacy"]
                                      for name in VINTAGE_SETS),
        "verdictChanged": adoption[old] != adoption[new], "scaleChanged": profile[old] != profile[new],
        "legacyNote": "The legacy comparator reads the shipped release, so its metrics cannot depend on the raster.",
    }


def evaluate(commit, plan):
    receipt, profiles = load_profiles(commit, plan)
    regions = json_file(REGIONS)
    records = checked_records()
    all_stations = list(read_stations(regions, records))
    if {s["h3"] for s in all_stations} != profiles.keys():
        raise CalibrationError("Profile station set differs from the ground station set")
    eligible = [s for s in all_stations if not s["boundary"] and profiles[s["h3"]]["covered"]]
    trainable = [s for s in eligible if s["band"] in plan["adoptionRule"]["eligibleBands"]]
    held_out, folds, failures = [], [], []
    for region, train, test in region_folds(eligible, plan["cv"]["folds"]):
        training = [s for s in train if s["band"] in plan["adoptionRule"]["eligibleBands"]]
        radius, nested = select_radius(training, profiles, plan)
        amplitude = fit_amplitude(training, profiles, radius, plan["model"])
        folds.append({"region": region, "nTrain": len(training), "nTest": len(test),
                      "nTrainGroups": len({s["cluster"] for s in training}),
                      "nTestGroups": len({s["cluster"] for s in test}),
                      "rmaxKm": radius, "k": amplitude, "nestedRmseByRadius": nested})
        held_out.extend((s, candidate_ratio(s, profiles, radius, amplitude)) for s in test)
    if len(held_out) != len(eligible):
        raise CalibrationError("Held-out station coverage disagrees with configured folds")
    seed = plan["cv"]["seed"]
    adoption_sample = [(s, ratio) for s, ratio in held_out if s["band"] in plan["adoptionRule"]["eligibleBands"]]
    summary = paired_summary(adoption_sample, seed)
    sensitivity = sensitivity_reports(adoption_sample, plan, regions, records)
    dark = dark_edge_stats(held_out, plan["darkEdge"], seed)
    failed, margin = adoption_decision(summary, sensitivity, plan)
    decision = scale_decision(not failed, dark, sensitivity, commit)
    for station, ratio in held_out:
        bias = float(evaluate_station(station, ratio)[0][0])
        if abs(bias) > plan["targets"]["rmse"]:
            failures.append({"h3": station["h3"], "region": station["region"],
                             "bias": bias, "tag": "cause unconfirmed"})
    exclusions = {
        "boundary": [s["h3"] for s in all_stations if s["boundary"]],
        "incompleteProfile": [s["h3"] for s in all_stations if not profiles[s["h3"]]["covered"]],
    }
    held_out_report = {"overall": summary, "strata": summarize_strata(held_out, seed),
                       "allScored": paired_summary(held_out, seed), **sensitivity}
    sealed = PROFILES.parent / "held-out.json"
    # Seal the held-out results before any training on the combined set.
    write_json(sealed, held_out_report)
    counts = Counter(fold["rmaxKm"] for fold in folds)
    radius = max(counts, key=lambda variant: (counts[variant], variant))
    amplitude = fit_amplitude(trainable, profiles, radius, plan["model"])
    configuration = {"k": amplitude, **plan["model"]["fixed"], "rmaxKm": radius}
    lineage = report_lineage(plan)
    report = {
        "preregistrationCommit": commit, **lineage, "inputHashes": plan["inputs"],
        "profilesSha256": receipt["profilesSha256"], "derivedRasterSha256": receipt["derivedSha256"],
        "createdOn": date.today().isoformat(), "folds": folds, "heldOut": held_out_report,
        "heldOutSha256BeforeRefit": sha256_file(sealed), "darkEdgeStats": dark, "scaleDecision": decision,
        "notValidatedBands": [band for band, result in plan["strata"]["legacyBands"].items() if result["status"] != "validatable"],
        "exclusions": exclusions, "failingStations": failures,
        "d06": {
            "rmax": {"status": "tested", "variantsKm": plan["variants"]["radiusKm"], "winningRadiusCounts": dict(counts)},
            "selfScatter": self_scatter(plan),
            "latitudeDistortion": {"status": "area and distance accounted for", "detail": "WGS84 authalic-sphere distances and latitude-dependent pixel areas."},
            "elevation": {"status": "untested", "detail": plan["variants"]["elevation"]},
            "blueBlindness": {"status": "untested", "detail": plan["variants"]["spectral"]},
            "maxAccumulator": {"status": "centre evaluated in candidate profiles"},
        },
        "adoption": adoption_record(failed, margin, decision, configuration, plan),
        "finalCandidateFit": {"parameters": configuration, "n": len(trainable),
                              "nGroups": len({s["cluster"] for s in trainable})},
        "accuracyNote": "Measured against ground observations under the recorded natural-sky assumptions. Formula parity is separate.",
    }
    if "supersedes" in lineage:
        report["previousVintage"] = previous_vintage(report)
    benchmark = {
        "preregistrationCommit": commit, "preregistrationVersion": plan["version"],
        "metrics": ["bias", "mae", "rmse", "exact", "withinOne"],
        "bootstrapColumnOrder": ["candidate", "legacy", "candidate-minus-legacy"],
        "referenceUnits": "Astr 174 µcd/m²; errors in observed SQM magnitudes",
        "instrument": plan["strata"]["sources"], "window": plan["window"],
        "commonStationComparison": summary, "exclusions": exclusions, "darkEdgeStats": dark,
        "layers": {
            layer["id"]: {**layer, "status": "historical context" if layer.get("use") else "numeric benchmark unavailable"}
            for layer in plan["comparatorProtocol"]["layers"]
        },
        "comparativeClaimSupported": False,
    }
    write_json(EVIDENCE / "comparator-benchmark.json", benchmark)
    write_json(EVIDENCE / "calibration-report.json", report)
    print(f"{report['adoption']['chain']}: candidate RMSE {summary['candidate']['rmse']:.3f}; "
          f"legacy {summary['legacy']['rmse']:.3f}; {decision['profile']}")
