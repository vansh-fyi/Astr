"""Tests for scripts/verdict_prereg.py (plan 14.1-15, D-28, D-37).

Covers the three behaviours later scripts rely on: validate accepts the committed preregistration and
rejects a tampered one, require_committed refuses an uncommitted or modified file, and
verify_model_unchanged names the model file whose recorded sha256 no longer matches.
"""

import contextlib
import copy
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import verdict_prereg as vp  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
REAL = ROOT / vp.PREREG_RELATIVE


def committed_document():
    return json.loads(REAL.read_text())


def git(root, *args):
    subprocess.run(["git", *args], cwd=root, check=True, capture_output=True, text=True)


def make_repo(directory):
    root = Path(directory)
    git(root, "init", "-q")
    git(root, "config", "user.email", "test@example.com")
    git(root, "config", "user.name", "Test")
    git(root, "config", "commit.gpgsign", "false")
    return root


class ValidateTests(unittest.TestCase):
    def test_accepts_the_committed_preregistration(self):
        vp.validate(committed_document())

    def test_rejects_a_results_key(self):
        for key in ("results", "candidateResults", "verdictCheck"):
            document = committed_document()
            document[key] = {"share": 0.9}
            with self.assertRaises(vp.PreregError, msg=key):
                vp.validate(document)

    def test_rejects_a_missing_required_key(self):
        self.assertTrue(vp.REQUIRED_KEYS)
        for key in sorted(vp.REQUIRED_KEYS):
            document = committed_document()
            del document[key]
            with self.assertRaises(vp.PreregError, msg=key):
                vp.validate(document)

    def test_rejects_a_gate_looser_than_the_committed_numbers(self):
        share = committed_document()
        share["gates"]["setA"]["minShareWithin1Mag"] = 0.70
        bias = committed_document()
        bias["gates"]["setA"]["maxAbsBias"] = 0.40
        for document in (share, bias):
            with self.assertRaises(vp.PreregError):
                vp.validate(document)

    def test_rejects_a_set_b_stratum_count_other_than_48(self):
        document = committed_document()
        document["sets"]["B"]["strata"]["count"] = 47
        with self.assertRaises(vp.PreregError):
            vp.validate(document)
        document = committed_document()
        document["sets"]["B"]["strata"]["dimensions"]["zoneBand"] = ["1-3", "4-6"]
        with self.assertRaises(vp.PreregError):
            vp.validate(document)

    def test_rejects_a_changed_seed_or_target(self):
        for key, value in (("seed", 1), ("perStratumTarget", 41)):
            document = committed_document()
            document["sets"]["B"][key] = value
            with self.assertRaises(vp.PreregError, msg=key):
                vp.validate(document)

    def test_does_not_modify_its_input(self):
        document = committed_document()
        before = copy.deepcopy(document)
        vp.validate(document)
        self.assertEqual(before, document)


class RequireCommittedTests(unittest.TestCase):
    def test_returns_the_commit_for_a_committed_unmodified_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = make_repo(directory)
            path = root / "prereg.json"
            path.write_text("{}\n")
            git(root, "add", "prereg.json")
            git(root, "commit", "-q", "-m", "prereg")
            expected = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
            self.assertEqual(expected, vp.require_committed(path, root))
            self.assertEqual(40, len(expected))

    def test_raises_for_a_file_with_uncommitted_changes(self):
        with tempfile.TemporaryDirectory() as directory:
            root = make_repo(directory)
            path = root / "prereg.json"
            path.write_text("{}\n")
            git(root, "add", "prereg.json")
            git(root, "commit", "-q", "-m", "prereg")
            path.write_text('{"changed": true}\n')
            with self.assertRaises(vp.PreregError):
                vp.require_committed(path, root)

    def test_raises_for_a_file_with_no_commit(self):
        with tempfile.TemporaryDirectory() as directory:
            root = make_repo(directory)
            (root / "other.txt").write_text("x\n")
            git(root, "add", "other.txt")
            git(root, "commit", "-q", "-m", "other")
            path = root / "prereg.json"
            path.write_text("{}\n")
            with self.assertRaises(vp.PreregError):
                vp.require_committed(path, root)
            git(root, "add", "prereg.json")
            with self.assertRaises(vp.PreregError):
                vp.require_committed(path, root)


