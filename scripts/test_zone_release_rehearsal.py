"""Tests for the release upload and the capped activation rehearsal (plan 14-17, D-14 and D-15).

Every production dependency is a fake: the R2 client, the HTTP session (a Worker
emulation answering from the local fixture releases) and the subprocess runner
(wrangler, vitest, flutter). Each injected failure must leave the live pointer
on the last compatible release.
"""

import contextlib
from hashlib import md5, sha256
import io
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest import mock
import uuid

from botocore.exceptions import ClientError
import h3
import numpy as np

import upload_to_r2
from upload_to_r2 import UploadInterrupted, UploadRefused, plan_upload, upload_release
import zone_release_rehearsal as rehearsal
from zone_release_rehearsal import (Budget, BudgetExceeded, Paths, Rehearsal, RehearsalStopped, build_plan, classify,
                                    expected_legacy, expected_schema2, js_round, register_release, render_index)
from zone_release_format import REC_V1, REC_V2, sha256_file, write_bundle, write_release

REPO = Path(__file__).resolve().parents[1]
NEW = "zr-20990101-legacy-1"
OLD = "legacy-unversioned"
V0 = "00000000-0000-4000-8000-000000000000"
BASE = "https://worker.test"
COVERAGE = {"rule": "H3 cell centre latitude", "latMin": -65, "latMax": 75,
            "absentInside": "implicit-zone-1", "outside": "missing-coverage"}


def write(path, document):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")


def make_tree(root):
    """A small repository tree: a v2 release, a v1 legacy release, manifests, pilot and Worker files."""
    paths = Paths(Path(root), NEW, OLD)
    zones_dir = paths.root / "docs/data/zones"
    zones_dir.mkdir(parents=True)
    shutil.copy(REPO / "docs/data/zones/schema-2-contract.json", paths.contract)
    shutil.copy(REPO / "docs/data/zones/free-tier-budget.json", paths.budget)
    contract = json.loads(paths.contract.read_text())
    profile = contract["models"]["astr-zone-legacy-ladder-1"]
    edges = profile["edges"]

    disk = sorted(int(cell, 16) for cell in h3.grid_disk(h3.latlng_to_cell(10, 10, 8), 6))
    kept = [cell for i, cell in enumerate(disk) if i % 5]
    new = np.zeros(len(kept), dtype=REC_V2)
    new["h3"] = kept
    for i in range(len(kept)):
        zone = 2 + i % 8
        lo, hi = edges[zone - 2], edges[zone - 1] if zone < 9 else 80.0
        new[i]["r"] = np.float32((lo + hi) / 2)
        new[i]["radiance"] = np.float32((lo + hi) / 2 * 0.8)
        new[i]["zone"] = zone
    paths.binary.parent.mkdir(parents=True)
    write_release(paths.binary, new, 2, model_version="astr-zone-legacy-ladder-1")
    meta = write_bundle(paths.binary, NEW, f"releases/{NEW}/zones.bin", paths.bundle,
                        {"schemaVersion": 2, "modelVersion": "astr-zone-legacy-ladder-1", "coverage": COVERAGE})

    old = np.zeros(len(disk), dtype=REC_V1)
    old["h3"] = disk
    old["zone"] = [2 + i % 3 for i in range(len(disk))]
    old["radiance"] = [0.5 + i / 10 for i in range(len(disk))]
    old["sqm"] = [21.0 - i / 100 for i in range(len(disk))]
    write_release(paths.previous_binary, old, 1, model_version="astr-zone-legacy-thresholds-2")
    old_meta = write_bundle(paths.previous_binary, OLD, "zones.db", paths.previous_bundle,
                            {"etag": "legacy-etag", "schemaVersion": 1,
                             "modelVersion": "astr-zone-legacy-thresholds-2", "coverage": COVERAGE})

    write(paths.pilot, {"status": "pilot-passed", "fingerprint": "f" * 64, "checkSourceSha256": "c" * 64,
                        "selectedProfile": "astr-nine", "modelVersion": "astr-zone-legacy-ladder-1"})
    write(paths.calibration_report, {"adoption": {"chain": "legacy-ladder",
                                                  "modelVersion": "astr-zone-legacy-ladder-1"}})
    write(paths.manifest, {
        "releaseId": NEW, "schemaVersion": 2, "modelVersion": "astr-zone-legacy-ladder-1",
        "zoneScale": {"id": "astr-nine", "edges": edges, "maxZone": 9, "implicitUpperBound": 0.32},
        "format": {"version": 2}, "recordCount": meta["count"], "byteSize": meta["byteSize"],
        "sha256": meta["sha256"], "r2Key": f"releases/{NEW}/zones.bin", "r2Etag": None,
        "blockRecords": 1024, "indexSha256": meta["indexSha256"], "crcSha256": meta["crcSha256"],
        "coverage": COVERAGE,
        "calibration": {"calibrationReportSha256": sha256_file(paths.calibration_report), "chain": "legacy-ladder"},
        "build": {"fingerprint": "f" * 64, "checkSourceSha256": "c" * 64, "pilotSha256": sha256_file(paths.pilot)},
        "checks": {"ok": True, "checks": {"header": {"passed": True}, "holes": {"passed": True}}},
    })
    write(paths.previous_manifest, {"releaseId": OLD, "sha256": old_meta["sha256"], "r2Etag": "legacy-etag"})
    paths.index_js.write_text(render_index([OLD]), encoding="utf-8")
    shutil.copy(REPO / "cloudflare/wrangler.toml", paths.wrangler_toml)
    return paths


