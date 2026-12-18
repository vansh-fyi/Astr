#!/usr/bin/env python3
"""Catalogue publication side (Phase 15, plan 04): rights guard, local fake bucket, rollback.

Everything here runs against a local directory that carries the fake-bucket marker. No network
request is made, no credential is read and nothing can reach a hosting bucket.

Rights guard. A release may be published only when every source it names is cleared by
`docs/data/catalogue-source-matrix.json`. The matrix is read here, independently of the manifest: the
manifest's own `cleared`, `fixture`, `dry_run` and `publishable` fields are claims to be checked,
never evidence. The one exception is the synthetic fixture registry (`catalogue_release.FIXTURE_SOURCES`):
a release whose sources are exactly that entry is a test fixture and can only ever land in the fake
bucket. A fixture stamp on any other source never bypasses the matrix. A release built under a dry-run
scratch directory is refused by location, whatever its stamps say. Any other release also needs the
pipeline's `reconciliation.json`, acknowledged and bound to this exact manifest.

Fake bucket. Publishing replaces the bucket's `pointer.json` (the authoritative statement of what
users get) only after the immutable release directory is staged, verified and placed. `status.json`
records the newest attempt and the newest success separately, so an interrupted or failed publication
leaves the last good release serving with a stale status. An `intent.json` written before the pointer
moves lets recovery decide, from the pointer alone, whether the attempt finished. Writers are serialised
by an advisory file lock that the operating system drops when the holder dies. Nothing deletes a release:
the active release and the previous known-good release always stay on disk.

Standard library only (POSIX file locking).
"""
from __future__ import annotations

import datetime
import json
import os
import shutil
import sys
from pathlib import Path

try:  # POSIX only; without it a writer cannot be serialised, so the bucket is refused
    import fcntl
except ImportError:  # pragma: no cover
    fcntl = None

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_release as release  # noqa: E402
import catalogue_release_pipeline as pipeline  # noqa: E402
from catalogue_release import ReleaseError, canonical_bytes, sha256_file, sha256_hex  # noqa: E402

POINTER_FILE = "pointer.json"
STATUS_FILE = "status.json"
INTENT_FILE = "intent.json"
LOCK_FILE = ".writer.lock"
SCRATCH_DIR_NAME = ".catalogue-scratch"  # gitignored home of dry-run output; nothing in it is ever published
DRY_RUN_MARKER = ".dry-run"  # written beside a dry run's release directory
STATUS_FORMAT = "astr-catalogue-bucket-status"
INTENT_FORMAT = "astr-catalogue-bucket-intent"

# The persisted seams of one publication, in order. A process that dies right after seam N leaves
# exactly the files that seam names; tests kill a real child process at each one.
PUBLISH_SEAMS = ("locked", "attempt_recorded", "staged", "staged_verified", "release_placed",
                 "pointer_replaced", "status_recorded", "intent_cleared")
ROLLBACK_SEAMS = ("locked", "attempt_recorded", "pointer_replaced", "status_recorded", "intent_cleared")


# ----------------------------------------------------------------------------- rights guard

def _problem(source, code, detail=None):
    found = {"source": source, "code": code}
    if detail is not None:
        found["detail"] = detail
    return found


def is_fixture_release(manifest, matrix):
    """True only for the synthetic fixture registry's own entry, and only while the matrix does not
    carry a source of that id (a real source can never borrow the fixture exemption)."""
    sources = manifest.get("sources")
    return (isinstance(sources, list) and sources == release.FIXTURE_SOURCES
            and release.FIXTURE_SOURCE_ID not in matrix)