class ModelHashTests(unittest.TestCase):
    def document_for(self, root, names):
        files = []
        for name in names:
            (root / name).write_text(f"content of {name}\n")
            files.append({"path": name, "sha256": vp.file_sha256(root / name)})
        return {"inputs": {"modelUnderTest": {"files": files}}}

    def test_passes_when_every_hash_matches(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            document = self.document_for(root, ["a.py", "b.json"])
            vp.verify_model_unchanged(document, root)

    def test_raises_with_the_file_name_when_a_hash_no_longer_matches(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            document = self.document_for(root, ["a.py", "b.json"])
            (root / "b.json").write_text("changed\n")
            with self.assertRaises(vp.PreregError) as caught:
                vp.verify_model_unchanged(document, root)
            self.assertIn("b.json", str(caught.exception))
            self.assertNotIn("a.py", str(caught.exception))

    def test_raises_for_a_missing_model_file(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            document = self.document_for(root, ["a.py"])
            (root / "a.py").unlink()
            with self.assertRaises(vp.PreregError) as caught:
                vp.verify_model_unchanged(document, root)
            self.assertIn("a.py", str(caught.exception))


DECISIONS = ROOT / "docs/data/verdict/calibration-decisions.json"
UNCHANGED_ON_THE_LIVE_TREE = ("scripts/astr_zone.py", "docs/data/natural/natural-term-decisions.json")
CALIBRATED_FILES = ("scripts/astr_sky.py", "test/fixtures/astr_sky_model.vectors.json")


def only(document, paths):
    """The committed preregistration with its model file list restricted to `paths` (nothing else changes)."""
    kept = copy.deepcopy(document)
    files = kept["inputs"]["modelUnderTest"]["files"]
    kept["inputs"]["modelUnderTest"]["files"] = [entry for entry in files if entry["path"] in paths]
    return kept


class FrozenModelOnTheCalibratedTreeTests(unittest.TestCase):
    """The preregistered model hashes after the calibration (quick task 261213-2ex, OPEN DECISION A).

    scripts/astr_sky.py and test/fixtures/astr_sky_model.vectors.json were deliberately changed by the calibration, so
    their preregistered hashes now describe the model at the uncalibrated commit named in
    docs/data/verdict/calibration-decisions.json. They are proved there, with the unchanged guard function and the
    committed blobs; scripts/astr_zone.py and docs/data/natural/natural-term-decisions.json did not change and are
    still proved on the live tree, so no live coverage is lost."""

    def test_the_files_the_calibration_did_not_touch_still_match_on_the_live_tree(self):
        document = only(committed_document(), UNCHANGED_ON_THE_LIVE_TREE)
        self.assertEqual(sorted(UNCHANGED_ON_THE_LIVE_TREE),
                         sorted(entry["path"] for entry in document["inputs"]["modelUnderTest"]["files"]))
        vp.verify_model_unchanged(document, ROOT)

    def test_the_calibrated_files_match_their_blobs_at_the_uncalibrated_commit(self):
        base = json.loads(DECISIONS.read_text())["uncalibratedModelCommit"]
        reachable = subprocess.run(["git", "cat-file", "-e", f"{base}^{{commit}}"], cwd=ROOT, capture_output=True)
        if reachable.returncode != 0:
            self.fail(f"the uncalibrated model commit {base} is not reachable (squash, rebase or shallow clone), so "
                      "the frozen model blobs cannot be proved. Fetch it or restore the history; a deliberate history "
                      "rewrite must record the new commit in docs/data/verdict/calibration-decisions.json with the "
                      "owner's approval. This test never skips.")
        document = only(committed_document(), CALIBRATED_FILES)
        self.assertEqual(sorted(CALIBRATED_FILES),
                         sorted(entry["path"] for entry in document["inputs"]["modelUnderTest"]["files"]))
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for path in CALIBRATED_FILES:
                shown = subprocess.run(["git", "show", f"{base}:{path}"], cwd=ROOT, capture_output=True)
                self.assertEqual(0, shown.returncode, f"{path} is not readable at {base}")
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(shown.stdout)
            vp.verify_model_unchanged(document, root)

    def test_the_recorded_hashes_equal_the_uncalibrated_copies_in_the_decisions_file(self):
        recorded = {entry["path"]: entry["sha256"]
                    for entry in committed_document()["inputs"]["modelUnderTest"]["files"]}
        decided = {entry["path"]: entry["sha256"] for entry in json.loads(DECISIONS.read_text())["uncalibratedModelFiles"]}
        self.assertEqual(recorded, decided)


class CheckCommandTests(unittest.TestCase):
    def test_check_prints_the_forty_character_commit_hash(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = vp.main(["--check"])
        self.assertEqual(0, code)
        self.assertRegex(out.getvalue().strip().splitlines()[-1], r"^[0-9a-f]{40}$")


if __name__ == "__main__":
    unittest.main()