class FakeBody:
    def __init__(self, data):
        self.data = data
        self.closed = False

    def iter_chunks(self, chunk_size):
        for start in range(0, len(self.data), chunk_size):
            yield self.data[start:start + chunk_size]

    def close(self):
        self.closed = True


def precondition_failed(operation):
    """The answer R2 gives a conditional write (If-None-Match '*') on a key that exists."""
    return ClientError({"Error": {"Code": "PreconditionFailed",
                                  "Message": "At least one of the pre-conditions you specified did not hold"},
                        "ResponseMetadata": {"HTTPStatusCode": 412}}, operation)


class FakeS3:
    def __init__(self, fail_put=False, corrupt=False, fail_part=None):
        self.objects = {}
        self.calls = []
        self.conditions = []
        self.fail_put = fail_put
        self.corrupt = corrupt
        self.fail_part = fail_part

    def put_object(self, Bucket, Key, Body, IfNoneMatch=None, **kwargs):
        self.calls.append(("put_object", Key))
        self.conditions.append(("put_object", Key, IfNoneMatch))
        data = Body if isinstance(Body, bytes) else Body.read()
        if IfNoneMatch == "*" and Key in self.objects:
            raise precondition_failed("PutObject")
        if self.fail_put and Key.endswith("zones.bin"):
            raise ConnectionError("connection reset part-way")
        etag = md5(data).hexdigest()
        if self.corrupt and Key.endswith("zones.bin"):
            data = data[:-1] + bytes([data[-1] ^ 1])
        self.objects[Key] = (data, etag)
        return {"ETag": f'"{etag}"'}

    def create_multipart_upload(self, Bucket, Key, **kwargs):
        self.calls.append(("create_multipart_upload", Key))
        self.parts = []
        return {"UploadId": "upload-1"}

    def upload_part(self, Bucket, Key, UploadId, PartNumber, Body):
        self.calls.append(("upload_part", Key))
        if self.fail_part == PartNumber:
            raise ConnectionError("part failed")
        self.parts.append(Body)
        return {"ETag": f'"{md5(Body).hexdigest()}"'}

    def complete_multipart_upload(self, Bucket, Key, UploadId, MultipartUpload, IfNoneMatch=None):
        self.calls.append(("complete_multipart_upload", Key))
        self.conditions.append(("complete_multipart_upload", Key, IfNoneMatch))
        if IfNoneMatch == "*" and Key in self.objects:
            raise precondition_failed("CompleteMultipartUpload")
        data = b"".join(self.parts)
        self.objects[Key] = (data, f"multi-{len(self.parts)}")
        return {"ETag": f'"multi-{len(self.parts)}"'}

    def abort_multipart_upload(self, Bucket, Key, UploadId):
        self.calls.append(("abort_multipart_upload", Key))

    def head_object(self, Bucket, Key):
        self.calls.append(("head_object", Key))
        data, etag = self.objects[Key]
        return {"ContentLength": len(data), "ETag": f'"{etag}"'}

    def get_object(self, Bucket, Key, IfMatch):
        self.calls.append(("get_object", Key))
        data, etag = self.objects[Key]
        return {"Body": FakeBody(data), "ETag": f'"{etag}"'}


