from hashlib import sha256
from pathlib import Path
import unittest
from unittest.mock import Mock

import h3
import numpy as np

from zone_release_compare import compare, compare_pair, spot_check, strata_sample, verify_object
from zone_release_format import REC_V1


class ComparisonTest(unittest.TestCase):
    def setUp(self):
        self.cell = h3.latlng_to_cell(1, 1, 8)
        self.row = {"h3": self.cell, "kind": "stored-3", "radiance": 1.25, "sqm": 20.25}
        self.bare = {"h3": self.cell, "bortle": 3, "ratio": 1.25, "sqm": 20.25}
        self.versioned = {
            "h3": self.cell, "release": "legacy-unversioned", "schemaVersion": 2,
            "modelVersion": "astr-zone-legacy-thresholds-2", "coverage": "inside",
            "implicit": False, "zone": 3, "radiance": 1.25, "sqm": 20.25, "r": None,
        }

    def test_sample_is_reproducible_and_stratified(self):
        anchors = [h3.latlng_to_cell(lat, 20, 8) for lat in range(-40, 40, 3)]
        neighbours = {int(cell, 16) for anchor in anchors for cell in h3.grid_ring(anchor, 1)}
        records = np.zeros(len(neighbours), dtype=REC_V1)
        records["h3"] = sorted(neighbours)
        records["zone"] = 2
        coverage = {"latMin": -65, "latMax": 75}
        first = strata_sample(records, coverage, 123)
        self.assertEqual(first, strata_sample(records, coverage, 123))
        self.assertEqual(sum(row["kind"] == "stored-2" for row in first), 22)
        self.assertEqual(sum(row["kind"] == "absent" for row in first), 20)
        self.assertEqual(sum(row["kind"] == "outside" for row in first), 5)

    def test_equivalence_and_halfway(self):
        self.assertEqual(compare_pair(self.row, 200, self.bare, 200, self.versioned), "equal")
        raw = float(np.float32(1.255))
        bare = {**self.bare, "ratio": 1.26}
        versioned = {**self.versioned, "radiance": 1.255}
        self.assertEqual(compare_pair({**self.row, "radiance": raw}, 200, bare, 200, versioned), "halfway")
        self.assertEqual(compare_pair(self.row, 503, self.bare, 200, self.versioned), "mismatch")

    def test_budget_confirmation_and_only_zone_urls(self):
        session = Mock()
        for confirm, budget in ((False, 500), (True, 1)):
            with self.assertRaises(ValueError):
                compare(session, "https://worker.test", [self.row], budget, confirm=confirm)
        session.get.assert_not_called()
        session.get.side_effect = [
            Mock(status_code=200, json=lambda: self.bare),
            Mock(status_code=200, json=lambda: self.versioned),
        ]
        result = compare(session, "https://worker.test", [self.row], 2, confirm=True)
        self.assertEqual(result["counts"]["workerRequests"], 2)
        self.assertEqual(result["verdict"], "identical")
        for call in session.get.call_args_list:
            self.assertEqual(call.args[0], f"https://worker.test/zone/{self.cell}")
            self.assertFalse(call.kwargs["allow_redirects"])
        source = Path(__file__).with_name("zone_release_compare.py").read_text()
        self.assertNotIn("/health", source)
        self.assertNotIn("/stats", source)

    def test_spot_checks_count_traffic_and_refuse_a_repeat(self):
        session = Mock()
        session.get.return_value = Mock(status_code=200, json=lambda: self.bare)
        evidence = {"seed": 14, "sample": [self.row], "verdict": "identical",
                    "counts": {"workerRequests": 2, "classB": 1}}
        checked = spot_check(session, "https://worker.test", evidence, 500)
        self.assertEqual(checked["spotCheck"]["status"], "passed")
        self.assertEqual(checked["counts"]["workerRequests"], 3)
        self.assertEqual(checked["counts"]["classB"], 2)
        with self.assertRaises(ValueError):
            spot_check(session, "https://worker.test", checked, 500)
        session.get.assert_called_once()

    def test_verifies_one_stream_and_closes_the_body(self):
        service = Mock()
        stream = Mock()
        stream.iter_chunks.return_value = [b"one", b"two"]
        service.head_object.return_value = {"ContentLength": 6, "ETag": '"test"'}
        service.get_object.return_value = {"Body": stream, "ETag": '"test"'}
        self.assertEqual(verify_object(service, "test", "zones.db", 6, sha256(b"onetwo").hexdigest()), "test")
        service.head_object.assert_called_once()
        service.get_object.assert_called_once_with(Bucket="test", Key="zones.db", IfMatch='"test"')
        stream.close.assert_called_once()
        with self.assertRaises(ValueError):
            verify_object(service, "test", "zones.db", 6, "bad sha")


if __name__ == "__main__":
    unittest.main()