def rights_problems(manifest, matrix=None):
    """Every reason the matrix refuses this manifest's sources, or [] when none does.

    A fixture release has no problems here: it is acceptable to the fake bucket and nowhere else.
    Every pack inherits the manifest's whole source list, so a source behind any pack is judged too.
    """
    rows = matrix if matrix is not None else pipeline.read_matrix(pipeline.MATRIX_PATH)
    sources = manifest.get("sources") if isinstance(manifest, dict) else None
    if not isinstance(sources, list) or not sources:
        return [_problem("", "no_sources")]
    if is_fixture_release(manifest, rows):
        return []
    problems, seen = [], set()
    for source in sources:
        if not isinstance(source, dict) or not isinstance(source.get("id"), str):
            problems.append(_problem("", "malformed_source"))
            continue
        name = source["id"]
        if name in seen:
            problems.append(_problem(name, "duplicate_source"))
        seen.add(name)
        row = rows.get(name)
        if row is None:
            problems.append(_problem(name, "source_unknown", "not a source in the rights matrix"))
            continue
        if not pipeline.release_cleared(row):
            problems.append(_problem(name, "matrix_uncleared", row["rights_status"]))
        if row["route"] not in pipeline.BUILDABLE_ROUTES:
            problems.append(_problem(name, "route_not_built", row["route"]))
        if row.get("licence_chain_unresolved"):
            problems.append(_problem(name, "licence_chain_unresolved"))
        if "not-established" in row["obligations"]:
            problems.append(_problem(name, "obligations_not_established"))
        if source.get("cleared") is not True:
            problems.append(_problem(name, "stamp_not_cleared"))
        if source.get("dry_run") is not False:
            problems.append(_problem(name, "stamp_dry_run"))
        if source.get("fixture") is not False:
            problems.append(_problem(name, "stamp_fixture"))
        if source.get("release") != row["release"]:
            problems.append(_problem(name, "release_mismatch", {"manifest": source.get("release"), "matrix": row["release"]}))
        if source.get("licence") != row["stated_licence"]:
            problems.append(_problem(name, "licence_mismatch"))
        if not row["attribution_text"].strip():
            problems.append(_problem(name, "attribution_missing"))
        elif source.get("attribution") != row["attribution_text"]:
            problems.append(_problem(name, "attribution_mismatch"))
    return problems


def require_rights(manifest, matrix=None):
    """Return "fixture" or "release", or raise ReleaseError whose reason is the first refusal code."""
    rows = matrix if matrix is not None else pipeline.read_matrix(pipeline.MATRIX_PATH)
    problems = rights_problems(manifest, rows)
    if problems:
        listed = ", ".join(f"{p['source'] or '-'}:{p['code']}" for p in problems)
        raise ReleaseError(problems[0]["code"], f"rights guard refused this release ({listed})")
    return "fixture" if is_fixture_release(manifest, rows) else "release"


def require_reconciliation(release_dir, manifest, reconciliation):
    """A non-fixture release needs the pipeline's acknowledged reconciliation for this exact manifest."""
    if reconciliation is None:
        raise ReleaseError("reconciliation_missing", "a source-built release is published with its reconciliation.json")
    try:
        report = json.loads(Path(reconciliation).read_bytes())
    except (OSError, ValueError) as error:
        raise ReleaseError("reconciliation_unreadable", str(reconciliation)) from error
    if not isinstance(report, dict) or report.get("format") != pipeline.RECONCILIATION_FORMAT:
        raise ReleaseError("reconciliation_unreadable", "not a reconciliation report")
    if report.get("acknowledged") is not True or report.get("problems"):
        raise ReleaseError("reconciliation_not_acknowledged", "the release did not reconcile with its declared coverage")
    if (report.get("release_id") != manifest["release_id"]
            or report.get("manifest_sha256") != sha256_file(Path(release_dir) / "manifest.json")):
        raise ReleaseError("reconciliation_mismatch", "the report is for a different release or manifest")


def refuse_scratch_location(release_dir, repo_root=None):
    """A release that lives under a dry-run scratch directory is never publishable, whatever it claims."""
    real = Path(os.path.realpath(release_dir))
    scratch = Path(os.path.realpath(Path(repo_root or release.ROOT) / SCRATCH_DIR_NAME))
    if real == scratch or scratch in real.parents:
        raise ReleaseError("dry_run_artifact", "the release sits under the dry-run scratch root")
    for folder in (real, *real.parents):
        if (folder / DRY_RUN_MARKER).exists():
            raise ReleaseError("dry_run_artifact", f"{folder} is marked as a dry-run output")


# ----------------------------------------------------------------------------- bucket files

def _now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _fsync_dir(path):
    try:
        handle = os.open(path, os.O_RDONLY)
    except OSError:
        return
    try:
        os.fsync(handle)
    except OSError:
        pass
    finally:
        os.close(handle)


def _durable_write(path, data):
    release._atomic_write(path, data)
    _fsync_dir(path.parent)


def _read_json(path, what):
    try:
        raw = path.read_bytes()
    except FileNotFoundError:
        return None
    try:
        return json.loads(raw)
    except ValueError as error:
        raise ReleaseError("state_unreadable", what) from error


