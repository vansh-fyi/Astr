"""Prove the frozen model bytes and keep the snapshot out of live code.

Missing and altered inputs fail the tests. These checks use committed files without running git.
"""

import fnmatch
import importlib.machinery
import json
import os
import re
import shutil
import stat
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import verdict_prereg as vp  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
FROZEN_DIR = ROOT / "scripts/frozen"
SNAPSHOT_NAME = "astr_sky_uncalibrated_50784cd.py.txt"
SNAPSHOT = FROZEN_DIR / SNAPSHOT_NAME
README = FROZEN_DIR / "README.md"
UNCALIBRATED_VECTORS = ROOT / "test/fixtures/astr_sky_model.uncalibrated.vectors.json"
MODEL_PATH = "scripts/astr_sky.py"
VECTORS_PATH = "test/fixtures/astr_sky_model.vectors.json"
UNCHANGED_LIVE_FILES = ("scripts/astr_zone.py", "docs/data/natural/natural-term-decisions.json")
BASE_COMMIT = "50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6"
# A reviewed edit can list a study reproduction script here. Today reproduction uses
# the documented procedure and these tests.
FROZEN_STUDY_REPRODUCTION_PATHS = ()

IGNORED_DIRECTORIES = {
    ".git", "node_modules", ".venv", "venv", "__pycache__", ".dart_tool",
    ".next", "build", "Pods", ".gradle",
}
IGNORED_PATHS = {"data", ".planning", ".claude", "scripts/frozen"}
SOURCE_SUFFIXES = {".py", ".dart", ".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx", ".sh", ".yaml", ".yml",
                   ".toml", ".json"}
TEST_NAMES = ("test_*.py", "*_test.dart", "*.test.ts", "*.test.tsx", "*.spec.ts", "*.spec.tsx")
FROZEN_REFERENCE = re.compile(
    r"\bscripts[\\/]frozen\b"
    r"|astr_sky_uncalibrated_50784cd"
    r"|^\s*(?:from|import)\s+frozen\b"
    r"""|[/,(][ \t]*(['"])frozen\1[ \t]*(?=[/,)\]]|$)""",
    re.MULTILINE,
)


def assemble_uncalibrated_root(directory, snapshot=SNAPSHOT, vectors=UNCALIBRATED_VECTORS,
                               with_unchanged_live_files=False):
    """Copy the frozen bytes to the paths that the preregistration guards."""
    for source in (snapshot, vectors):
        if not source.is_file():
            raise AssertionError(
                f"{source} is missing. The frozen model cannot be proved without it. "
                f"Restore the source bytes from {BASE_COMMIT} or recover the file from history. "
                "This test never skips."
            )
    root = Path(directory)
    copies = {MODEL_PATH: snapshot, VECTORS_PATH: vectors}
    if with_unchanged_live_files:
        copies.update({path: ROOT / path for path in UNCHANGED_LIVE_FILES})
    for path, source in copies.items():
        target = root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
    return root


def frozen_references(root, allowed_paths=FROZEN_STUDY_REPRODUCTION_PATHS):
    """Return source and config files that reference the frozen directory or model."""
    offending_paths = []
    for directory, subdirs, filenames in os.walk(root):
        directory = Path(directory)
        relative = directory.relative_to(root)
        subdirs[:] = [
            name for name in subdirs
            if name not in IGNORED_DIRECTORIES and (relative / name).as_posix() not in IGNORED_PATHS
        ]
        for name in filenames:
            path = directory / name
            relative_path = (relative / name).as_posix()
            if path.suffix not in SOURCE_SUFFIXES or relative_path in allowed_paths:
                continue
            if any(fnmatch.fnmatchcase(name, pattern) for pattern in TEST_NAMES):
                continue
            if path.stat().st_size < 2_000_000 and FROZEN_REFERENCE.search(
                path.read_text(encoding="utf-8", errors="ignore")
            ):
                offending_paths.append(relative_path)
    return sorted(offending_paths)


def preregistered_document():
    return json.loads((ROOT / vp.PREREG_RELATIVE).read_text(encoding="utf-8"))