class FakeCloud:
    """wrangler, vitest, flutter and the runner's own tests as a fake subprocess."""

    def __init__(self, fail=None):
        self.deployments = [{"id": "d0", "created_on": "2026-12-10T00:00:00Z",
                             "versions": [{"version_id": V0, "percentage": 100}]}]
        self.releases = {V0: OLD}
        self.active = OLD
        self.calls = []
        self.fail = fail or set()

    def _record(self, version):
        self.deployments.append({"id": f"d{len(self.deployments)}",
                                 "created_on": f"2026-12-10T00:{len(self.deployments):02d}:00Z",
                                 "versions": [{"version_id": version, "percentage": 100}]})

    def __call__(self, args, cwd):
        self.calls.append(list(args))
        name = " ".join(args[:3])
        if any(word in " ".join(args) for word in self.fail):
            return 1, "failed"
        if name == "npx wrangler deployments":
            return 0, json.dumps(self.deployments)
        if name == "npx wrangler deploy" and "--dry-run" in args:
            return 0, "Total Upload: 1234.56 KiB / gzip: 300.00 KiB\n--dry-run: exiting now."
        if name == "npx wrangler deploy":
            version = str(uuid.uuid4())
            self.releases[version] = args[args.index("--var") + 1].split(":", 1)[1]
            self.active = self.releases[version]
            self._record(version)
            return 0, f"Uploaded astr-zones\nCurrent Version ID: {version}\n"
        if name == "npx wrangler rollback":
            self.active = self.releases[args[3]]
            self._record(args[3])
            return 0, "rolled back"
        return 0, "Tests  25 passed (25)\nAll tests passed!"

    def deploys(self):
        return [call for call in self.calls if call[:3] == ["npx", "wrangler", "deploy"] and "--dry-run" not in call]


class FakeResponse:
    def __init__(self, status, body=None, headers=None):
        self.status_code = status
        self.body = body
        self.headers = headers or {}

    def json(self):
        if self.body is None:
            raise ValueError("no body")
        return self.body


class FakeWorker:
    """Answers from the local releases like the deployed Worker would; `fault` can alter any answer."""

    def __init__(self, cloud, releases, fault=None, stale_probes=0):
        self.cloud = cloud
        self.releases = releases
        self.fault = fault
        self.stale = stale_probes
        self.calls = []

    def _answer(self, url, params):
        cell = url.rsplit("/", 1)[1]
        if params and params.get("schema") == "2":
            release = self.releases[params.get("release") or self.cloud.active]
            if self.stale and not params.get("release"):
                self.stale -= 1
                release = self.releases[OLD if self.cloud.active == NEW else NEW]
            return expected_schema2(release, cell, release.record(cell))
        release = self.releases[self.cloud.active]
        return expected_legacy(release, cell, release.record(cell))

    def get(self, url, params=None, timeout=None, allow_redirects=True):
        self.calls.append(("GET", url, params, allow_redirects))
        status, body = self._answer(url, params)
        response = FakeResponse(status, dict(body))
        return self.fault(len(self.calls), url, params, response) if self.fault else response

    def head(self, url, params=None, timeout=None, allow_redirects=True):
        self.calls.append(("HEAD", url, params, allow_redirects))
        release = self.releases[params["release"] if params else OLD]
        return FakeResponse(200, None, {"X-Astr-Release": release.id, "X-Astr-Sha256": release.meta["sha256"],
                                        "Content-Length": str(release.meta["byteSize"])})


class RehearsalCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.paths = make_tree(self.tmp.name)
        self.toml_before = self.paths.wrangler_toml.read_text()
        self.index_before = self.paths.index_js.read_text()
        self.caps = rehearsal.default_caps(self.paths)

    def tearDown(self):
        self.tmp.cleanup()

    def runner(self, s3=None, fault=None, stale_probes=0, caps=None, fail=None):
        self.s3 = s3 or FakeS3()
        self.cloud = FakeCloud(fail)
        releases = build_plan(self.paths, BASE)["releases"]
        self.worker = FakeWorker(self.cloud, releases, fault, stale_probes)
        self.sleeps = []
        return Rehearsal(self.paths, caps=caps or self.caps, s3_factory=lambda: self.s3, session=self.worker,
                         run=self.cloud, sleep=self.sleeps.append, base_url=BASE, log=lambda *_: None,
                         approval={"date": "2026-12-10", "reply": "test"})

    def assert_pointer_unchanged(self):
        self.assertEqual(self.paths.wrangler_toml.read_text(), self.toml_before)
        self.assertEqual(self.cloud.active, OLD)

    def evidence(self):
        return json.loads(self.paths.evidence.read_text())