def _entry(release_id, manifest_sha256):
    return {"release_id": release_id, "manifest_sha256": manifest_sha256}


def _pointer_entry(pointer):
    return _entry(pointer["release_id"], pointer["manifest_sha256"])


def pointer_document(entry):
    return {"format": release.POINTER_FORMAT, "schema_version": release.SCHEMA_VERSION,
            "release_id": entry["release_id"], "manifest_path": f"releases/{entry['release_id']}/manifest.json",
            "manifest_sha256": entry["manifest_sha256"]}


def _read_pointer(bucket):
    pointer = _read_json(bucket / POINTER_FILE, POINTER_FILE)
    if pointer is None:
        return None
    if (not isinstance(pointer, dict) or pointer.get("format") != release.POINTER_FORMAT
            or not isinstance(pointer.get("release_id"), str) or not release.RELEASE_ID_RE.fullmatch(pointer["release_id"])
            or not isinstance(pointer.get("manifest_sha256"), str) or not release.SHA256_RE.fullmatch(pointer["manifest_sha256"])):
        raise ReleaseError("pointer_unreadable", POINTER_FILE)
    return pointer


def _empty_status():
    return {"format": STATUS_FORMAT, "schema_version": 1, "active": None, "previous": None,
            "last_attempt": None, "last_success": None, "stale": False}


def _finish(status):
    """`stale`: the newest attempt did not succeed while an earlier one did, so users hold the last good release."""
    attempt = status["last_attempt"]
    status["stale"] = bool(attempt and attempt["outcome"] in ("failed", "interrupted") and status["last_success"])
    return status


def _read_status(bucket):
    status = _read_json(bucket / STATUS_FILE, STATUS_FILE)
    if status is None:
        return None
    if not isinstance(status, dict) or status.get("format") != STATUS_FORMAT or status.get("schema_version") != 1:
        raise ReleaseError("state_unreadable", STATUS_FILE)
    return status


def _read_intent(bucket):
    intent = _read_json(bucket / INTENT_FILE, INTENT_FILE)
    if intent is None:
        return None
    needed = ("attempt", "op", "release_id", "manifest_sha256", "at")
    if not isinstance(intent, dict) or intent.get("format") != INTENT_FORMAT or any(k not in intent for k in needed):
        raise ReleaseError("state_unreadable", INTENT_FILE)
    return intent


def _next_attempt(status):
    return max((status[k]["attempt"] for k in ("last_attempt", "last_success") if status.get(k)), default=0) + 1


def _reconcile(pointer, stored, intent):
    """Pure. The status that agrees with the authoritative pointer, given the writer's intent record.

    The pointer says what users get. The intent says which attempt was about to move it: if the pointer
    names the intent's release the attempt finished (whatever the status recorded), otherwise it died
    before the pointer moved. A pointer nothing explains is adopted, never trusted away.
    """
    status = json.loads(json.dumps(stored)) if stored else _empty_status()
    if intent is not None:
        entry = _entry(intent["release_id"], intent["manifest_sha256"])
        base = {"attempt": intent["attempt"], "op": intent["op"], "release_id": intent["release_id"], "at": intent["at"]}
        if pointer is not None and _pointer_entry(pointer) == entry:
            status["active"], status["previous"] = entry, intent.get("from")
            status["last_attempt"] = {**base, "outcome": "succeeded", "reason": None}
            status["last_success"] = {**base, "manifest_sha256": intent["manifest_sha256"]}
        else:
            status["last_attempt"] = {**base, "outcome": "interrupted", "reason": "killed_before_pointer_replace"}
    if pointer is None:
        status["active"] = None
    elif status.get("active") != _pointer_entry(pointer):
        was = status.get("active")
        status["active"] = _pointer_entry(pointer)
        status["previous"] = was if was and was != status["active"] else status.get("previous")
        if (status.get("last_success") or {}).get("release_id") != pointer["release_id"]:
            status["last_success"] = {"attempt": (status.get("last_success") or {}).get("attempt", 0), "op": "adopted",
                                      "release_id": pointer["release_id"], "manifest_sha256": pointer["manifest_sha256"],
                                      "at": None}
    if status.get("previous") == status.get("active"):
        status["previous"] = None
    _finish(status)
    return status, status != stored


def _marker_required(bucket):
    if not (bucket / release.FAKE_BUCKET_MARKER).is_file():
        raise ReleaseError("not_a_fake_bucket", str(bucket))


