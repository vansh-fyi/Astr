#!/usr/bin/env python3
"""Prepare signed ground observations and evaluate the pinned legacy baseline."""

import argparse
from collections import Counter, defaultdict
import csv
from datetime import date
import hashlib
import json
import math
import re
from statistics import fmean, median, pstdev
import subprocess

import h3

import astr_sky
import astr_zone
from zone_ground.natural_sky import (
    GALACTIC_B_CUT_DEG, natural_sqm, signed_ratio, sigma_nat,
)
from zone_reference_locations import EVIDENCE, RELEASE, RELEASE_SHA, ROOT, stored
from zone_release_format import open_records, sha256_file


class CalibrationError(ValueError):
    """Calibration evidence is missing or inconsistent."""


TREATED = EVIDENCE / "ground-treated.csv"
REGIONS = EVIDENCE / "regions.json"
PREREG = EVIDENCE / "preregistration.json"
TREATED_FIELDS = ("readingId", "source", "instrument", "utc", "h3", "sqm", "sqmNat",
                  "naturalLuminance", "signedRatio", "rMeas", "sigmaNat", "aod550", "kept", "excludedReason")
BANDS = ("1-3", "4-6", "7-9")
REFERENCES = {
    "kyba2015": "https://pmc.ncbi.nlm.nih.gov/articles/PMC5389131/",
    "krisciunas2007": "https://doi.org/10.1086/519564",
    "alarcon2021": "https://arxiv.org/html/2105.01066#S3.SS2.SSS3",
    "falchi2016": "https://pmc.ncbi.nlm.nih.gov/articles/PMC4928945/",
}