class UploadTest(RehearsalCase):
    def manifest(self):
        return json.loads(self.paths.manifest.read_text())

    def test_upload_refuses_when_the_local_hash_differs_from_the_manifest(self):
        data = bytearray(self.paths.binary.read_bytes())
        data[-1] ^= 1
        self.paths.binary.write_bytes(bytes(data))
        s3 = FakeS3()
        with self.assertRaisesRegex(UploadRefused, "SHA-256"):
            upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary)
        self.assertEqual(s3.calls, [])

    def test_upload_writes_only_the_release_keys(self):
        s3 = FakeS3()
        spent = []
        result = upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary,
                                spend=lambda **a: spent.append(a))
        self.assertEqual(result["key"], f"releases/{NEW}/zones.bin")
        self.assertEqual([key for _, key in s3.calls], [f"releases/{NEW}/zones.bin"])
        self.assertEqual(spent, [{"classA": 1}])
        self.assertTrue(upload_to_r2.release_keys(NEW)[1].startswith("releases/"))

    def test_interrupted_multipart_upload_is_aborted_and_reported(self):
        s3 = FakeS3(fail_part=2)
        with self.assertRaises(UploadInterrupted):
            upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary, part_bytes=1024)
        self.assertEqual(s3.calls[-1][0], "abort_multipart_upload")
        self.assertNotIn(f"releases/{NEW}/zones.bin", s3.objects)

    def test_class_a_is_counted_before_sending(self):
        self.assertEqual(plan_upload(752958836, 64 * 1024 * 1024)["classA"], 15)
        self.assertEqual(plan_upload(752958836, None)["classA"], 2)

    def test_secrets_are_redacted(self):
        with mock.patch.dict("os.environ", {"R2_SECRET_ACCESS_KEY": "s3cr3t-value"}):
            self.assertNotIn("s3cr3t-value", upload_to_r2.redact("error s3cr3t-value here"))

    # CR-01 (D-14): a release id is single-use and an existing object is never replaced.

    def run_main(self, s3, manifest_path, *extra):
        """main() with the R2 client replaced by the fake; building a real client fails the test."""
        err, out = io.StringIO(), io.StringIO()
        with mock.patch.object(upload_to_r2, "r2_client", return_value=s3), \
                mock.patch("boto3.client", side_effect=AssertionError("a real client was built")), \
                mock.patch.dict("os.environ", {"R2_ACCOUNT_ID": "acct-0123456789"}), \
                contextlib.redirect_stderr(err), contextlib.redirect_stdout(out):
            code = upload_to_r2.main(["--release-id", NEW, "--manifest", str(manifest_path),
                                      "--file", str(self.paths.binary), *extra])
        self.assertNotIn("acct-0123456789", err.getvalue() + out.getvalue())
        return code, err.getvalue()

    def uploaded_manifest(self):
        manifest = self.manifest()
        manifest["r2Etag"] = "c35e8477a3dc888d4b280d759326968a"
        path = Path(self.tmp.name) / "uploaded-manifest.json"
        write(path, manifest)
        return manifest, path

    def test_a_manifest_with_an_etag_is_refused_before_any_request(self):
        manifest, path = self.uploaded_manifest()
        s3 = FakeS3()
        with self.assertRaisesRegex(UploadRefused, "single-use"):
            upload_release(s3, "bucket", NEW, manifest, self.paths.binary)
        self.assertEqual(s3.calls, [])
        for extra in (["--part-mib", "0", "--confirm"], ["--confirm"], ["--dry-run"]):
            code, err = self.run_main(s3, path, *extra)
            self.assertEqual(code, 2)
            self.assertIn("--verify-only", err)
        self.assertEqual(s3.calls, [])

    def test_a_fresh_release_uploads_with_one_conditional_put(self):
        s3 = FakeS3()
        upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary)
        key = f"releases/{NEW}/zones.bin"
        self.assertEqual(s3.conditions, [("put_object", key, "*")])
        self.assertEqual(s3.objects[key][0], self.paths.binary.read_bytes())

    def test_an_existing_object_is_refused_by_the_conditional_put_and_left_unchanged(self):
        key = f"releases/{NEW}/zones.bin"
        s3 = FakeS3()
        s3.objects[key] = (b"live bytes", "live-etag")
        with self.assertRaisesRegex(UploadRefused, "never replaced"):
            upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary)
        self.assertEqual(s3.conditions, [("put_object", key, "*")])
        self.assertEqual(s3.objects[key], (b"live bytes", "live-etag"))

    def test_main_refuses_an_existing_object_with_exit_code_2(self):
        key = f"releases/{NEW}/zones.bin"
        s3 = FakeS3()
        s3.objects[key] = (b"live bytes", "live-etag")
        code, err = self.run_main(s3, self.paths.manifest, "--part-mib", "0", "--confirm")
        self.assertEqual(code, 2)
        self.assertIn(key, err)
        self.assertIn("single-use", err)
        self.assertEqual(s3.calls, [("put_object", key)])
        self.assertEqual(s3.objects[key], (b"live bytes", "live-etag"))

    def test_multipart_completion_is_conditional(self):
        s3 = FakeS3()
        result = upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary, part_bytes=1024)
        key = f"releases/{NEW}/zones.bin"
        self.assertGreater(result["parts"], 1)
        self.assertEqual(s3.conditions, [("complete_multipart_upload", key, "*")])

    def test_a_refused_multipart_completion_is_aborted_then_refused(self):
        key = f"releases/{NEW}/zones.bin"
        s3 = FakeS3()
        s3.objects[key] = (b"live bytes", "live-etag")
        with self.assertRaisesRegex(UploadRefused, "never replaced"):
            upload_release(s3, "bucket", NEW, self.manifest(), self.paths.binary, part_bytes=1024)
        self.assertEqual(s3.calls[-2][0], "complete_multipart_upload")
        self.assertEqual(s3.calls[-1][0], "abort_multipart_upload")
        self.assertEqual(s3.objects[key], (b"live bytes", "live-etag"))

    def test_the_manifest_put_is_conditional_and_an_existing_manifest_is_refused(self):
        key = f"releases/{NEW}/manifest.json"
        s3 = FakeS3()
        self.assertEqual(upload_to_r2.put_manifest(s3, "bucket", NEW, b'{"first": true}\n'), key)
        self.assertEqual(s3.conditions, [("put_object", key, "*")])
        with self.assertRaisesRegex(UploadRefused, "never replaced"):
            upload_to_r2.put_manifest(s3, "bucket", NEW, b'{"second": true}\n')
        self.assertEqual(s3.objects[key][0], b'{"first": true}\n')


