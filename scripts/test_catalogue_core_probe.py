#!/usr/bin/env python3
"""Output-path guards of scripts/catalogue_core_probe.py (nothing here writes into the repository).

Run: python3 scripts/test_catalogue_core_probe.py
"""

import json
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_core_probe as probe  # noqa: E402


class CorePathGuard(unittest.TestCase):
    def refused(self, path):
        with self.assertRaises(probe.ProbeError) as caught:
            probe.refuse_shipped_path(path)
        self.assertEqual(caught.exception.code, 2)

    def test_any_path_inside_the_repository_is_refused(self):
        for rel in ("docs/data/catalogue-id-ledger.jsonl", "scripts/catalogue_core_probe.py", "docs/next-steps.md",
                    ".planning/STATE.md", "android/app/build.gradle", "assets/db/astr.db", "new-file.db"):
            with self.subTest(rel):
                self.refused(probe.REPO / rel)

    def test_a_path_outside_the_repository_is_accepted_when_new_or_sqlite(self):
        with tempfile.TemporaryDirectory() as folder:
            probe.refuse_shipped_path(Path(folder) / "core.db")
            existing = Path(folder) / "old.db"
            connection = sqlite3.connect(existing)
            connection.execute("CREATE TABLE t (x)")
            connection.commit()
            connection.close()
            probe.refuse_shipped_path(existing)

    def test_an_existing_non_sqlite_file_is_never_replaced(self):
        with tempfile.TemporaryDirectory() as folder:
            note = Path(folder) / "notes.txt"
            note.write_text("irreplaceable", encoding="utf-8")
            self.refused(note)
            self.assertEqual(note.read_text(encoding="utf-8"), "irreplaceable")

    def test_a_directory_is_refused(self):
        with tempfile.TemporaryDirectory() as folder:
            self.refused(Path(folder))


class RecordPathGuard(unittest.TestCase):
    def refused(self, path, core):
        with self.assertRaises(probe.ProbeError):
            probe.refuse_record_path(path, core)

    def test_only_json_over_an_earlier_record_is_written(self):
        with tempfile.TemporaryDirectory() as folder:
            core = Path(folder) / "core.db"
            record = Path(folder) / "record.json"
            probe.refuse_record_path(record, core)  # new file
            record.write_text(json.dumps({"label": probe.LABEL}), encoding="utf-8")
            probe.refuse_record_path(record, core)  # an earlier record

    def test_other_files_are_never_overwritten(self):
        with tempfile.TemporaryDirectory() as folder:
            core = Path(folder) / "core.db"
            other = Path(folder) / "matrix.json"
            other.write_text(json.dumps({"label": "something else"}), encoding="utf-8")
            self.refused(other, core)
            garbage = Path(folder) / "garbage.json"
            garbage.write_text("not json", encoding="utf-8")
            self.refused(garbage, core)
            self.refused(Path(folder) / "ledger.jsonl", core)
            self.refused(Path(folder) / "core.db", Path(folder) / "core.db")
            self.assertEqual(other.read_text(encoding="utf-8"), json.dumps({"label": "something else"}))

    def test_the_default_record_is_accepted(self):
        probe.refuse_record_path(probe.DEFAULT_RECORD, Path("/tmp/astr-d0/astr-core-prototype.db"))


class EndToEnd(unittest.TestCase):
    def test_the_build_refuses_the_ledger_before_touching_anything(self):
        ledger = probe.REPO / "docs/data/catalogue-id-ledger.jsonl"
        before = ledger.read_bytes()
        with tempfile.TemporaryDirectory() as folder:
            code = probe.main(["--inputs", folder, "--core-out", str(ledger), "--record", str(Path(folder) / "r.json")])
        self.assertEqual(code, 2)
        self.assertEqual(ledger.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
