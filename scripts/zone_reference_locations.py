#!/usr/bin/env python3
"""Reference-site evidence for the local legacy zone dataset and VNL raster."""

import argparse
from datetime import date
import json
import math
from pathlib import Path

import h3
import numpy as np
import rasterio

import astr_zone
from validate_zones_db import TEST_LOCATIONS
from zone_release_format import open_records, sha256_file

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "docs/data/zones"
RELEASE = ROOT / "data/zones/zones.db"
RELEASE_SHA = "09cb4d9920c65fc70eebfa098223809e9b7dd451aecc01965d6aef54f7b83f08"
LANDMARKS = (
    ('New York City Hall', 40.7127, -74.0059, 'https://en.wikipedia.org/wiki/New_York_City_Hall'),
    ('Trafalgar Square', 51.50806, -0.12806, 'https://en.wikipedia.org/wiki/Trafalgar_Square'),
    ('Tokyo Station', 35.68083, 139.76694, 'https://en.wikipedia.org/wiki/Tokyo_Station'),
    ('Sydney Town Hall', -33.873235, 151.206323, 'https://en.wikipedia.org/wiki/Sydney_Town_Hall'),
    ('Hôtel de Ville, Paris', 48.8564, 2.3525, 'https://en.wikipedia.org/wiki/H%C3%B4tel_de_Ville,_Paris'),
    ('Alexanderplatz', 52.5217, 13.4136, 'https://en.wikipedia.org/wiki/Alexanderplatz'),
    ('Chhatrapati Shivaji Maharaj Terminus', 18.93985, 72.83544, 'https://en.wikipedia.org/wiki/Chhatrapati_Shivaji_Maharaj_Terminus'),
    ('Praça da Sé', -23.55028, -46.63389, 'https://en.wikipedia.org/wiki/Pra%C3%A7a_da_S%C3%A9'),
    ('Tahrir Square', 30.04444, 31.23583, 'https://en.wikipedia.org/wiki/Tahrir_Square'),
    ('Cape Town City Hall', -33.92528, 18.42389, 'https://en.wikipedia.org/wiki/Cape_Town_City_Hall'),
    ('Furnace Creek Visitor Center', 36.461666666666666, -116.86666666666666, 'https://home.nps.gov/deva/planyourvisit/directions.htm'),
    ('Paranal Observatory', -24.666666666666668, -70.41666666666667, 'https://www.eso.org/sci/facilities/paranal/astroclimate/site.html'),
    ('Teide Observatory', 28.3011111, -16.510555555556, 'https://www.iac.es/en/observatorios-de-canarias/teide-observatory'),
    ('Mauna Kea summit', 19.82, -155.47, 'https://www.usgs.gov/mauna-kea'),
    ('Sesriem', -24.51861, 15.1, 'https://en.wikipedia.org/wiki/Sesriem'),
    ('McMurdo Station', -77.84816666666667, 166.6685, 'https://www.nsf.gov/od/opp/ail/mcmurdo-station'),
    ('Nuuk Cathedral', 64.17972, -51.74417, 'https://en.wikipedia.org/wiki/Nuuk_Cathedral'),
    ('Aguenar Airport', 22.81111, 5.45083, 'https://en.wikipedia.org/wiki/Aguenar_%E2%80%93_Hadj_Bey_Akhamok_Airport'),
    ('Dalanzadgad Airport', 43.60888888888889, 104.36749999999999, 'https://ais.mn/files/aip/eAIP/2025-06-26/html/eAIP/ZM-AD-2.ZMDZ-en-MN.html'),
    ('Uluru–Kata Tjuta National Park, UNESCO reference point', -25.333333333333332, 131.0, 'https://whc.unesco.org/en/list/447/maps/'),
    ('Reykjavík City Hall', 64.146353, -21.942473, 'https://dcp-production-container.library.cornell.edu/catalog/ss%3A18860233'),
    ('Raffles Place', 1.2841256104366, 103.851461712342, 'https://github.com/sevilbasarir/Singapore_postal_codes/blob/main/mrt_stations.json'),
    ('Wellington railway station', -41.27861, 174.78083, 'https://en.wikipedia.org/wiki/Wellington_railway_station'),
    ('Anchorage Depot', 61.22167, -149.89056, 'https://en.wikipedia.org/wiki/Anchorage_Depot'),
    ('Ushuaia International Airport', -54.843333333333334, -68.2955, 'https://repositorio.smn.gob.ar/bitstream/handle/20.500.12160/1698/Nota%20t%C3%A9cnica%20SMN%202021-106.pdf#page=61'),
)