class LocalRefusalTest(RehearsalCase):
    """Ids that are bundled with an etag, active or the rollback release are refused before any request.

    Every case uses its own temporary root, never the repository's wrangler.toml or Worker bundle.
    """

    ACTIVE = "zr-20990202-legacy-1"

    def make_root(self, active=ACTIVE, bundles=None):
        root = Path(tempfile.mkdtemp(dir=self.tmp.name))
        cloudflare = root / "cloudflare"
        cloudflare.mkdir(parents=True)
        if active is not None:
            (cloudflare / "wrangler.toml").write_text(
                f'name = "astr-zones"\n# ACTIVE_RELEASE = "commented-out"\n\n[vars]\nACTIVE_RELEASE = "{active}"\n',
                encoding="utf-8")
        for release_id, etag in (bundles or {}).items():
            write(cloudflare / "releases" / release_id / "release.json", {"id": release_id, "etag": etag})
        return root

    def manifest_for(self, release_id):
        manifest = json.loads(self.paths.manifest.read_text())
        return {**manifest, "releaseId": release_id, "r2Key": f"releases/{release_id}/zones.bin"}

    def assert_refused(self, release_id, root, message):
        s3 = FakeS3()
        with self.assertRaisesRegex(UploadRefused, message):
            upload_release(s3, "bucket", release_id, self.manifest_for(release_id), self.paths.binary, root=root)
        self.assertEqual(s3.calls, [])

    def assert_uploaded(self, release_id, root):
        s3 = FakeS3()
        upload_release(s3, "bucket", release_id, self.manifest_for(release_id), self.paths.binary, root=root)
        self.assertEqual(s3.calls, [("put_object", f"releases/{release_id}/zones.bin")])

    def test_a_bundled_release_with_an_etag_is_refused(self):
        root = self.make_root(bundles={NEW: "c35e8477a3dc888d4b280d759326968a"})
        self.assert_refused(NEW, root, "bundled etag")

    def test_the_active_release_is_refused(self):
        self.assert_refused(self.ACTIVE, self.make_root(), "active release")

    def test_the_bundled_rollback_release_is_refused(self):
        self.assertEqual(upload_to_r2.ROLLBACK_RELEASE_ID, OLD)
        self.assert_refused(OLD, self.make_root(), "rollback release")

    def test_a_bundle_with_a_null_etag_is_not_refused(self):
        self.assert_uploaded(NEW, self.make_root(bundles={NEW: None}))

    def test_a_missing_wrangler_toml_or_active_line_is_not_a_refusal(self):
        self.assert_uploaded(NEW, self.make_root(active=None))
        root = self.make_root()
        (root / "cloudflare/wrangler.toml").write_text('name = "astr-zones"\n', encoding="utf-8")
        self.assert_uploaded(NEW, root)

    def test_refusals_are_redacted(self):
        with mock.patch.dict("os.environ", {"R2_ACCOUNT_ID": OLD}):
            with self.assertRaises(UploadRefused) as caught:
                upload_to_r2.refuse_existing_release(OLD, {}, root=self.make_root())
        self.assertNotIn(OLD, str(caught.exception))