class _WriterLock:
    """One writer at a time. An advisory lock the kernel drops when its holder is killed, so a dead writer
    never leaves the bucket locked."""

    def __init__(self, bucket):
        self.path = Path(bucket) / LOCK_FILE
        self.handle = None

    def __enter__(self):
        if fcntl is None:  # pragma: no cover
            raise ReleaseError("locking_unsupported", "this platform has no file locking")
        self.handle = open(self.path, "a+b")
        try:
            fcntl.flock(self.handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            self.handle.close()
            raise ReleaseError("writer_busy", "another writer holds this bucket") from error
        return self

    def __exit__(self, *_):
        fcntl.flock(self.handle, fcntl.LOCK_UN)
        self.handle.close()


def _seam(on_seam, name):
    if on_seam is not None:
        on_seam(name)


def _recover_locked(bucket):
    """Clear dead staging, then make `status.json` agree with the pointer. Returns the status."""
    releases = bucket / "releases"
    if releases.is_dir():
        for partial in releases.glob(".*.partial"):
            shutil.rmtree(partial, ignore_errors=True)
    pointer, stored, intent = _read_pointer(bucket), _read_status(bucket), _read_intent(bucket)
    status, changed = _reconcile(pointer, stored, intent)
    if changed or stored is None:
        _durable_write(bucket / STATUS_FILE, canonical_bytes(status))
    if intent is not None:
        (bucket / INTENT_FILE).unlink()
    return status


def _verified_entry(bucket, entry):
    """Raise ReleaseError unless the bucket holds this exact release, whole and verified."""
    target = bucket / "releases" / entry["release_id"]
    manifest = release.verify_release(target)
    if sha256_file(target / "manifest.json") != entry["manifest_sha256"]:
        raise ReleaseError("manifest_changed", entry["release_id"])
    return manifest


def _run_attempt(bucket, status, *, op, incoming, prepare, on_seam, cleanup=None):
    """The one transaction behind publish and rollback: record intent, prepare, move the pointer, record the outcome."""
    attempt, now = _next_attempt(status), _now()
    intent = {"format": INTENT_FORMAT, "schema_version": 1, "attempt": attempt, "op": op, "from": status["active"],
              "release_id": incoming["release_id"], "manifest_sha256": incoming["manifest_sha256"], "at": now}
    _durable_write(bucket / INTENT_FILE, canonical_bytes(intent))
    started = json.loads(json.dumps(status))
    started["last_attempt"] = {"attempt": attempt, "op": op, "release_id": incoming["release_id"],
                               "outcome": "started", "reason": None, "at": now}
    _durable_write(bucket / STATUS_FILE, canonical_bytes(_finish(started)))
    _seam(on_seam, "attempt_recorded")
    replaced = False
    try:
        prepare()
        _durable_write(bucket / POINTER_FILE, canonical_bytes(pointer_document(incoming)))
        replaced = True
    except Exception as error:
        if replaced:
            raise
        if cleanup is not None:
            cleanup()
        failed = json.loads(json.dumps(status))
        failed["last_attempt"] = {"attempt": attempt, "op": op, "release_id": incoming["release_id"], "outcome": "failed",
                                  "reason": getattr(error, "reason", None) or type(error).__name__, "at": now}
        _durable_write(bucket / STATUS_FILE, canonical_bytes(_finish(failed)))
        (bucket / INTENT_FILE).unlink(missing_ok=True)
        raise
    _seam(on_seam, "pointer_replaced")
    final, _ = _reconcile(_read_pointer(bucket), started, intent)
    _durable_write(bucket / STATUS_FILE, canonical_bytes(final))
    _seam(on_seam, "status_recorded")
    (bucket / INTENT_FILE).unlink()
    _fsync_dir(bucket)
    _seam(on_seam, "intent_cleared")


# ----------------------------------------------------------------------------- publish, roll back, inspect

def publish_local(release_dir, bucket_dir, create=False, *, reconciliation=None, matrix=None, on_seam=None):
    """Publish a verified, rights-cleared release into a fake bucket and switch the pointer last.

    Nothing is written to the bucket until the release verifies, the scratch-location check and the
    rights guard pass, and (for a source-built release) its reconciliation is acknowledged. Returns the pointer.
    """
    release_dir, bucket = Path(release_dir), Path(bucket_dir)
    manifest = release.verify_release(release_dir)
    refuse_scratch_location(release_dir)
    rows = pipeline.read_matrix(matrix or pipeline.MATRIX_PATH)
    if require_rights(manifest, rows) == "release":
        require_reconciliation(release_dir, manifest, reconciliation)
    marker = bucket / release.FAKE_BUCKET_MARKER
    if create and not bucket.exists():
        bucket.mkdir(parents=True)
        marker.write_text("local fake bucket for tests; never a hosting target\n", encoding="utf-8")
    _marker_required(bucket)
    incoming = _entry(manifest["release_id"], sha256_file(release_dir / "manifest.json"))
    releases = bucket / "releases"
    target, staging = releases / incoming["release_id"], releases / f".{incoming['release_id']}.partial"
    with _WriterLock(bucket):
        _seam(on_seam, "locked")
        status = _recover_locked(bucket)
        reuse = False
        if target.exists():
            held = incoming["release_id"] in {(status.get(k) or {}).get("release_id") for k in ("active", "previous")}
            try:
                _verified_entry(bucket, incoming)
                reuse = not held  # an identical, unreferenced leftover of an interrupted publication
            except ReleaseError:
                reuse = False
            if not reuse:
                raise ReleaseError("release_exists", incoming["release_id"])

        def prepare():
            releases.mkdir(parents=True, exist_ok=True)
            if not reuse:
                if staging.exists():
                    shutil.rmtree(staging)
                shutil.copytree(release_dir, staging)
                _seam(on_seam, "staged")
                release.verify_release(staging)
                if sha256_file(staging / "manifest.json") != incoming["manifest_sha256"]:
                    raise ReleaseError("staged_manifest_changed", incoming["release_id"])
                _seam(on_seam, "staged_verified")
                os.replace(staging, target)
                _fsync_dir(releases)
            _seam(on_seam, "release_placed")

        _run_attempt(bucket, status, op="publish", incoming=incoming, prepare=prepare, on_seam=on_seam,
                     cleanup=lambda: shutil.rmtree(staging, ignore_errors=True))
        return pointer_document(incoming)


def rollback_local(bucket_dir, *, on_seam=None):
    """Switch the pointer back to the previous known-good release, which must still verify whole.

    The release switched away from becomes the new previous one, so a rollback can itself be undone.
    Refuses without writing when there is no previous release or it no longer verifies.
    """
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    with _WriterLock(bucket):
        _seam(on_seam, "locked")
        status = _recover_locked(bucket)
        target = status.get("previous")
        if not target:
            raise ReleaseError("no_rollback_target", "the bucket has no previous known-good release")
        try:
            _verified_entry(bucket, target)
        except (ReleaseError, OSError, ValueError) as error:
            raise ReleaseError("rollback_target_unverified", target["release_id"]) from error
        _run_attempt(bucket, status, op="rollback", incoming=dict(target), prepare=lambda: None, on_seam=on_seam)
        return pointer_document(target)


def record_failed_build(bucket_dir, release_id, reason):
    """Record that building or fetching `release_id` failed upstream. The pointer is not touched, so users
    keep the last good release and the status turns stale."""
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    if not release.RELEASE_ID_RE.fullmatch(release_id) or not isinstance(reason, str) or not reason:
        raise ReleaseError("bad_failure_record", release_id)
    with _WriterLock(bucket):
        status = _recover_locked(bucket)
        status["last_attempt"] = {"attempt": _next_attempt(status), "op": "build", "release_id": release_id,
                                  "outcome": "failed", "reason": reason, "at": _now()}
        _durable_write(bucket / STATUS_FILE, canonical_bytes(_finish(status)))
        return status


def recover_local(bucket_dir):
    """Run recovery on its own: take the writer lock, clear dead staging and settle the status."""
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    with _WriterLock(bucket):
        return _recover_locked(bucket)


def bucket_state(bucket_dir):
    """Read-only view. The pointer is authoritative; `status` is the status as recovery would settle it,
    `needs_recovery` says whether the stored files disagree, and `active_verified` re-hashes the served release."""
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    pointer, stored, intent = _read_pointer(bucket), _read_status(bucket), _read_intent(bucket)
    status, changed = _reconcile(pointer, stored, intent)
    verified = False
    if pointer is not None:
        try:
            _verified_entry(bucket, _pointer_entry(pointer))
            verified = True
        except (ReleaseError, OSError, ValueError):
            verified = False
    return {"pointer": pointer, "status": status, "needs_recovery": changed or intent is not None,
            "active_verified": verified}