CONTROLS = ("Reykjavik", "Singapore", "Ushuaia", "Antarctica McMurdo", "Anchorage")


def cell(lat, lon):
    if -90 <= lat <= 90 and -180 <= lon <= 180:
        return h3.latlng_to_cell(lat, lon, 8)
    return None


def stored(records, index):
    if index is None:
        return {"h3": None, "status": "invalid-coordinate"}
    key = np.uint64(int(index, 16))
    keys = records["h3"]
    i = int(np.searchsorted(keys, key))
    if i == len(keys) or keys[i] != key:
        return {"h3": index, "status": "absent"}
    return {"h3": index, "status": "stored", "zone": int(records[i]["zone"]),
            "radiance": float(records[i]["radiance"])}


def raster_window(raster, lat, lon):
    if not (raster.bounds.bottom <= lat < raster.bounds.top and raster.bounds.left <= lon < raster.bounds.right):
        return None
    row, col = raster.index(lon, lat)
    extent = rasterio.windows.Window(col - 3, row - 3, 7, 7)
    values = raster.read(1, window=extent, masked=True).compressed()
    values = values[np.isfinite(values)]
    centre = raster.read(1, window=rasterio.windows.Window(col, row, 1, 1), masked=True)[0, 0]
    if not len(values):
        return None
    return {"min": float(values.min()), "median": float(np.median(values)), "max": float(values.max()),
            "centre": None if np.ma.is_masked(centre) or not np.isfinite(centre) else float(centre),
            "validPixels": len(values)}


def build_locations(records, raster):
    sites = list(zip(TEST_LOCATIONS, LANDMARKS, strict=True))
    sample_coords = {(row[1], row[2]) for row, _ in sites} | {(point[1], point[2]) for _, point in sites}
    windows = {coord: raster_window(raster, *coord) for coord in sorted(sample_coords, reverse=True)}
    rows = []
    for (name, old_lat, old_lon, expected), (landmark, lat, lon, url) in sites:
        index = cell(lat, lon)
        rows.append({
            "name": name, "landmark": landmark, "lat": lat, "lon": lon,
            "coordinateSource": {"url": url, "retrievedOn": "2026-12-09"},
            "previousTestCoordinate": {"lat": old_lat, "lon": old_lon, "historicalExpectedZone": expected},
            "h3": index, "stored": stored(records, index),
            "ring1": [stored(records, neighbour) for neighbour in sorted(h3.grid_ring(index, 1))],
            "rasterWindow": windows[(lat, lon)],
            "previousRasterWindow": windows[(old_lat, old_lon)],
            "insideVnlCoverage": -65 <= lat <= 75 and windows[(lat, lon)] is not None,
        })
    return rows


def distance_km(lat, lon, old_lat, old_lon):
    a, b = map(math.radians, (lat, old_lat))
    delta = math.sin((a - b) / 2)**2 + math.cos(a) * math.cos(b) * math.sin(math.radians(lon - old_lon) / 2)**2
    return 12742 * math.asin(math.sqrt(min(1, delta)))


def alternatives(lat, lon, records):
    return {name: stored(records, cell(a, b)) for name, a, b in (
        ("swapped", lon, lat), ("latitudeSignFlip", -lat, lon), ("longitudeSignFlip", lat, -lon),
    )}