class RunnerTest(RehearsalCase):
    def test_happy_path_flips_forward_back_forward_and_commits_the_pointer(self):
        evidence = self.runner().execute()
        self.assertEqual(evidence["status"], "passed")
        actives = [call[4].split(":", 1)[1] for call in self.cloud.deploys()]
        self.assertEqual(actives, [NEW, OLD, NEW])
        self.assertIn(f'ACTIVE_RELEASE = "{NEW}"', self.paths.wrangler_toml.read_text())
        bundle = json.loads((self.paths.bundle / "release.json").read_text())
        manifest = json.loads(self.paths.manifest.read_text())
        self.assertIsNotNone(bundle["etag"])
        self.assertEqual(bundle["etag"], manifest["r2Etag"])
        index = self.paths.index_js.read_text()
        self.assertIn(f"./{OLD}/release.json", index)
        self.assertIn(f"./{NEW}/release.json", index)
        stored = self.s3.objects[f"releases/{NEW}/manifest.json"][0]
        self.assertEqual(json.loads(stored)["r2Etag"], bundle["etag"])
        written = self.evidence()
        self.assertTrue(all(written["d15"][key]["passed"] for key in "abcd"))
        counts = written["counts"]
        self.assertLessEqual(counts["workerRequests"], 150)
        self.assertLessEqual(counts["classB"], 122)
        self.assertEqual(counts["deploys"], 3)
        self.assertEqual(counts["classA"], 2)
        self.assertEqual(counts["classBObject"], 2)
        self.assertEqual(counts["classB"], counts["classBLookups"] + 2)
        self.assertEqual(counts["classBLookups"], sum(
            row["status"] is not None for step in written["steps"] if step["step"].startswith("deploy ")
            for row in step["lookups"] if row["kind"] != "outside"))
        self.assertEqual(written["finalActiveRelease"], NEW)
        self.assertTrue(written["priorClient"]["nineZoneVocabulary"])
        self.assertEqual(set(written["workerVersions"]), {"before", "forward-1", "back", "forward-2"})

    def test_step_order_is_upload_verify_etag_register_then_deploys(self):
        self.runner().execute()
        names = [step["step"] for step in self.evidence()["steps"]]
        order = ["preflight", "record rollback target", "upload", "verify object", "store manifest", "register",
                 "vitest and bundle", "deploy forward-1", "deploy back", "deploy forward-2"]
        self.assertEqual(names, order)
        s3_order = [call[0] for call in self.s3.calls]
        self.assertEqual(s3_order, ["put_object", "head_object", "get_object", "put_object"])

    def test_only_zone_and_download_urls_are_built(self):
        self.runner().execute()
        for method, url, params, redirects in self.worker.calls:
            self.assertFalse(redirects)
            if method == "HEAD":
                self.assertEqual(url, f"{BASE}/download")
            else:
                self.assertRegex(url, rf"^{BASE}/zone/[0-9a-f]{{15}}$")
        source = Path(rehearsal.__file__).read_text()
        for route in ("/health", "/stats"):
            self.assertNotIn(f'"{route}', source)
            self.assertNotIn(f"'{route}", source)

    def test_interrupted_upload_stops_without_a_flip_and_a_rerun_restarts(self):
        runner = self.runner(s3=FakeS3(fail_put=True))
        with self.assertRaises(RehearsalStopped):
            runner.execute()
        self.assertEqual(self.cloud.deploys(), [])
        self.assert_pointer_unchanged()
        self.assertEqual(self.paths.index_js.read_text(), self.index_before)
        self.assertIsNone(json.loads((self.paths.bundle / "release.json").read_text())["etag"])
        self.assertEqual(self.evidence()["failure"]["type"], "UploadInterrupted")
        evidence = self.runner().execute()
        self.assertEqual(evidence["status"], "passed")
        self.assertTrue(all(key.startswith(f"releases/{NEW}/") for _, key in self.s3.calls))

    def test_size_or_hash_mismatch_of_the_stored_object_stops_without_a_flip(self):
        with self.assertRaises(RehearsalStopped):
            self.runner(s3=FakeS3(corrupt=True)).execute()
        self.assertEqual(self.cloud.deploys(), [])
        self.assert_pointer_unchanged()
        self.assertIsNone(json.loads((self.paths.bundle / "release.json").read_text())["etag"])
        self.assertEqual(self.evidence()["failure"]["type"], "VerificationFailed")

    def test_verification_mismatch_rolls_back_to_the_recorded_version(self):
        def fault(n, url, params, response):
            if params is None and response.status_code == 200 and "bortle" in response.body:
                response.body["bortle"] += 1
            return response

        with self.assertRaisesRegex(RehearsalStopped, "verify forward-1"):
            self.runner(fault=fault).execute()
        self.assertEqual(len(self.cloud.deploys()), 1)
        self.assertEqual(self.cloud.calls[-2][:4], ["npx", "wrangler", "rollback", V0])
        self.assert_pointer_unchanged()
        written = self.evidence()
        self.assertEqual(written["status"], "stopped")
        self.assertTrue(written["rolledBack"])
        self.assertFalse(written["d15"]["a"]["passed"])

    def test_etag_mismatch_at_lookup_stops_and_rolls_back(self):
        def fault(n, url, params, response):
            if params == {"schema": "2"} and response.body.get("coverage") == "inside":
                return FakeResponse(503, {"reason": "release_mismatch", "h3": url.rsplit("/", 1)[1]})
            return response

        with self.assertRaises(RehearsalStopped):
            self.runner(fault=fault).execute()
        self.assertEqual(len(self.cloud.deploys()), 1)
        self.assert_pointer_unchanged()

    def test_mismatch_after_the_flip_back_still_restores_the_pre_run_version(self):
        def fault(n, url, params, response):
            if self.cloud.active == OLD and len(self.cloud.deploys()) == 2 and params == {"schema": "2"} \
                    and response.body.get("coverage") == "inside":
                response.body["zone"] = 9
            return response

        with self.assertRaisesRegex(RehearsalStopped, "verify back"):
            self.runner(fault=fault).execute()
        self.assertEqual(len(self.cloud.deploys()), 2)
        self.assertEqual(self.cloud.calls[-2][3], V0)
        self.assert_pointer_unchanged()

    def test_planned_traffic_over_a_cap_is_refused_before_anything_is_sent(self):
        for name, value in (("workerRequests", 100), ("classB", 60), ("deploys", 2), ("classA", 1)):
            caps = {**self.caps, name: value}
            runner = self.runner(caps=caps)
            with self.assertRaisesRegex(RehearsalStopped, "budget"):
                runner.execute()
            self.assertEqual(self.s3.calls, [])
            self.assertEqual(self.cloud.calls, [])
            self.assertEqual(self.worker.calls, [])

    def test_a_request_that_would_pass_its_cap_is_not_sent(self):
        budget = Budget({"workerRequests": 2, "classB": 1})
        budget.spend(workerRequests=1, classB=1)
        with self.assertRaises(BudgetExceeded):
            budget.spend(workerRequests=1, classB=1)
        self.assertEqual(budget.used, {"workerRequests": 1, "classB": 1})

    def test_stale_probes_wait_for_propagation_within_the_probe_cap(self):
        evidence = self.runner(stale_probes=2).execute()
        probes = [step["probes"] for step in evidence["steps"] if step["step"] == "deploy forward-1"][0]
        self.assertEqual(len(probes), 5)
        self.assertIn(rehearsal.PROBE_WAIT, self.sleeps)

    def test_probes_that_never_show_the_new_release_stop_and_roll_back(self):
        with self.assertRaisesRegex(RehearsalStopped, "probe"):
            self.runner(stale_probes=10).execute()
        self.assert_pointer_unchanged()

    def test_failed_preflight_stops_before_any_production_call(self):
        with self.assertRaisesRegex(RehearsalStopped, "preflight"):
            self.runner(fail={"zone_release_rehearsal_test.dart"}).execute()
        self.assertEqual(self.s3.calls, [])
        self.assertEqual(self.cloud.deploys(), [])
        self.assert_pointer_unchanged()

    def test_failed_vitest_stops_before_the_first_deploy(self):
        with self.assertRaisesRegex(RehearsalStopped, "vitest"):
            self.runner(fail={"vitest"}).execute()
        self.assertEqual(self.cloud.deploys(), [])
        self.assert_pointer_unchanged()

    def test_preconditions_refuse_an_unapproved_pilot(self):
        pilot = json.loads(self.paths.pilot.read_text())
        pilot["status"] = "pilot-failed"
        write(self.paths.pilot, pilot)
        with self.assertRaisesRegex(RehearsalStopped, "pilot"):
            self.runner().execute()
        self.assertEqual(self.s3.calls, [])

    def test_registration_requires_a_verified_etag(self):
        with self.assertRaisesRegex(RehearsalStopped, "etag"):
            register_release(self.paths)
        self.assertEqual(self.paths.index_js.read_text(), self.index_before)


