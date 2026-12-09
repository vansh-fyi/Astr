#!/usr/bin/env python3
"""Prepare or run a capped R2 range billing measurement."""

import argparse
import json
import os
from datetime import datetime, timezone
from pathlib import Path
import re
import sys
from tempfile import NamedTemporaryFile

KEY = "zones.db"
MAX_READS = 50
HEADER_BYTES = 16
BLOCK_BYTES = 1024 * 20
# The final legacy block is partial. Only use complete blocks.
FULL_BLOCKS = 37_528_537 // 1024


def utc_now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def make_r2_client():
    account = os.environ.get("R2_ACCOUNT_ID", "")
    access = os.environ.get("R2_ACCESS_KEY_ID")
    secret = os.environ.get("R2_SECRET_ACCESS_KEY")
    if not re.fullmatch(r"[0-9a-fA-F]{32}", account) or not access or not secret:
        raise ValueError("Set R2_ACCOUNT_ID, R2_ACCESS_KEY_ID and R2_SECRET_ACCESS_KEY.")

    import boto3
    from botocore.config import Config

    return boto3.client(
        "s3",
        endpoint_url=f"https://{account}.r2.cloudflarestorage.com",
        aws_access_key_id=access,
        aws_secret_access_key=secret,
        config=Config(
            signature_version="s3v4",
            s3={"addressing_style": "path"},
            retries={"total_max_attempts": 1},
            connect_timeout=10,
            read_timeout=30,
        ),
    )


def run_measurement(reads, make_client):
    started = utc_now()
    count = byte_count = 0
    try:
        client = make_client()
        bucket = os.environ.get("R2_BUCKET", "astr-zones")
        for index in range(reads):
            block = index * (FULL_BLOCKS - 1) // max(reads - 1, 1)
            first = HEADER_BYTES + block * BLOCK_BYTES
            count += 1
            result = client.get_object(
                Bucket=bucket, Key=KEY, Range=f"bytes={first}-{first + BLOCK_BYTES - 1}"
            )
            body = result["Body"]
            try:
                received = len(body.read(BLOCK_BYTES + 1))
            finally:
                body.close()
            byte_count += received
            if received != BLOCK_BYTES:
                raise ValueError("Unexpected range length")
    except Exception as error:
        print(f"Measurement stopped after {count} attempted reads ({type(error).__name__}).", file=sys.stderr)
        status = "failed"
    else:
        status = "complete"
    print(json.dumps({
        "status": status,
        "startedAt": started,
        "endedAt": utc_now(),
        "reads": count,
        "bytesReceived": byte_count,
    }))
    return 0 if status == "complete" else 1


def record_measurement(path, before, after, receipt):
    if receipt.get("status") != "complete":
        raise ValueError("A completed run receipt is required.")
    reads = receipt.get("reads")
    if type(reads) is not int or not 1 <= reads <= MAX_READS or receipt.get("bytesReceived") != reads * BLOCK_BYTES:
        raise ValueError("Receipt counts do not describe a completed capped run.")
    start = datetime.fromisoformat(receipt["startedAt"])
    end = datetime.fromisoformat(receipt["endedAt"])
    if start.tzinfo is None or end.tzinfo is None or start > end or before < 0 or after < before:
        raise ValueError("Invalid measurement window or dashboard counts.")
    budget = json.loads(path.read_text(encoding="utf-8"))
    budget["rangeBilling"] = {
        "status": "measured",
        "reads": reads,
        "classBBefore": before,
        "classBAfter": after,
        "classBDelta": after - before,
        "billedAsOnePerRead": after - before == reads,
        "window": {"startedAt": start.isoformat(), "endedAt": end.isoformat()},
        "measuredOn": end.date().isoformat(),
    }
    with NamedTemporaryFile(mode="w", dir=path.parent, encoding="utf-8", delete=False) as out:
        tmp = Path(out.name)
        json.dump(budget, out, indent=2)
        out.write("\n")
    try:
        tmp.replace(path)
    finally:
        tmp.unlink(missing_ok=True)


def main(argv=None, *, make_client=make_r2_client):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reads", type=int, default=MAX_READS)
    parser.add_argument("--key", choices=[KEY], default=KEY)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--confirm", action="store_true")
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--record", type=Path)
    parser.add_argument("--class-b-before", type=int)
    parser.add_argument("--class-b-after", type=int)
    parser.add_argument("--receipt", type=Path, help="JSON output from the completed run")
    args = parser.parse_args(argv)
    if not 1 <= args.reads <= MAX_READS:
        parser.error(f"--reads must be between 1 and {MAX_READS}")
    if args.record is not None:
        if args.class_b_before is None or args.class_b_after is None or args.receipt is None:
            parser.error("--record requires both Class B counts and --receipt")
        try:
            receipt = json.loads(args.receipt.read_text(encoding="utf-8"))
            record_measurement(args.record, args.class_b_before, args.class_b_after, receipt)
        except (OSError, ValueError, TypeError, KeyError, AttributeError) as error:
            parser.error(f"Invalid measurement record ({type(error).__name__})")
        return 0
    if args.class_b_before is not None or args.class_b_after is not None or args.receipt is not None:
        parser.error("Dashboard counts and receipts require --record")
    if not args.confirm:
        print(f"Dry run: {args.reads} planned reads, {BLOCK_BYTES} bytes each. Budget: at most {MAX_READS} attempts.")
        return 0
    return run_measurement(args.reads, make_client)


if __name__ == "__main__":
    sys.exit(main())