def investigation(rows, records):
    entries = []
    for prefix in CONTROLS:
        row = next(row for row in rows if row["name"].startswith(prefix))
        old = row["previousTestCoordinate"]
        old_record = stored(records, cell(old["lat"], old["lon"]))
        current = row["stored"]
        expected = old["historicalExpectedZone"]
        changed = row["h3"] != old_record["h3"]
        if not row["insideVnlCoverage"]:
            cause, tag, edition = "missing coverage", "no data", None
        elif changed and old_record.get("zone") != expected and current.get("zone") == expected:
            cause, tag, edition = "coordinate placement", "coordinate placement", "Use the cited landmark in the recheck."
        else:
            cause, tag, edition = "unresolved", "cause unconfirmed", None
        evidence = {"historicalExpectedZone": expected, "previousStoredZone": old_record.get("zone"),
                    "landmarkStoredZone": current.get("zone"), "changedCell": changed,
                    "insideVnlCoverage": row["insideVnlCoverage"]}
        def compare_raster(record, window):
            if record["status"] != "stored" or window is None:
                return None
            radiance = record["radiance"]
            ratio = astr_zone.legacy_ratio_from_radiance(radiance)
            return {
                "storedRadiance": radiance, "legacyZone": record["zone"],
                "ladderZoneAtLegacyRatio": astr_zone.zone_from_ratio(ratio),
                "storedMinusWindowMax": radiance - window["max"],
                "storedMinusWindowMedian": radiance - window["median"],
            }

        old_ring = [stored(records, neighbour) for neighbour in sorted(h3.grid_ring(old_record["h3"], 1))]
        entries.append({
            "city": prefix,
            "steps": [
                {"step": 1, "previousCell": old_record, "landmarkCell": current, "ring1": row["ring1"], "previousRing1": old_ring,
                 "distanceKm": distance_km(row["lat"], row["lon"], old["lat"], old["lon"]),
                 "alternatives": alternatives(old["lat"], old["lon"], records),
                 "finding": "The documented landmark changes the evaluated H3 cell." if changed else "Both coordinates resolve to the same H3 cell."},
                {"step": 2, "previousWindow": row["previousRasterWindow"], "landmarkWindow": row["rasterWindow"],
                 "previousComparison": compare_raster(old_record, row["previousRasterWindow"]),
                 "landmarkComparison": compare_raster(current, row["rasterWindow"]),
                 "finding": "A 7-by-7 window alone cannot isolate the legacy MAX footprint and scatter contribution."},
                {"step": 3, "summary": cause},
            ],
            "conclusion": {"cause": cause, "evidence": evidence, "failureTag": tag, "fixableInRebuild": edition is not None,
                           "fix": edition, "viirsArtifact": None,
                           "uncertainty": "The historical expectation is atlas-derived. Ground data and source-date-specific radiance are needed to establish accuracy or attribute a residual to VIIRS."},
        })
    return entries


def check_locations(path):
    rows = json.loads(path.read_text())["rows"]
    if len(rows) != len(TEST_LOCATIONS) or any(
        row["name"] != reference[0] or row["h3"] != cell(row["lat"], row["lon"])
        or not row["coordinateSource"]["url"] or len(row["ring1"]) != 6
        for row, reference in zip(rows, TEST_LOCATIONS, strict=True)
    ):
        raise ValueError("Reference fixture has inconsistent places or H3 indices")
    print(f"Verified {len(rows)} reference locations")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("locations", "investigate"))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--vnl-sha256", required=True,
                        help="SHA-256 of the compressed VNL input, selected through the zone_profiles registry")
    args = parser.parse_args()
    location_path = EVIDENCE / "reference-locations.json"
    if args.check:
        check_locations(location_path)
        return
    from zone_profiles import verify_source, vnl_source

    try:
        source = verify_source(vnl_source(args.vnl_sha256))
    except (ValueError, OSError) as error:
        parser.exit(3, f"VNL input is unregistered or fails its registry record: {error}\n")
    if sha256_file(RELEASE) != RELEASE_SHA:
        parser.exit(3, "Pinned legacy release hash mismatch\n")
    provenance = {"releaseSha256": RELEASE_SHA, "vnlSha256": source["sha256"]}
    records = open_records(RELEASE)
    if args.command == "locations":
        with rasterio.open(f"/vsigzip/{source['gz']}") as raster:
            rows = build_locations(records, raster)
        document = {"rows": rows, "notes": "Cited public landmarks were selected before querying zone or raster values."}
        target = location_path
    else:
        rows = json.loads(location_path.read_text())["rows"]
        document = {
            "entries": investigation(rows, records),
            "tags": {"cause unconfirmed": "Measurements do not isolate a physical or processing cause."},
            "notes": "Historical expected zones came from Lorenz atlas values classified using the old thresholds.",
        }
        target = EVIDENCE / "failure-investigation.json"
    target.write_text(json.dumps({"provenance": {**provenance, "createdOn": date.today().isoformat()},
                                  **document}, indent=2, ensure_ascii=False) + "\n")
    print(target)


if __name__ == "__main__":
    main()