class DryRunAndCliTest(RehearsalCase):
    def test_dry_run_prints_the_plan_and_sends_nothing(self):
        lines = []
        with mock.patch.object(rehearsal, "run_command", side_effect=AssertionError("sent")), \
                mock.patch.object(upload_to_r2, "r2_client", side_effect=AssertionError("sent")):
            code = rehearsal.dry_run(self.paths, self.caps, None, log=lines.append)
        self.assertEqual(code, 0)
        text = "\n".join(lines)
        self.assertIn("no request or deploy was sent", text)
        self.assertIn("Within every cap", text)

    def test_dry_run_reports_a_plan_over_the_cap(self):
        lines = []
        code = rehearsal.dry_run(self.paths, {**self.caps, "classA": 14}, 64, log=lines.append)
        self.assertEqual(code, 1)
        self.assertIn("Over the cap: classA", "\n".join(lines))

    def test_cli_refuses_without_confirm(self):
        with mock.patch("sys.stderr", new=io.StringIO()) as err:
            self.assertEqual(rehearsal.main([]), 2)
        self.assertIn("--confirm", err.getvalue())


class ExpectationTest(unittest.TestCase):
    def test_js_round_ties_toward_positive_infinity(self):
        self.assertEqual(js_round(1.005 * 1, 2), 1.0)  # 1.005 is below the tie in binary
        self.assertEqual(js_round(0.125, 2), 0.13)
        self.assertEqual(js_round(2.5, 0), 3)

    def test_classify_is_strict_on_types_and_allows_only_an_sqm_tie(self):
        expected = {"zone": 1, "implicit": True, "sqm": 21.5}
        self.assertEqual(classify(200, expected, 200, dict(expected)), "equal")
        self.assertEqual(classify(200, expected, 200, {**expected, "implicit": 1}), "mismatch")
        self.assertEqual(classify(200, expected, 503, dict(expected)), "mismatch")
        self.assertEqual(classify(200, expected, 200, {**expected, "extra": 1}), "mismatch")
        self.assertEqual(classify(200, {**expected, "sqm": 21.51}, 200, {**expected, "sqm": 21.50}, 21.505), "halfway")
        self.assertEqual(classify(200, {**expected, "sqm": 21.51}, 200, {**expected, "sqm": 21.40}, 21.505), "mismatch")

    def test_render_index_registers_the_new_release_next_to_the_legacy_one(self):
        self.assertEqual(rehearsal.registered_ids(REPO / "cloudflare/releases/index.js")[0], OLD)
        text = render_index([OLD, "zr-20261210-legacy-1"])
        self.assertIn("import legacyIndex from './legacy-unversioned/index.bin';", text)
        self.assertIn("import zr20261210Legacy1Index from './zr-20261210-legacy-1/index.bin';", text)
        self.assertIn("[legacyMeta.id]: loadRelease(legacyMeta, legacyIndex, legacyCrc),", text)


if __name__ == "__main__":
    unittest.main()