class SnapshotFileTests(unittest.TestCase):
    def test_snapshot_matches_the_preregistered_and_decided_hash(self):
        self.assertTrue(SNAPSHOT.is_file(), f"Missing frozen model snapshot {SNAPSHOT}")
        hashes = {entry["path"]: entry["sha256"]
                  for entry in preregistered_document()["inputs"]["modelUnderTest"]["files"]}
        decisions = json.loads((ROOT / "docs/data/verdict/calibration-decisions.json").read_text(encoding="utf-8"))
        decided_hashes = {entry["path"]: entry["sha256"] for entry in decisions["uncalibratedModelFiles"]}

        self.assertEqual({MODEL_PATH, VECTORS_PATH, *UNCHANGED_LIVE_FILES}, hashes.keys())
        digest = vp.file_sha256(SNAPSHOT)
        self.assertTrue(digest.startswith("3da19d3a"), digest)
        self.assertEqual(hashes[MODEL_PATH], digest)
        self.assertEqual(decided_hashes[MODEL_PATH], digest)

    def test_snapshot_is_outside_python_import_paths(self):
        self.assertTrue(FROZEN_DIR.is_dir(), f"Missing frozen directory {FROZEN_DIR}")
        self.assertEqual({"README.md", SNAPSHOT_NAME}, {path.name for path in FROZEN_DIR.iterdir()})
        self.assertFalse((FROZEN_DIR / "__init__.py").exists())
        self.assertFalse(SNAPSHOT_NAME.endswith(tuple(importlib.machinery.all_suffixes())))
        self.assertNotIn(FROZEN_DIR.resolve(), {Path(path).resolve() for path in sys.path})
        self.assertFalse(SNAPSHOT.stat().st_mode & (stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH))

    def test_readme_explains_the_snapshot_provenance_and_use(self):
        self.assertTrue(README.is_file(), f"Missing snapshot README {README}")
        readme = README.read_text(encoding="utf-8")
        for text in (
            BASE_COMMIT, "3da19d3aa8519bf46cc91f2f21b04be6a8c66a332617f7a0d1dd5640d8c5c926",
            "frozen", "never imported", "scripts/astr_sky.py",
        ):
            self.assertIn(text, readme)


class AssembledRootTests(unittest.TestCase):
    def test_missing_snapshot_or_vectors_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            present = root / "present"
            present.touch()
            for filename, inputs in (
                ("missing-snapshot", {"vectors": present, "snapshot": root / "missing-snapshot"}),
                ("missing-vectors", {"snapshot": present, "vectors": root / "missing-vectors"}),
            ):
                with self.subTest(filename=filename), self.assertRaisesRegex(AssertionError, filename):
                    assemble_uncalibrated_root(root / "assembled", **inputs)

    def test_altered_snapshot_fails_the_model_guard(self):
        self.assertTrue(SNAPSHOT.is_file(), f"Missing frozen model snapshot {SNAPSHOT}")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            snapshot = root / "altered.txt"
            snapshot.write_bytes(SNAPSHOT.read_bytes() + b"\n")
            assembled = assemble_uncalibrated_root(root / "assembled", snapshot=snapshot)

            preregistration = preregistered_document()
            model = preregistration["inputs"]["modelUnderTest"]
            model["files"] = [entry for entry in model["files"] if entry["path"] == MODEL_PATH]
            with self.assertRaisesRegex(vp.PreregError, re.escape(MODEL_PATH)):
                vp.verify_model_unchanged(preregistration, assembled)

    def test_assembled_root_contains_only_the_expected_files(self):
        self.assertTrue(SNAPSHOT.is_file(), f"Missing frozen model snapshot {SNAPSHOT}")
        self.assertTrue(UNCALIBRATED_VECTORS.is_file(), f"Missing frozen model vectors {UNCALIBRATED_VECTORS}")
        for include_live in (False, True):
            with self.subTest(include_live=include_live), tempfile.TemporaryDirectory() as directory:
                root = assemble_uncalibrated_root(directory, with_unchanged_live_files=include_live)
                expected = {MODEL_PATH: SNAPSHOT, VECTORS_PATH: UNCALIBRATED_VECTORS}
                if include_live:
                    expected.update({path: ROOT / path for path in UNCHANGED_LIVE_FILES})
                self.assertEqual(expected.keys(), {path.relative_to(root).as_posix()
                                                   for path in root.rglob("*") if path.is_file()})
                for path, source in expected.items():
                    self.assertEqual(source.read_bytes(), (root / path).read_bytes(), path)


class ImportGuardTests(unittest.TestCase):
    def test_scan_flags_references_and_ignores_exempt_paths(self):
        flagged = {
            "lib/data/sky.dart": "final path = 'scripts/frozen/model';",
            "config/settings.yaml": "model: astr_sky_uncalibrated_50784cd",
            "config/windows.json": r'"scripts\frozen\model"',
            "scripts/sky.py": "from frozen import model",
            "scripts/paths.py": 'model = Path("scripts") / "frozen" / name',
            "scripts/join.py": 'model = join("scripts", "frozen", name)',
        }
        exempt = {
            "scripts/test_x.py": "import frozen",
            "scripts/reproduce.py": "import frozen",
            "scripts/settings.py": 'status = {"frozen": 1}',
            "scripts/frozen/model.py": "import frozen",
            **{f"{parent}/source.py": "import frozen" for parent in (".git", ".planning", "data", "ui/node_modules")},
        }
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for path, contents in {**flagged, **exempt}.items():
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(contents, encoding="utf-8")
            self.assertEqual(sorted(flagged), frozen_references(root, allowed_paths=("scripts/reproduce.py",)))

    def test_live_sources_do_not_reference_the_frozen_snapshot(self):
        offending_paths = frozen_references(ROOT)
        self.assertEqual([], offending_paths,
                         f"Only tests and listed study reproduction paths may reference scripts/frozen: "
                         f"{', '.join(offending_paths)}")


if __name__ == "__main__":
    unittest.main()