def json_file(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def read_csv(path):
    with path.open(newline="", encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


def exclusion(row, inputs, cutoff):
    if row["insideVnlCoverage"] != "True":
        return "outside-coverage"
    if abs(float(inputs["galacticB"])) < GALACTIC_B_CUT_DEG:
        return "galactic"
    if cutoff is not None:
        if not inputs["aod550"]:
            return "haze-missing"
        if float(inputs["aod550"]) > cutoff:
            return "haze"
    return ""


def treat(row, inputs, cutoff):
    sqm = float(row["sqm"])
    base = natural_sqm(float(inputs["f107"]))
    natural_luminance = reference_luminance(base)
    ratio = natural_luminance * signed_ratio(sqm, base)
    reason = exclusion(row, inputs, cutoff)
    return {
        **{field: row[field] for field in ("readingId", "source", "instrument", "utc", "h3")},
        "sqm": sqm, "sqmNat": base, "naturalLuminance": natural_luminance, "signedRatio": ratio, "rMeas": max(0, ratio),
        "sigmaNat": sigma_nat(), "aod550": inputs["aod550"],
        "kept": not reason, "excludedReason": reason,
    }


def natural(check=False):
    inputs_path = EVIDENCE / "ground-inputs.csv"
    evidence = json_file(EVIDENCE / "natural-inputs.json")
    if sha256_file(inputs_path) != evidence["csvSha256"]:
        raise CalibrationError("Natural-input CSV hash mismatch")
    inputs = {row["readingId"]: row for row in read_csv(inputs_path)}
    snapshot_path = EVIDENCE / "ground-snapshot.json"
    ground_path = EVIDENCE / "ground-readings.csv"
    if sha256_file(snapshot_path) != evidence["groundSnapshotSha256"]:
        raise CalibrationError("Ground snapshot manifest hash mismatch")
    if sha256_file(ground_path) != json_file(snapshot_path)["csv"]["sha256"]:
        raise CalibrationError("Ground observation CSV hash mismatch")
    source = read_csv(ground_path)
    if set(inputs) != {row["readingId"] for row in source}:
        raise CalibrationError("Ground snapshots have different reading IDs")
    decision = evidence["d18Decision"]
    cutoff = decision["cutoff"] if decision["option"] == "option-a" else None
    results = [treat(row, inputs[row["readingId"]], cutoff) for row in source]
    results.sort(key=lambda row: row["readingId"])
    sensitivity = []
    for threshold in [cutoff, *decision.get("sensitivityCutoffs", [])]:
        sample = [row for row in source if not exclusion(row, inputs[row["readingId"]], threshold)]
        aod = [float(inputs[row["readingId"]]["aod550"]) for row in sample if inputs[row["readingId"]]["aod550"]]
        sensitivity.append({
            "cutoff": threshold, "readings": len(sample), "stations": len({row["h3"] for row in sample}),
            "medianAod550": median(aod) if aod else None,
        })
    reference = decision["referenceAod550"]
    atmosphere = {
        "name": f"Phase 13 clean-air reference, AOD550 {reference:.2f}",
        "aod550": reference, "kV": astr_sky.extinction_k_v(reference, 0), "elevation": 0,
        "source": decision, "namedReferenceMatchesSkyModel": reference == astr_sky.AOD_REFERENCE,
        "matchesSkyModel": False, "sampleSupport": "Pending held-out sensitivity and uncertainty analysis.",
        "selectionSensitivity": sensitivity,
        "units": "Natural luminance and signed artificial residual are expressed in units of the fixed Astr 22.0 mag/arcsec² reference.",
        "exclusions": dict(Counter(row["excludedReason"] or "kept" for row in results)),
        "sources": REFERENCES,
        "naturalTreatment": {
            "level": "Kyba et al. (2015), Methods, define the historic natural sky unit at 21.6 magSQM/arcsec². Its use as an anchor at 100 SFU here is provisional.",
            "solar": "Krisciunas et al. (2007), Fig. 5, report a correlation in V with lagged F10.7 annual averages. The same-day coefficient applied to single SQM readings is a provisional proxy.",
            "galaxy": "The 20° exclusion is a sample-retention proposal. Alarcon et al. (2021) used 40° with TESS.",
            "uncertainty": "0.20 mag is a sensitivity assumption motivated by CTIO/Paranal V-band spread. It is not an independently measured SQM uncertainty.",
        },
        "comparison": "Falchi et al. K = 1 gives V-band extinction of 0.33 mag at sea level, for comparison only.",
    }
    if check:
        actual = read_csv(TREATED)
        expected = [{field: str(row[field]) for field in TREATED_FIELDS} for row in results]
        if actual != expected or json_file(EVIDENCE / "reference-atmosphere.json") != atmosphere:
            raise CalibrationError("Treated evidence does not match the pinned inputs")
    else:
        with TREATED.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, TREATED_FIELDS, lineterminator="\n")
            writer.writeheader()
            writer.writerows(results)
        write_json(EVIDENCE / "reference-atmosphere.json", atmosphere)
    print(f"Treated {len(results)} readings, kept {sum(row['kept'] for row in results)}")


def region(lat, lon, regions):
    for rule in regions["rules"]:
        if rule.get("fallback"):
            return rule["id"]
        south, north = rule["latitude"]
        west, east = rule["longitude"]
        if south <= lat < north and west <= lon < east:
            return rule["id"]
    raise CalibrationError("Macro-region rules require a fallback")


def read_stations(regions, records, treated=None):
    rows = read_csv(TREATED) if treated is None else treated
    locations = defaultdict(list)
    for row in rows:
        if row["kept"] == "True":
            source = f"{row['source']}/{row['instrument']}"
            if source not in regions["grouping"]["sourceStrata"]:
                raise CalibrationError(f"Unregistered source stratum {source}")
            locations[row["h3"], source].append(row)
    for (cell, source), readings in sorted(locations.items()):
        lat, lon = h3.cell_to_latlng(cell)
        macro = region(lat, lon, regions)
        cluster = h3.cell_to_parent(cell, regions["grouping"]["independenceResolution"])
        boundary = any(region(*h3.cell_to_latlng(peer), regions) != macro for peer in h3.grid_disk(cluster, 1))
        legacy = stored(records, cell)
        band = BANDS[(legacy.get("zone", 1) - 1) // 3]
        per_day = defaultdict(list)
        for reading in readings:
            per_day[reading["utc"][:10]].append(reading)
        daily_ratio = [median(float(row["signedRatio"]) for row in day) for day in per_day.values()]
        centre = median(daily_ratio)
        uncertainty = max(sigma_nat(), between_night_scatter(per_day))
        natural_centre = median(float(row["naturalLuminance"]) for row in readings)
        lo = centre + natural_centre * (1 - 10 ** (0.4 * uncertainty))
        hi = centre + natural_centre * (1 - 10 ** (-0.4 * uncertainty))
        dark_edge = regions["grouping"]["darkBoundary"]
        category = "below" if hi < dark_edge else ("above" if lo >= dark_edge else "ambiguous")
        yield {"h3": cell, "source": source, "region": macro, "cluster": cluster,
               "boundary": boundary, "band": band, "perDay": per_day,
               "centre": centre, "observedBand": BANDS[(astr_zone.zone_from_ratio(max(0, centre)) - 1) // 3],
               "darkCategory": category, "legacy": legacy}


def reference_luminance(sqm):
    return 10 ** (0.4 * (astr_zone.REFERENCE_SQM - sqm))


def between_night_scatter(per_day):
    return pstdev(median(float(row["sqm"]) - float(row["sqmNat"]) for row in day)
                  for day in per_day.values())


def predicted_sqm(natural_luminance, artificial_ratio):
    return astr_zone.REFERENCE_SQM - 2.5 * math.log10(natural_luminance + artificial_ratio)


def checked_records():
    if sha256_file(RELEASE) != RELEASE_SHA:
        raise CalibrationError("Legacy dataset SHA-256 mismatch")
    return open_records(RELEASE)


def feasibility():
    regions = json_file(REGIONS)
    thresholds = regions["validatable"]
    stations = list(read_stations(regions, checked_records()))
    counts = Counter((s["region"], s["band"]) for s in stations)
    matrix = {
        rule["id"]: {band: counts[rule["id"], band] for band in BANDS}
        for rule in regions["rules"]
    }
    bands = {}
    for band in BANDS:
        n = sum(row[band] for row in matrix.values())
        qualifying = sum(row[band] >= thresholds["stationsPerRegionBand"] for row in matrix.values())
        validatable = n >= thresholds["stationsPerBand"] and qualifying >= thresholds["regionsPerBand"]
        bands[band] = {
            "stations": n, "qualifyingRegions": qualifying,
            "status": "validatable" if validatable else "not validated",
        }
    clusters = defaultdict(set)
    for station in stations:
        if not station["boundary"]:
            clusters[station["cluster"]].add(station["darkCategory"])
    dark = Counter(next(iter(labels)) if len(labels) == 1 else "ambiguous" for labels in clusters.values())
    write_json(EVIDENCE / "feasibility.json", {
        "stationCount": len(stations), "thresholds": thresholds, "bands": bands,
        "regions": matrix,
        "regionStatus": {name: {band: "validatable" if count >= thresholds["stationsPerRegionBand"] else "not validated"
                                for band, count in row.items()} for name, row in matrix.items()},
        "sources": dict(Counter(s["source"] for s in stations)),
        "observedBands": dict(Counter(s["observedBand"] for s in stations)),
        "independentGroups": len(clusters),
        "darkBoundaryGroups": {label: dark[label] for label in ("below", "above", "ambiguous")},
        "boundaryStations": sum(s["boundary"] for s in stations),
        "limits": "The 8% comparison uses a provisional natural-term uncertainty envelope. It is not a held-out detection test.",
    })
    print(f"Feasibility: {len(stations)} stations, {len(clusters)} geographic groups")


def metrics(scored):
    if not scored:
        raise CalibrationError("No stations to score")
    confusion = [[0] * 9 for _ in range(9)]
    for _, _, _, observed, predicted in scored:
        confusion[observed - 1][predicted - 1] += 1
    return {
        "n": len(scored), "bias": fmean(row[0] for row in scored),
        "mae": fmean(row[1] for row in scored),
        "rmse": math.sqrt(fmean(row[2] for row in scored)),
        "withinOne": fmean(abs(row[3] - row[4]) <= 1 for row in scored), "confusion": confusion,
    }


def score(station):
    legacy = astr_zone.legacy_ratio_from_radiance(station["legacy"].get("radiance", 0))
    daily = []
    for day in station["perDay"].values():
        residuals = [predicted_sqm(float(row["naturalLuminance"]), legacy) - float(row["sqm"]) for row in day]
        daily.append((fmean(residuals), fmean(abs(r) for r in residuals), fmean(r * r for r in residuals)))
    observed_zone = astr_zone.zone_from_ratio(max(0, station["centre"]))
    return (*map(fmean, zip(*daily)), observed_zone, astr_zone.zone_from_ratio(legacy))


def require_committed(path, root=ROOT):
    path = str(path.relative_to(root))
    commit = subprocess.check_output(["git", "log", "-1", "--format=%H", "--", path], cwd=root, text=True).strip()
    dirty = subprocess.run(["git", "diff", "--quiet", "HEAD", "--", path], cwd=root, check=False)
    if not commit or dirty.returncode:
        raise CalibrationError(f"{path} must be committed and unmodified")
    return commit


def baseline():
    commit = require_committed(REGIONS)
    stations = list(read_stations(json_file(REGIONS), checked_records()))
    scored = [score(station) for station in stations]
    strata = defaultdict(list)
    repeat_scatter = []
    for station, result in zip(stations, scored, strict=True):
        strata[f"{station['region']}/{station['band']}/{station['source']}"].append(result)
        per_day = station["perDay"]
        if len(per_day) >= 2:
            repeat_scatter.append(between_night_scatter(per_day))
    write_json(EVIDENCE / "legacy-baseline.json", {
        "createdOn": date.today().isoformat(),
        "inputs": {"treatedCsvSha256": sha256_file(TREATED), "legacyReleaseSha256": RELEASE_SHA, "regionsCommit": commit},
        "overall": metrics(scored), "strata": {key: metrics(values) for key, values in sorted(strata.items())},
        "measuredScatter": {
            "repeatStations": len(repeat_scatter),
            "medianBetweenNightMag": median(repeat_scatter) if repeat_scatter else None,
            "naturalTermScenarioMag": sigma_nat(),
            "overlap": "Between-night spread already includes natural variability. With no independent decomposition, report the two estimates separately and do not add them.",
        },
        "method": "Prediction minus observed SQM; equal weights across stations and across UTC dates within stations. Zone confusion uses ratios clipped for labels only.",
    })
    print(f"Scored {len(scored)} stations against the legacy release")


PREREG_REQUIRED = {
    "version", "inputs", "referenceAtmosphere", "window", "strata", "targets", "margin",
    "adoptionRule", "cv", "model", "profiles", "variants", "finalFit", "failureTags",
    "reporting", "darkEdge", "comparatorProtocol",
}
PREREG_VERSIONS = (1, 2)
# D-03b: version 2 supersedes version 1 and declares every difference from it.
PREREG_V2_REQUIRED = {"supersedes", "forcedChanges", "ownerDecidedChanges", "fallbackRecipe"}
FALLBACK_PARAMETERS = ("fraction", "L_km", "d0_km", "beta", "rmaxKm")
SHA256_HEX = re.compile(r"[0-9a-f]{64}")
COMMIT_HEX = re.compile(r"[0-9a-f]{40}")


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def validate_prereg(document):
    missing = PREREG_REQUIRED - document.keys()
    if missing:
        raise CalibrationError(f"Missing preregistration fields: {', '.join(sorted(missing))}")
    if "candidateResults" in document:
        raise CalibrationError("Preregistration must precede candidate results")
    version = document["version"]
    if type(version) is not int or version not in PREREG_VERSIONS:
        raise CalibrationError(f"Unsupported preregistration version {version!r}; supported: {PREREG_VERSIONS}")
    try:
        targets = document["targets"]
        if not 0 < targets["measuredScatter"] <= targets["rmse"] or targets["absBias"] <= 0:
            raise CalibrationError("Targets are invalid or tighter than measured scatter")
        if document["model"]["freeParameters"] != ["k"] or document["model"]["response"] != "uncensored-observed-total-magnitude":
            raise CalibrationError("Candidate must use one free amplitude and uncensored total magnitudes")
        if document["cv"]["scheme"] != "leave-one-region-out" or document["cv"]["groupResolution"] != 4:
            raise CalibrationError("Spatial grouping is required")
        edge = document["darkEdge"]
        if edge["ratio"] != 0.08 or not all(
            0 < edge[key] <= 1 for key in ("minSensitivity", "minSpecificity", "minLowerBound")
        ) or not all(edge[key] >= 1 for key in ("minGroupsPerSide", "minRegions", "minGroupsPerSidePerRegion")):
            raise CalibrationError("Missing or invalid dark boundary thresholds")
        comparator = document["comparatorProtocol"]
        if not comparator["layers"] or comparator["fittingUse"] != "prohibited":
            raise CalibrationError("Comparators must be identified and excluded from fitting")
        if version == 2:
            validate_prereg_v2(document)
    except (KeyError, TypeError, AttributeError) as error:
        raise CalibrationError(f"Incomplete preregistration: {error!r}") from error


def validate_prereg_v2(document):
    missing = PREREG_V2_REQUIRED - document.keys()
    if missing:
        raise CalibrationError(f"Missing preregistration version 2 fields: {', '.join(sorted(missing))}")
    supersedes = document["supersedes"]
    if supersedes["version"] != 1 or not COMMIT_HEX.fullmatch(supersedes["commit"]) \
            or not SHA256_HEX.fullmatch(supersedes["sha256"]):
        raise CalibrationError("supersedes must name version 1 by full commit and SHA-256")
    for name, needs_to in (("forcedChanges", True), ("ownerDecidedChanges", False)):
        entries = document[name]
        if not isinstance(entries, list) or not entries:
            raise CalibrationError(f"{name} must list at least one declared change")
        for entry in entries:
            if not isinstance(entry.get("path"), str) or not entry["path"] or not entry.get("reason") \
                    or "from" not in entry or (needs_to and "to" not in entry):
                raise CalibrationError(f"{name} entries need path, from{', to' if needs_to else ''} and reason")
    recipe = document["fallbackRecipe"]
    rule = recipe["nearField"]["rule"]
    if not isinstance(rule, str) or not rule.strip():
        raise CalibrationError("fallbackRecipe.nearField.rule must state the near-field rule")
    parameters = recipe["parameters"]
    if sorted(parameters) != sorted(FALLBACK_PARAMETERS) or not all(
            is_number(parameters[key]) and parameters[key] > 0 for key in FALLBACK_PARAMETERS):
        raise CalibrationError(f"fallbackRecipe.parameters must give positive {', '.join(FALLBACK_PARAMETERS)}")
    inputs = document["inputs"]
    if not SHA256_HEX.fullmatch(inputs["vnlDerivedSha256"]):
        raise CalibrationError("inputs.vnlDerivedSha256 must pin the tiled raster")
    source = inputs["vnlSource"]
    if not isinstance(source["name"], str) or type(source["bytes"]) is not int or type(source["year"]) is not int:
        raise CalibrationError("inputs.vnlSource must give name, bytes and year")


PREREG_RELATIVE = PREREG.relative_to(ROOT).as_posix()
# D-03b: version 1, frozen before the 2024 candidate run. Version 2 may supersede only this blob.
PREREG_V1 = {"commit": "a9e20de71ace489a10f02cf104ed2395b1c04d05",
             "sha256": "507fe2ce17bc064c3ab2cdbfc0c09730b23b3e76c674cefff9c3df1776cca6ae"}
LINEAGE_BOOKKEEPING = ("version", "supersedes", "forcedChanges", "ownerDecidedChanges", "changeNotes")
PATH_TOKEN = re.compile(r"(?:^|\.)([^.\[\]]+)|\[(\d+)\]")
ABSENT = object()


def leaf_paths(value, prefix=""):
    """Leaf paths of a JSON document: dotted keys, [index] for list items. Empty containers are leaves."""
    if isinstance(value, dict) and value:
        for key, item in value.items():
            yield from leaf_paths(item, f"{prefix}.{key}" if prefix else key)
    elif isinstance(value, list) and value:
        for index, item in enumerate(value):
            yield from leaf_paths(item, f"{prefix}[{index}]")
    else:
        yield prefix, value


def path_value(document, path):
    """The value at a leaf_paths-style path, or ABSENT."""
    tokens = list(PATH_TOKEN.finditer(path))
    if not tokens or "".join(token.group(0) for token in tokens) != path:
        raise CalibrationError(f"Malformed declared path {path!r}")
    value = document
    for token in tokens:
        key, index = token.groups()
        if key is not None and isinstance(value, dict) and key in value:
            value = value[key]
        elif index is not None and isinstance(value, list) and int(index) < len(value):
            value = value[int(index)]
        else:
            return ABSENT
    return value


def canonical(value):
    """Type-exact comparison form: 3 and 3.0 and true differ. ABSENT compares as JSON null."""
    return json.dumps(None if value is ABSENT else value, sort_keys=True, ensure_ascii=False)


def covers(declared, path):
    return path == declared or path.startswith((declared + ".", declared + "["))


def prereg_lineage(previous, current):
    """D-03b: every leaf that differs between version 1 and version 2 must lie under a declared path,
    every declared path must change, and each declaration's from and to must equal the actual version 1
    and version 2 values (from null marks a path absent from version 1). Bookkeeping keys are exempt."""
    problems = []
    if previous.get("version") != 1 or current.get("version") != 2:
        problems.append("lineage compares version 1 with version 2")
    old, new = dict(leaf_paths(previous)), dict(leaf_paths(current))
    changed = sorted(path for path in old.keys() | new.keys()
                     if (path in old) != (path in new) or canonical(old.get(path)) != canonical(new.get(path)))
    changed = [path for path in changed if re.match(r"[^.\[]+", path).group(0) not in LINEAGE_BOOKKEEPING]
    declarations = [("forced", entry) for entry in current.get("forcedChanges", [])]
    declarations += [("ownerDecided", entry) for entry in current.get("ownerDecidedChanges", [])]
    declared = []
    for kind, entry in declarations:
        path = entry["path"]
        if re.match(r"[^.\[]+", path).group(0) in LINEAGE_BOOKKEEPING:
            problems.append(f"declared path {path} is a bookkeeping key")
        if any(covers(other, path) or covers(path, other) for other in declared):
            problems.append(f"declared path {path} overlaps another declaration")
        declared.append(path)
        before, after = path_value(previous, path), path_value(current, path)
        if (before is ABSENT) == (after is ABSENT) and canonical(before) == canonical(after):
            problems.append(f"declared path {path} did not change")
            continue
        if canonical(entry["from"]) != canonical(before):
            problems.append(f"declared path {path}: from {canonical(entry['from'])} is not the version 1 value")
        if (kind == "forced" or "to" in entry) and canonical(entry.get("to")) != canonical(after):
            problems.append(f"declared path {path}: to {canonical(entry.get('to'))} is not the version 2 value")
    undeclared = [path for path in changed if not any(covers(declared_path, path) for declared_path in declared)]
    problems += [f"undeclared change at {path}: {canonical(old.get(path, ABSENT))} -> {canonical(new.get(path, ABSENT))}"
                 for path in undeclared]
    if problems:
        raise CalibrationError(f"Preregistration lineage failed ({len(undeclared)} undeclared changes): "
                               + "; ".join(problems))
    return {"declarations": len(declarations), "forced": sum(kind == "forced" for kind, _ in declarations),
            "ownerDecided": sum(kind == "ownerDecided" for kind, _ in declarations),
            "changedPaths": len(changed), "undeclared": 0}


def superseded_prereg(document, root=ROOT, descendant="HEAD"):
    """Version 1 read from git: an ancestor of the descendant, hashing to supersedes.sha256, and the
    frozen version 1 pinned in PREREG_V1."""
    supersedes = document["supersedes"]
    commit = supersedes["commit"]
    if not COMMIT_HEX.fullmatch(commit):
        raise CalibrationError("supersedes.commit must be a full commit hash")
    ancestor = subprocess.run(["git", "merge-base", "--is-ancestor", commit, descendant], cwd=root,
                              capture_output=True, check=False)
    if ancestor.returncode:
        raise CalibrationError(f"supersedes.commit {commit} is not an ancestor of {descendant}")
    blob = subprocess.run(["git", "cat-file", "blob", f"{commit}:{PREREG_RELATIVE}"], cwd=root,
                          capture_output=True, check=False)
    if blob.returncode:
        raise CalibrationError(f"{PREREG_RELATIVE} is absent at supersedes.commit {commit}")
    if hashlib.sha256(blob.stdout).hexdigest() != supersedes["sha256"]:
        raise CalibrationError(f"supersedes.sha256 does not match the version 1 blob at {commit}")
    if {"commit": commit, "sha256": supersedes["sha256"]} != PREREG_V1:
        raise CalibrationError(f"Version 2 must supersede the frozen version 1 ({PREREG_V1['commit']}, "
                               f"SHA-256 {PREREG_V1['sha256']})")
    previous = json.loads(blob.stdout)
    if previous.get("version") != 1:
        raise CalibrationError(f"The preregistration at {commit} is not version 1")
    return previous


def require_committed_prereg(root=ROOT):
    """D-03b: the preregistration is committed and unmodified. Version 2 must also be committed alone,
    supersede the frozen version 1 in its history and declare every difference from it."""
    path = root / PREREG_RELATIVE
    commit = require_committed(path, root)
    document = json_file(path)
    validate_prereg(document)
    if document["version"] == 2:
        changed = subprocess.check_output(["git", "show", "--name-only", "--format=", commit], cwd=root,
                                          text=True).split()
        if changed != [PREREG_RELATIVE]:
            raise CalibrationError(f"Preregistration version 2 must be committed alone; {commit} changes "
                                   f"{', '.join(changed)}")
        prereg_lineage(superseded_prereg(document, root, commit), document)
    return commit


def prereg_input_paths():
    return {
        "groundSha256": EVIDENCE / "ground-readings.csv",
        "treatedSha256": TREATED,
        "legacyBaselineSha256": EVIDENCE / "legacy-baseline.json",
        "legacyReleaseSha256": RELEASE,
    }


def prior_profiles_hash(receipt, commit, source_sha256):
    """profiles --check compares only with a receipt written under the same preregistration commit and
    VNL source."""
    prior = json_file(receipt) if receipt.exists() else {}
    if prior.get("preregistrationCommit") != commit or prior.get("sourceSha256") != source_sha256 \
            or not prior.get("profilesSha256"):
        raise CalibrationError(f"profiles --check: no prior run under this preregistration (commit {commit}, "
                               f"VNL source {source_sha256}); run profiles without --check first")
    return prior["profilesSha256"]


def verify_prereg_inputs(document):
    """Hash every preregistered input. The VNL input is selected through the registry by
    inputs.vnlGzipSha256; version 2 also pins the tiled raster and the source description."""
    from zone_profiles import verify_source, vnl_source

    inputs = document["inputs"]
    for key, path in prereg_input_paths().items():
        if sha256_file(path) != inputs[key]:
            raise CalibrationError(f"Preregistered input mismatch: {path.name}")
    try:
        source = verify_source(vnl_source(inputs["vnlGzipSha256"]))
    except ValueError as error:
        raise CalibrationError(f"Preregistered input mismatch: {error}") from error
    if document["version"] >= 2:
        if inputs["vnlSource"] != {"name": source["name"], "bytes": source["bytes"], "year": source["year"]}:
            raise CalibrationError("Preregistered inputs.vnlSource does not match the VNL registry")
        if not source["tiled"].exists() or sha256_file(source["tiled"]) != inputs["vnlDerivedSha256"]:
            raise CalibrationError(f"Preregistered input mismatch: {source['tiled'].name} (run prepare-raster "
                                   f"--source-sha256 {source['sha256']})")
    if require_committed(REGIONS) != inputs["regionsCommit"]:
        raise CalibrationError("Preregistered region commit mismatch")
    return inputs


def build_profiles(check=False):
    from zone_profiles import PROFILES, collect_profiles, prepare_tiled, vnl_source
    import numpy as np

    commit = require_committed_prereg()
    document = json_file(PREREG)
    inputs = verify_prereg_inputs(document)
    receipt = PROFILES.with_suffix(".json")
    expected_hash = prior_profiles_hash(receipt, commit, inputs["vnlGzipSha256"]) if check else None
    source = vnl_source(inputs["vnlGzipSha256"])
    proof = prepare_tiled(source["gz"], source["tiled"], source["sha256"])
    cells = {row["h3"] for row in read_csv(TREATED) if row["kept"] == "True"}
    expected = json_file(EVIDENCE / "feasibility.json")["stationCount"]
    if len(cells) != expected:
        raise CalibrationError(f"Profile count {len(cells)} disagrees with expected {expected}")
    digest = collect_profiles(source["tiled"], cells, document["profiles"]["annulusEdgesKm"],
                              document["model"]["fixed"], PROFILES)
    if expected_hash is not None and digest != expected_hash:
        raise CalibrationError("Regenerated profile hash changed")
    with np.load(PROFILES, allow_pickle=False) as profile:
        complete = int(profile["covered"].sum())
    write_json(receipt, {**proof, "preregistrationCommit": commit, "profilesSha256": digest, "stationCount": len(cells)})
    print(f"Profiles: {len(cells)} stations, {complete} with complete coverage, SHA-256 {digest}")


def prepare_raster(source_sha256, determinism=False):
    """Tile a registered VNL input. Reads no ground data and computes no candidate result, so it
    calls no preregistration guard: D-03b governs candidate runs, not input preparation."""
    from zone_profiles import prepare_tiled, require_free_space, tile_raster, verify_source, vnl_source

    record = verify_source(vnl_source(source_sha256))
    proof = prepare_tiled(record["gz"], record["tiled"], record["sha256"])
    if determinism:
        receipt = record["tiled"].with_suffix(".json")
        rerun = record["tiled"].with_suffix(".rerun.tif")
        require_free_space(record["tiled"].parent)
        try:
            rerun_sha = tile_raster(record["gz"], rerun)
        finally:
            rerun.unlink(missing_ok=True)
        proof = {**proof, "determinismCheck": {"rerunSha256": rerun_sha,
                                               "identical": rerun_sha == proof["derivedSha256"]}}
        receipt.write_text(json.dumps(proof, indent=2) + "\n")
        if not proof["determinismCheck"]["identical"]:
            raise CalibrationError(f"Tiling {record['name']} is not deterministic: "
                                   f"{proof['derivedSha256']} then {rerun_sha}")
    print(f"Tiled VNL {record['year']}: {record['tiled'].name} SHA-256 {proof['derivedSha256']}")
    return proof


AUDIT = EVIDENCE / "vnl-input-audit.json"
AUDIT_STRIP_ROWS = 1200
AFFINE_KEYS = ("a", "b", "c", "d", "e", "f")


def grid_identity(raster):
    """The grid facts the release field depends on, with the coarse grid at the production stride."""
    from zone_legacy_recipe import STRIDE, Grid

    coarse = Grid.from_raster(raster, STRIDE)
    transform = raster.transform
    return {
        "width": raster.width, "height": raster.height,
        "transform": {key: float(getattr(transform, key)) for key in AFFINE_KEYS},
        "crsEpsg": raster.crs.to_epsg() if raster.crs else None,
        "nodata": raster.nodata, "dtype": raster.dtypes[0],
        "coarseStride": STRIDE, "coarseRows": coarse.ch, "coarseCols": coarse.cw,
        "periodicLongitude": coarse.periodic,
    }


def flat_grid(grid):
    flat = {}
    for key, value in grid.items():
        if isinstance(value, dict):
            flat.update({f"{key}.{inner}": item for inner, item in value.items()})
        else:
            flat[key] = value
    return flat


def same_value(left, right):
    if isinstance(left, float) and isinstance(right, float) and math.isnan(left) and math.isnan(right):
        return True
    return left == right


def grid_differences(grids):
    """Names of grid fields that differ from the first grid, in field order."""
    reference = flat_grid(grids[0])
    differing = []
    for grid in grids[1:]:
        flat = flat_grid(grid)
        for key in [*reference, *(key for key in flat if key not in reference)]:
            if key not in differing and not same_value(reference.get(key), flat.get(key)):
                differing.append(key)
    return differing


def pixel_census(raster, strip_rows=AUDIT_STRIP_ROWS):
    """Exact pixel counts and float64 totals of max(v, 0) over finite pixels, in fixed strip order."""
    import numpy as np
    from rasterio.windows import Window

    counts = {"nonFinite": 0, "negative": 0, "zero": 0, "positive": 0}
    total = 0.0
    maximum = 0.0
    for row in range(0, raster.height, strip_rows):
        values = raster.read(1, window=Window(0, row, raster.width, min(strip_rows, raster.height - row)))
        finite = np.isfinite(values)
        non_finite = int(values.size - np.count_nonzero(finite))
        clean = np.where(finite, values, 0)
        del values, finite
        counts["nonFinite"] += non_finite
        counts["negative"] += int(np.count_nonzero(clean < 0))
        counts["zero"] += int(np.count_nonzero(clean == 0)) - non_finite
        counts["positive"] += int(np.count_nonzero(clean > 0))
        np.maximum(clean, 0, out=clean)
        total += float(np.sum(clean, dtype=np.float64))
        maximum = max(maximum, float(clean.max(initial=0)))
    return {**counts, "sumPositive": total, "maxPositive": maximum}


def input_audit(output=AUDIT):
    """Describe every registered VNL input with a matching tiled raster. Reads no ground data and
    computes no candidate result (D-03b)."""
    import rasterio
    import zone_profiles

    sources, skipped, grids = [], [], []
    for sha in sorted(zone_profiles.VNL_SOURCES, key=lambda key: zone_profiles.VNL_SOURCES[key]["year"]):
        record = zone_profiles.vnl_source(sha)
        receipt_path = record["tiled"].with_suffix(".json")
        if not record["tiled"].exists() or not receipt_path.exists():
            skipped.append({"year": record["year"], "name": record["name"], "reason": "tiled raster or receipt absent"})
            continue
        zone_profiles.verify_source(record)
        receipt = json_file(receipt_path)
        derived = sha256_file(record["tiled"])
        if receipt.get("sourceSha256") != sha or receipt.get("derivedSha256") != derived:
            raise CalibrationError(f"Tiled receipt for {record['name']} does not match the registry or the tiled file")
        with rasterio.Env(GDAL_CACHEMAX=128 * 1024**2), rasterio.open(record["tiled"]) as raster:
            grid = grid_identity(raster)
            census = pixel_census(raster)
        grids.append(grid)
        sources.append({
            "year": record["year"], "name": record["name"], "bytes": record["bytes"], "gzSha256": sha,
            "derivedSha256": derived, "determinismCheck": receipt.get("determinismCheck"), "grid": grid, **census,
        })
    if not sources:
        raise CalibrationError("No registered VNL input has a tiled raster to audit")
    differences = grid_differences(grids)
    audit = {
        "createdOn": date.today().isoformat(),
        "statement": "Input preparation only: no ground reading was read and no candidate or held-out metric was computed (D-03b).",
        "method": (f"Tiled rasters read in strips of {AUDIT_STRIP_ROWS} rows with a 128 MiB GDAL cache. nonFinite counts NaN "
                   "and infinite pixels; negative, zero and positive count finite pixels; sumPositive and maxPositive are "
                   "the float64 sum and maximum of max(v, 0) over finite pixels in fixed strip order. Coarse rows, columns "
                   "and periodic longitude come from zone_legacy_recipe.Grid at the production stride."),
        "sources": sources,
        "skipped": skipped,
        "gridIdentical": not differences if len(sources) > 1 else None,
        "gridDifferences": differences,
    }
    write_json(output, audit)
    return audit


def validate_prereg_stage():
    """Validate the working-copy preregistration, committed or not. Version 2 is also checked against
    version 1 read from git, so a draft shows its declared changes before the owner approves it."""
    document = json_file(PREREG)
    validate_prereg(document)
    if document["version"] == 2:
        lineage = prereg_lineage(superseded_prereg(document), document)
        print(f"Lineage against version 1 at {document['supersedes']['commit']}: {lineage['declarations']} declared "
              f"changes ({lineage['forced']} forced by the input switch, {lineage['ownerDecided']} owner-decided) "
              f"covering {lineage['changedPaths']} changed leaf paths; {lineage['undeclared']} undeclared")
    print(f"Preregistration version {document['version']} valid")
    return document


def request_candidate():
    commit = require_committed_prereg()
    document = json_file(PREREG)
    verify_prereg_inputs(document)
    from zone_validation import evaluate

    evaluate(commit, document)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=("natural", "feasibility", "baseline", "validate-prereg", "profiles",
                                          "candidate", "prepare-raster", "input-audit"))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--source-sha256", help="prepare-raster: gz SHA-256 of a registered VNL input")
    parser.add_argument("--determinism", action="store_true",
                        help="prepare-raster: convert twice and require identical SHA-256")
    args = parser.parse_args()
    if args.stage != "prepare-raster" and (args.source_sha256 or args.determinism):
        parser.error("--source-sha256 and --determinism apply only to prepare-raster")
    try:
        if args.stage == "prepare-raster":
            if not args.source_sha256:
                parser.error("prepare-raster requires --source-sha256")
            if args.check:
                parser.error("--check applies only to natural and profiles")
            prepare_raster(args.source_sha256, args.determinism)
        elif args.stage == "natural":
            natural(args.check)
        elif args.stage == "profiles":
            build_profiles(args.check)
        elif args.check:
            parser.error("--check applies only to natural and profiles")
        elif args.stage == "validate-prereg":
            validate_prereg_stage()
        elif args.stage == "candidate":
            request_candidate()
        elif args.stage == "input-audit":
            audit = input_audit()
            print(f"Audited {len(audit['sources'])} VNL inputs, grids identical: {audit['gridIdentical']}")
        else:
            {"feasibility": feasibility, "baseline": baseline}[args.stage]()
    except (OSError, ValueError) as error:
        parser.exit(3, f"{error}\n")


if __name__ == "__main__":
    main()
