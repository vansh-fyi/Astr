#!/usr/bin/env python3
"""Negative fixtures for scripts/catalogue_id_ledger.py --check.

Each case appends one hand-made redirect line (or several) to a copy of the real genesis ledger,
re-chains the hashes, and expects `check_ledger` to refuse it. Nothing here touches the repository
ledger: copies are written to a temporary directory.

Run: python3 scripts/test_catalogue_id_ledger.py
"""

import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_id_ledger as ledger  # noqa: E402


def genesis_ids(count):
    """The first `count` distinct minted ids of the repository ledger, in ledger order."""
    ids = []
    for line in ledger.read_ledger_bytes(ledger.LEDGER_PATH):
        record = json.loads(line)
        if record["kind"] == "mint" and record["id"] not in ids:
            ids.append(record["id"])
        if len(ids) == count:
            break
    return ids


def line(seq, prev, kind, object_id, target=(), **extra):
    record = {"id": object_id, "ns": "legacy_seed", "key": f"redirect-{seq}", "kind": kind, "seq": seq,
              "minted_in": ledger.MINTED_IN, "target": list(target), "fixture": False, "prev": prev}
    record.update(extra)
    return ledger.canonical_bytes(record)


class RedirectLineRules(unittest.TestCase):
    def check_with(self, extras):
        """Append `extras` (kind, id, target, extra-dict) to the genesis ledger and check the copy."""
        raw = ledger.read_ledger_bytes(ledger.LEDGER_PATH)
        prev = hashlib.sha256(raw[-1]).hexdigest()
        lines = list(raw)
        for kind, object_id, target, extra in extras:
            new = line(len(lines) + 1, prev, kind, object_id, target, **extra)
            lines.append(new)
            prev = hashlib.sha256(new).hexdigest()
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "ledger.jsonl"
            path.write_bytes(b"\n".join(lines) + b"\n")
            return ledger.check_ledger(path)

    def rejects(self, extras, fragment):
        with self.assertRaises(ledger.LedgerError) as caught:
            self.check_with(extras)
        self.assertIn(fragment, str(caught.exception))

    def test_well_formed_redirects_pass(self):
        a, b, c, d = genesis_ids(4)
        self.assertEqual(
            self.check_with([("merge", a, [b], {}), ("split", c, [a, d], {}), ("retire", d, [], {"reason": "gone"})]),
            49 + 3,
        )

    def test_merge_needs_exactly_one_target(self):
        a, b, c = genesis_ids(3)
        self.rejects([("merge", a, [], {})], "exactly one target")
        self.rejects([("merge", a, [b, c], {})], "exactly one target")

    def test_self_merge_is_rejected(self):
        a, = genesis_ids(1)
        self.rejects([("merge", a, [a], {})], "into itself")

    def test_split_needs_two_distinct_targets_without_itself(self):
        a, b = genesis_ids(2)
        self.rejects([("split", a, [b], {})], "at least two distinct")
        self.rejects([("split", a, [b, b], {})], "at least two distinct")
        self.rejects([("split", a, [a, b], {})], "own id")

    def test_retire_needs_a_reason_and_no_target(self):
        a, b = genesis_ids(2)
        self.rejects([("retire", a, [], {})], "non-empty reason")
        self.rejects([("retire", a, [], {"reason": "  "})], "non-empty reason")
        self.rejects([("retire", a, [b], {"reason": "gone"})], "no target")

    def test_an_id_carries_at_most_one_redirect(self):
        a, b, c = genesis_ids(3)
        self.rejects([("merge", a, [b], {}), ("merge", a, [c], {})], "already has a merge line")

    def test_merge_loops_are_rejected(self):
        a, b = genesis_ids(2)
        self.rejects([("merge", a, [b], {}), ("merge", b, [a], {})], "merge cycle")

    def test_merge_chain_cap_is_eight_hops_allowed_nine_fail(self):
        ids = genesis_ids(10)
        eight = [("merge", ids[i], [ids[i + 1]], {}) for i in range(8)]
        self.assertEqual(self.check_with(eight), 49 + 8)
        nine = [("merge", ids[i], [ids[i + 1]], {}) for i in range(9)]
        self.rejects(nine, "longer than 8 hops")

    def test_unminted_ids_are_rejected(self):
        a, = genesis_ids(1)
        unminted = ledger.encode_object_id(0, 12345)
        self.rejects([("merge", a, [unminted], {})], "unminted")


class HeadAnchor(unittest.TestCase):
    """The decision record's head hash anchors the genesis lines (the ledger only grows)."""

    def decisions(self, folder, **override):
        record = json.loads(ledger.DECISIONS_PATH.read_text(encoding="utf-8"))
        record.update(override)
        path = Path(folder) / "decisions.json"
        path.write_text(json.dumps(record), encoding="utf-8")
        return path

    def test_the_repository_ledger_matches_its_decision_record(self):
        raw = ledger.read_ledger_bytes(ledger.LEDGER_PATH)
        with tempfile.TemporaryDirectory() as folder:
            ledger.check_head_against_decisions(raw, self.decisions(folder))

    def test_a_rewritten_head_is_rejected(self):
        raw = ledger.read_ledger_bytes(ledger.LEDGER_PATH)
        with tempfile.TemporaryDirectory() as folder, self.assertRaises(ledger.LedgerError) as caught:
            ledger.check_head_against_decisions(raw, self.decisions(folder, ledger_head_sha256="0" * 64))
        self.assertIn("approved head hash", str(caught.exception))

    def test_a_shorter_ledger_is_rejected(self):
        raw = ledger.read_ledger_bytes(ledger.LEDGER_PATH)[:-1]
        with tempfile.TemporaryDirectory() as folder, self.assertRaises(ledger.LedgerError) as caught:
            ledger.check_head_against_decisions(raw, self.decisions(folder))
        self.assertIn("only grows", str(caught.exception))

    def test_appended_lines_keep_the_anchor(self):
        raw = ledger.read_ledger_bytes(ledger.LEDGER_PATH)
        with tempfile.TemporaryDirectory() as folder:
            ledger.check_head_against_decisions(raw + [b"{}"], self.decisions(folder))


class ExistingAssignments(unittest.TestCase):
    """A rerun never reshuffles IDs: an unreadable proposal is an error, not an empty map."""

    def test_missing_file_means_no_assignments(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertEqual(ledger.existing_assignments(Path(folder) / "none.jsonl"), {})

    def test_readable_proposal_keeps_its_ids(self):
        assignments = ledger.existing_assignments(ledger.LEDGER_PATH)
        self.assertEqual(assignments[("legacy_seed", "sun")], genesis_ids(1)[0])

    def test_truncated_or_blank_or_keyless_proposals_raise(self):
        good = ledger.LEDGER_PATH.read_bytes()
        bad = {
            "truncated": good[:-1] + b'{"id": ',  # last line cut short, no final newline
            "blank_line": good + b"\n",
            "missing_key": b'{"id":"x"}\n',
        }
        with tempfile.TemporaryDirectory() as folder:
            for name, data in bad.items():
                path = Path(folder) / f"{name}.jsonl"
                path.write_bytes(data)
                with self.subTest(name), self.assertRaises(ledger.LedgerError):
                    ledger.existing_assignments(path)


if __name__ == "__main__":
    unittest.main()
