import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest

import measure_r2_range_billing as billing


class FakeR2:
    def __init__(self, fail_at=None):
        self.calls = []
        self.fail_at = fail_at

    def get_object(self, **request):
        self.calls.append(request)
        if self.fail_at == len(self.calls):
            raise RuntimeError("simulated failure")
        return {"Body": io.BytesIO(b"\0" * billing.BLOCK_BYTES)}


class RangedReadBillingTest(unittest.TestCase):
    def run_cli(self, args, client=None):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(io.StringIO()):
            def make_client():
                self.assertIsNotNone(client, "An offline mode must never initialise a client")
                return client

            code = billing.main(args, make_client=make_client)
        return code, output.getvalue()

    def test_dry_run_and_default_never_initialise_r2(self):
        for args in ([], ["--dry-run"]):
            code, text = self.run_cli(args)
            self.assertEqual(code, 0)
            self.assertIn("50 planned reads", text)

    def test_cap_and_object_key_enforced(self):
        for args in (["--reads", "51"], ["--reads", "0"], ["--key", "other.db"]):
            with self.assertRaises(SystemExit) as error:
                self.run_cli(["--confirm", *args])
            self.assertEqual(error.exception.code, 2)

    def test_confirmed_calls_cover_aligned_complete_blocks(self):
        client = FakeR2()
        code, receipt = self.run_cli(["--confirm", "--reads", "3"], client)
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(receipt)["reads"], 3)
        self.assertEqual(len(client.calls), 3)
        for call in client.calls:
            self.assertEqual(call["Key"], "zones.db")
            first, last = map(int, call["Range"].removeprefix("bytes=").split("-"))
            self.assertEqual((first - 16) % 20480, 0)
            self.assertEqual(last - first + 1, 20480)
        self.assertEqual(client.calls[0]["Range"], "bytes=16-20495")
        self.assertEqual(len({call["Range"] for call in client.calls}), 3)

    def test_failed_read_stops_and_counts_the_attempt(self):
        client = FakeR2(fail_at=2)
        code, receipt = self.run_cli(["--confirm", "--reads", "3"], client)
        self.assertEqual(code, 1)
        self.assertEqual(len(client.calls), 2)
        self.assertEqual(json.loads(receipt)["status"], "failed")
        self.assertEqual(json.loads(receipt)["reads"], 2)

    def test_record_only_changes_range_billing(self):
        with tempfile.TemporaryDirectory() as tmp:
            budget = Path(tmp) / "budget.json"
            receipt = Path(tmp) / "receipt.json"
            budget.write_text('{"limit": 10, "rangeBilling": {"status": "not-measured"}}')
            _, result = self.run_cli(["--confirm", "--reads", "1"], FakeR2())
            receipt.write_text(result)
            code, _ = self.run_cli([
                "--record", str(budget), "--receipt", str(receipt),
                "--class-b-before", "20", "--class-b-after", "21",
            ])
            self.assertEqual(code, 0)
            saved = json.loads(budget.read_text())
            self.assertEqual(saved["limit"], 10)
            self.assertEqual(saved["rangeBilling"]["classBDelta"], 1)
            self.assertTrue(saved["rangeBilling"]["billedAsOnePerRead"])

    def test_runner_addresses_only_the_r2_s3_service(self):
        text = Path(billing.__file__).read_text(encoding="utf-8")
        self.assertIn(".r2.cloudflarestorage.com", text)
        self.assertNotIn("workers.dev", text)


if __name__ == "__main__":
    unittest.main(verbosity=2)
