#!/usr/bin/env python3
"""Acquire the licence-checked Globe at Night calibration inputs."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import time

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "data/zones/ground/raw"
SOURCE = "globe-at-night-sqm"
SOURCE_PAGE = "https://globeatnight.org/maps-data/"
LICENCE_REGISTER = {
    SOURCE: {
        "name": "CC BY 4.0",
        "url": "https://creativecommons.org/licenses/by/4.0/",
        "source": SOURCE_PAGE,
        "quote": "Globe at Night data is made available under a Creative Commons Attribution 4.0 International License.",
        "checkedOn": "2026-12-09",
    },
}
FILES = {
    2023: "https://globeatnight.org/documents/661/GaN2023.csv",
    2024: "https://globeatnight.org/documents/926/GaN2024.csv",
    2025: "https://globeatnight.org/documents/1190/GaN2025.csv",
}
MAX_REQUESTS = 50


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def acquire(source, raw=RAW):
    if source not in LICENCE_REGISTER:
        raise ValueError(f"No verified licence for {source}")
    if len(FILES) * 3 > MAX_REQUESTS:
        raise ValueError("Acquisition exceeds request cap")
    raw.mkdir(parents=True, exist_ok=True)
    metadata = []
    with TemporaryDirectory(dir=raw) as scratch:
        staging = Path(scratch)
        for year, url in FILES.items():
            path = staging / f"GaN{year}.csv"
            subprocess.run(
                ["curl", "--fail", "--silent", "--show-error", "--location", "--max-redirs", "2", "--proto-redir", "=https",
                 "--max-time", "120", "--max-filesize", "15000000", "--output", str(path), url],
                check=True,
            )
            metadata.append({
                "name": path.name, "url": url, "year": year, "bytes": path.stat().st_size,
                "sha256": file_hash(path), "retrievedAt": datetime.now(timezone.utc).isoformat(),
            })
            time.sleep(1)
        for entry in metadata:
            name = entry["name"]
            (staging / name).replace(raw / name)
        manifest = staging / "acquisition.json"
        manifest.write_text(json.dumps({"source": source, "files": metadata}, indent=2) + "\n")
        manifest.replace(raw / "acquisition.json")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", default=SOURCE)
    args = parser.parse_args()
    try:
        acquire(args.source)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
