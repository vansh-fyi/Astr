#!/usr/bin/env python3
"""Upload a versioned zone release to Cloudflare R2 and verify it against its manifest.

The release goes under its own key, releases/<id>/zones.bin, with its manifest
at releases/<id>/manifest.json. No other key is written (D-14).

A release id is single-use. An upload is not safe to repeat: replacing a stored
object changes its etag, and the Worker then answers every lookup for that
release with 503 release_mismatch. So the tool never replaces an object.

Refused locally, before any request:
    - a manifest that already records r2Etag;
    - the bundled rollback release, legacy-unversioned;
    - the id named by ACTIVE_RELEASE in cloudflare/wrangler.toml;
    - an id whose cloudflare/releases/<id>/release.json has a non-null etag.

Every write is conditional with If-None-Match '*': the single PUT of
zones.bin, the multipart completion and the manifest PUT. If R2 answers 412
because the key exists, the upload is refused (exit 2) and an unfinished
multipart upload is aborted. To check a release that is already stored, use
--verify-only, which only reads.

Before anything is sent, the local file's size and SHA-256 must equal the
manifest. After the upload, one HEAD checks the stored size and one streamed
GET checks the stored SHA-256, pinned to the HEAD's etag. Any difference exits
non-zero.

Environment (never printed):
    R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY
    R2_BUCKET (optional, default astr-zones)

Usage:
    python upload_to_r2.py --release-id zr-... --manifest docs/data/zones/releases/zr-....json \
        --file data/zones/releases/zr-.../zones.bin --confirm
    python upload_to_r2.py ... --verify-only --confirm
    python upload_to_r2.py ... --dry-run
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys

MIB = 1024 * 1024
DEFAULT_PART_MIB = 64
SECRET_NAMES = ("R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY", "CLOUDFLARE_API_TOKEN")
REPO_ROOT = Path(__file__).resolve().parents[1]
# The Worker's bundled rollback release. Its object must never be replaced.
ROLLBACK_RELEASE_ID = "legacy-unversioned"
ACTIVE_RELEASE_LINE = re.compile(r'^[ \t]*ACTIVE_RELEASE[ \t]*=[ \t]*"([^"\n]*)"', re.MULTILINE)


class UploadRefused(Exception):
    """The local file or manifest does not allow an upload."""


class UploadInterrupted(Exception):
    """The upload stopped part-way. Nothing was activated."""


class VerificationFailed(Exception):
    """The stored object does not match its manifest."""


def get_file_sha256(filepath: Path) -> str:
    """Calculate SHA-256 hash of a file."""
    sha256 = hashlib.sha256()
    with open(filepath, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            sha256.update(chunk)
    return sha256.hexdigest()


def get_file_md5(filepath: Path) -> str:
    """MD5 of a file, compared with the etag R2 returns for a single-part upload."""
    md5 = hashlib.md5(usedforsecurity=False)
    with open(filepath, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            md5.update(chunk)
    return md5.hexdigest()


def redact(text):
    """Replace any credential value that appears in text."""
    text = str(text)
    for name in SECRET_NAMES:
        value = os.environ.get(name)
        if value and len(value) >= 6:
            text = text.replace(value, f"<{name}>")
    return text


def release_keys(release_id):
    prefix = f"releases/{release_id}/"
    return prefix + "zones.bin", prefix + "manifest.json"


def plan_upload(byte_size, part_bytes=None, manifest_puts=1):
    """Class A operations the upload will spend, counted before anything is sent.

    A single PUT is one Class A. A multipart upload is one create, one per part
    and one complete. Each manifest PUT is one more.
    """
    if part_bytes:
        parts = -(-byte_size // part_bytes)
        binary = parts + 2
    else:
        parts = 0
        binary = 1
    return {"parts": parts, "binaryClassA": binary, "manifestClassA": manifest_puts,
            "classA": binary + manifest_puts, "classB": 2}


def check_local(release_id, manifest, file_path):
    """Refuse unless the manifest names this release and key and the local bytes match it."""
    binary_key, _ = release_keys(release_id)
    if manifest.get("releaseId") != release_id:
        raise UploadRefused("Manifest is for a different release")
    if manifest.get("r2Key") != binary_key:
        raise UploadRefused(f"Manifest key must be {binary_key}")
    path = Path(file_path)
    if not path.is_file():
        raise UploadRefused("Release file not found")
    if path.stat().st_size != manifest["byteSize"]:
        raise UploadRefused("Local file size differs from the manifest")
    if get_file_sha256(path) != manifest["sha256"]:
        raise UploadRefused("Local file SHA-256 differs from the manifest")
    return binary_key


def active_release(root):
    """ACTIVE_RELEASE from root/cloudflare/wrangler.toml, or None when the file or line is missing."""
    try:
        text = (Path(root) / "cloudflare" / "wrangler.toml").read_text(encoding="utf-8")
    except OSError:
        return None
    match = ACTIVE_RELEASE_LINE.search(text)
    return match.group(1) if match else None


def bundled_etag(root, release_id):
    """The etag in root/cloudflare/releases/<id>/release.json, or None when there is no bundle."""
    path = Path(root) / "cloudflare" / "releases" / release_id / "release.json"
    if not path.is_file():
        return None
    bundle = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(bundle, dict):
        raise UploadRefused(f"cloudflare/releases/{release_id}/release.json is not a release bundle")
    return bundle.get("etag")


def refuse_existing_release(release_id, manifest, *, root=REPO_ROOT):
    """Refuse, before anything is sent, a release that may already exist in R2 (D-14, CR-01).

    A release id is single-use: its object is never replaced. Refused, in order:
    a manifest that records r2Etag, the bundled rollback release, the id named by
    ACTIVE_RELEASE in wrangler.toml, and an id whose Worker bundle has an etag.
    """
    tail = "A release id is single-use; use --verify-only to check it."
    if manifest.get("r2Etag"):
        reason = f"Release {release_id} is already uploaded."
    elif release_id == ROLLBACK_RELEASE_ID:
        reason = f"{release_id} is the bundled rollback release."
    elif release_id == active_release(root):
        reason = f"{release_id} is the active release in wrangler.toml."
    elif bundled_etag(root, release_id) is not None:
        reason = f"{release_id} has a bundled etag in cloudflare/releases/{release_id}/release.json."
    else:
        return
    raise UploadRefused(redact(f"{reason} {tail}"))


def is_refused_write(error):
    """True when R2 refused a conditional write because the key already exists (HTTP 412)."""
    try:
        from botocore.exceptions import ClientError
    except ImportError:
        return False
    if not isinstance(error, ClientError):
        return False
    response = getattr(error, "response", None)
    if not isinstance(response, dict):
        return False
    details = response.get("Error")
    metadata = response.get("ResponseMetadata")
    code = details.get("Code") if isinstance(details, dict) else None
    status = metadata.get("HTTPStatusCode") if isinstance(metadata, dict) else None
    return code == "PreconditionFailed" or status == 412


def existing_object_refusal(key):
    return UploadRefused(redact(f"{key} already exists. An existing object is never replaced and a release id "
                                "is single-use; use --verify-only to read it."))


def r2_client(read_timeout=900):
    """S3 client for R2. Retries are off so every Class A and B operation is counted."""
    import boto3
    from botocore.config import Config

    try:
        account, key, secret = (os.environ[name] for name in SECRET_NAMES[:3])
    except KeyError as error:
        raise UploadRefused(f"Missing environment variable {error.args[0]}") from None
    return boto3.client(
        "s3", endpoint_url=f"https://{account}.r2.cloudflarestorage.com", region_name="auto",
        aws_access_key_id=key, aws_secret_access_key=secret,
        config=Config(
            signature_version="s3v4", s3={"addressing_style": "path"},
            retries={"total_max_attempts": 1}, connect_timeout=30, read_timeout=read_timeout,
            request_checksum_calculation="when_required", response_checksum_validation="when_required",
        ),
    )


def upload_release(s3, bucket, release_id, manifest, file_path, *, part_bytes=None, spend=lambda **_: None,
                   root=REPO_ROOT):
    """Upload the verified local file to releases/<id>/zones.bin.

    `spend(classA=1)` is called before each Class A operation so a caller can
    stop at its cap. Every write is conditional (If-None-Match '*'), so an
    existing object is refused with UploadRefused, never replaced. Any other
    error raises UploadInterrupted. An unfinished multipart upload is aborted.
    """
    key = check_local(release_id, manifest, file_path)
    refuse_existing_release(release_id, manifest, root=root)
    path = Path(file_path)
    metadata = {"sha256": manifest["sha256"], "release": release_id}
    upload_id = None
    try:
        if not part_bytes:
            spend(classA=1)
            with path.open("rb") as body:
                response = s3.put_object(Bucket=bucket, Key=key, Body=body, ContentLength=manifest["byteSize"],
                                         ContentType="application/octet-stream", Metadata=metadata,
                                         IfNoneMatch="*")
            return {"key": key, "etag": str(response.get("ETag", "")).strip('"'), "parts": 0}
        spend(classA=1)
        upload_id = s3.create_multipart_upload(Bucket=bucket, Key=key, ContentType="application/octet-stream",
                                               Metadata=metadata)["UploadId"]
        parts = []
        with path.open("rb") as stream:
            number = 1
            while True:
                chunk = stream.read(part_bytes)
                if not chunk:
                    break
                spend(classA=1)
                etag = s3.upload_part(Bucket=bucket, Key=key, UploadId=upload_id, PartNumber=number,
                                      Body=chunk)["ETag"]
                parts.append({"ETag": etag, "PartNumber": number})
                number += 1
        spend(classA=1)
        response = s3.complete_multipart_upload(Bucket=bucket, Key=key, UploadId=upload_id,
                                                MultipartUpload={"Parts": parts}, IfNoneMatch="*")
        return {"key": key, "etag": str(response.get("ETag", "")).strip('"'), "parts": len(parts)}
    except UploadRefused:
        raise
    except Exception as error:
        if upload_id is not None:
            try:
                s3.abort_multipart_upload(Bucket=bucket, Key=key, UploadId=upload_id)
            except Exception:
                pass
        if is_refused_write(error):
            raise existing_object_refusal(key) from None
        raise UploadInterrupted(f"Upload interrupted: {type(error).__name__}: {redact(error)}") from None


def verify_release(s3, bucket, manifest, *, spend=lambda **_: None):
    """One HEAD (size) and one etag-pinned streamed GET (SHA-256) against the manifest."""
    from zone_release_compare import verify_object

    spend(classB=2)
    try:
        return verify_object(s3, bucket, manifest["r2Key"], manifest["byteSize"], manifest["sha256"])
    except ValueError as error:
        raise VerificationFailed(str(error)) from None
    except Exception as error:
        raise VerificationFailed(f"{type(error).__name__}: {redact(error)}") from None


def put_manifest(s3, bucket, release_id, manifest_bytes, *, spend=lambda **_: None):
    """Store the manifest next to its release (one Class A, conditional: an existing manifest is refused)."""
    _, key = release_keys(release_id)
    spend(classA=1)
    try:
        s3.put_object(Bucket=bucket, Key=key, Body=manifest_bytes, ContentType="application/json", IfNoneMatch="*")
    except Exception as error:
        if is_refused_write(error):
            raise existing_object_refusal(key) from None
        raise UploadInterrupted(f"Manifest upload interrupted: {type(error).__name__}: {redact(error)}") from None
    return key


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--release-id", required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--file", type=Path, required=True)
    parser.add_argument("--verify-only", action="store_true", help="Only HEAD and GET the stored object")
    parser.add_argument("--part-mib", type=int, default=DEFAULT_PART_MIB,
                        help="Multipart part size in MiB; 0 sends one PUT")
    parser.add_argument("--bucket", default=os.environ.get("R2_BUCKET", "astr-zones"))
    parser.add_argument("--confirm", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    try:
        manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
        if not args.verify_only:
            refuse_existing_release(args.release_id, manifest)
        part_bytes = args.part_mib * MIB if args.part_mib else None
        plan = plan_upload(manifest["byteSize"], part_bytes)
        binary_key, manifest_key = release_keys(args.release_id)
        if args.verify_only:
            print(f"Planned: 0 Class A, 2 Class B (HEAD and GET {binary_key})")
        else:
            method = (f"create, {plan['parts']} parts of {args.part_mib} MiB and complete" if plan["parts"]
                      else "one PUT")
            print(f"Planned: {plan['classA']} Class A ({method}, plus 1 manifest PUT), 2 Class B (HEAD and GET)")
            print(f"Keys: {binary_key}, {manifest_key}")
        if args.dry_run:
            check_local(args.release_id, manifest, args.file)
            print("Dry run: local file matches the manifest. Nothing was sent.")
            return 0
        if not args.confirm:
            raise UploadRefused("Uploading requires --confirm")
        s3 = r2_client()
        if not args.verify_only:
            result = upload_release(s3, args.bucket, args.release_id, manifest, args.file, part_bytes=part_bytes)
            print(f"Uploaded {result['key']}")
        etag = verify_release(s3, args.bucket, manifest)
        print(f"Verified size and SHA-256; etag {etag}")
        if not args.verify_only:
            stored = {**manifest, "r2Etag": etag}
            put_manifest(s3, args.bucket, args.release_id, (json.dumps(stored, indent=2) + "\n").encode())
            print(f"Stored {manifest_key}")
    except (OSError, KeyError, ValueError, UploadRefused, UploadInterrupted, VerificationFailed) as error:
        print(redact(error), file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main())
