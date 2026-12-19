import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.join(HERE, "check_merge_order.py")
sys.path.insert(0, HERE)

import check_merge_order  # noqa: E402


def pr(number, state, merged_at):
    return {"number": number, "state": state, "mergedAt": merged_at}


def merged(number, when):
    return pr(number, "MERGED", when)


def run_cli(*payloads, raw=None):
    """Write each payload (or raw text) to a temp file and run the checker on them."""
    with tempfile.TemporaryDirectory() as tmp:
        paths = []
        for i, payload in enumerate(payloads):
            path = os.path.join(tmp, f"f{i}.json")
            with open(path, "w") as fh:
                fh.write(raw if raw is not None else json.dumps(payload))
            paths.append(path)
        return subprocess.run(
            [sys.executable, CHECKER] + paths, capture_output=True, text=True
        )


class MergeOrderTests(unittest.TestCase):
    def test_AC2_backend_merged_before_ios_passes(self):
        ok, msg = check_merge_order.check(
            merged(7, "2026-12-07T16:16:48Z"), merged(9, "2026-12-08T09:00:00Z")
        )
        self.assertTrue(ok, msg)
        self.assertIn("backend #7", msg)
        self.assertIn("ios #9", msg)

    def test_AC2_cli_backend_before_ios_exits_0_with_ok_line(self):
        p = run_cli(
            merged(7, "2026-12-07T16:16:48Z"), merged(9, "2026-12-08T09:00:00Z")
        )
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(p.stdout.startswith("AC2 OK: backend #7 merged"), p.stdout)

    def test_AC2_cli_ios_before_backend_exits_1_with_fail_line(self):
        p = run_cli(
            merged(7, "2026-12-09T09:00:00Z"), merged(9, "2026-12-08T09:00:00Z")
        )
        self.assertEqual(p.returncode, 1)
        self.assertTrue(p.stderr.startswith("AC2 FAIL:"), p.stderr)

    def test_AC2_ios_merged_before_backend_fails(self):
        ok, msg = check_merge_order.check(
            merged(7, "2026-12-09T09:00:00Z"), merged(9, "2026-12-08T09:00:00Z")
        )
        self.assertFalse(ok)
        self.assertIn("2026-12-09T09:00:00Z", msg)
        self.assertIn("2026-12-08T09:00:00Z", msg)

    def test_AC2_equal_merge_times_fail(self):
        ok, _ = check_merge_order.check(
            merged(7, "2026-12-08T09:00:00Z"), merged(9, "2026-12-08T09:00:00Z")
        )
        self.assertFalse(ok)

    def test_AC2_backend_open_fails(self):
        ok, msg = check_merge_order.check(pr(7, "OPEN", None), merged(9, "2026-12-08T09:00:00Z"))
        self.assertFalse(ok)
        self.assertIn("backend PR #7 is not merged", msg)

    def test_AC2_backend_closed_unmerged_fails(self):
        ok, msg = check_merge_order.check(pr(7, "CLOSED", ""), pr(9, "OPEN", None))
        self.assertFalse(ok)
        self.assertIn("backend PR #7 is not merged", msg)

    def test_AC2_ios_open_with_backend_merged_passes(self):
        ok, msg = check_merge_order.check(
            merged(7, "2026-12-07T16:16:48Z"), pr(9, "OPEN", None)
        )
        self.assertTrue(ok, msg)
        self.assertIn("still open", msg)

    def test_AC2_ios_closed_unmerged_fails(self):
        ok, msg = check_merge_order.check(
            merged(7, "2026-12-07T16:16:48Z"), pr(9, "CLOSED", None)
        )
        self.assertFalse(ok)
        self.assertIn("ios PR #9 was closed without merging", msg)

    def test_AC2_list_input_picks_the_merged_entry(self):
        backend = [pr(5, "CLOSED", None), merged(7, "2026-12-07T16:16:48Z")]
        ios = [pr(8, "OPEN", None), merged(9, "2026-12-08T09:00:00Z")]
        ok, msg = check_merge_order.check(backend, ios)
        self.assertTrue(ok, msg)
        self.assertIn("backend #7", msg)
        self.assertIn("ios #9", msg)

    def test_AC2_list_without_merged_entry_uses_first(self):
        ok, msg = check_merge_order.check(
            [pr(5, "OPEN", None), pr(6, "CLOSED", None)], [merged(9, "2026-12-08T09:00:00Z")]
        )
        self.assertFalse(ok)
        self.assertIn("backend PR #5 is not merged", msg)

    def test_AC2_empty_list_fails(self):
        ok, msg = check_merge_order.check([], [merged(9, "2026-12-08T09:00:00Z")])
        self.assertFalse(ok)
        self.assertIn("no backend PR found", msg)
        ok, msg = check_merge_order.check(merged(7, "2026-12-07T16:16:48Z"), [])
        self.assertFalse(ok)
        self.assertIn("no ios PR found", msg)

    def test_AC2_z_and_numeric_offsets_compare_by_instant(self):
        # 10:00+04:00 is 06:00Z, which is before 07:00Z.
        ok, msg = check_merge_order.check(
            merged(7, "2026-12-09T10:00:00+04:00"), merged(9, "2026-12-09T07:00:00Z")
        )
        self.assertTrue(ok, msg)
        ok, _ = check_merge_order.check(
            merged(7, "2026-12-09T07:00:00Z"), merged(9, "2026-12-09T10:00:00+04:00")
        )
        self.assertFalse(ok)
        ok, _ = check_merge_order.check(
            merged(7, "2026-12-09T07:00:00+00:00"), merged(9, "2026-12-09T07:00:00Z")
        )
        self.assertFalse(ok)

    def test_AC2_merged_pr_with_bad_merged_at_fails_cleanly(self):
        ok, msg = check_merge_order.check(merged(7, "not-a-date"), merged(9, "2026-12-08T09:00:00Z"))
        self.assertFalse(ok)
        self.assertIn("mergedAt", msg)
        ok, msg = check_merge_order.check(merged(7, None), merged(9, "2026-12-08T09:00:00Z"))
        self.assertFalse(ok)
        self.assertIn("mergedAt", msg)

    def test_AC2_bad_json_file_exits_2_without_traceback(self):
        p = run_cli({}, {}, raw="{not json")
        self.assertEqual(p.returncode, 2)
        self.assertTrue(p.stderr.strip())
        self.assertNotIn("Traceback", p.stderr)

    def test_AC2_missing_file_and_bad_usage_exit_2(self):
        p = subprocess.run(
            [sys.executable, CHECKER, "/nonexistent/a.json", "/nonexistent/b.json"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(p.returncode, 2)
        self.assertNotIn("Traceback", p.stderr)
        p = subprocess.run([sys.executable, CHECKER], capture_output=True, text=True)
        self.assertEqual(p.returncode, 2)
        self.assertNotIn("Traceback", p.stderr)

    def test_AC104_backend_merged_first_exits_0(self):
        # `gh pr list` prints a list, also when only one PR matches.
        backend = [merged(9, "2026-12-16T15:00:00Z")]
        for ios in (
            [pr(11, "OPEN", None)],
            [merged(11, "2026-12-16T16:00:00Z")],
        ):
            with self.subTest(ios=ios):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 0, p.stderr)
                self.assertIn("backend #9 merged 2026-12-16T15:00:00Z", p.stdout)

    def test_AC104_ios_merged_first_exits_1(self):
        ios = [merged(11, "2026-12-16T15:00:00Z")]
        for backend, reason in (
            ([merged(9, "2026-12-16T16:00:00Z")], "which is not before ios PR #11"),
            ([pr(9, "OPEN", None)], "backend PR #9 is not merged"),
        ):
            with self.subTest(backend=backend):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 1, p.stdout)
                self.assertIn(reason, p.stderr)

    def test_AC163_backend_merged_first_exits_0(self):
        backend = [merged(12, "2026-12-18T09:00:00Z")]
        for ios in ([pr(15, "OPEN", None)], [merged(15, "2026-12-18T10:00:00Z")]):
            with self.subTest(ios=ios):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 0, p.stderr)
                self.assertIn("backend #12 merged 2026-12-18T09:00:00Z before ios #15", p.stdout)

    def test_AC163_ios_merged_first_exits_1(self):
        ios = [merged(15, "2026-12-18T09:00:00Z")]
        for backend, reason in (
            ([merged(12, "2026-12-18T10:00:00Z")], "which is not before ios PR #15"),
            ([pr(12, "OPEN", None)], "backend PR #12 is not merged"),
        ):
            with self.subTest(backend=backend):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 1, p.stdout)
                self.assertIn(reason, p.stderr)

    def test_AC208_backend_merged_first_exits_0(self):
        backend = [merged(16, "2026-12-21T09:00:00Z")]
        for ios in ([pr(21, "OPEN", None)], [merged(21, "2026-12-21T10:00:00Z")]):
            with self.subTest(ios=ios):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 0, p.stderr)
                self.assertIn("backend #16 merged 2026-12-21T09:00:00Z before ios #21", p.stdout)

    def test_AC208_ios_merged_first_exits_1(self):
        ios = [merged(21, "2026-12-21T09:00:00Z")]
        for backend, reason in (
            ([merged(16, "2026-12-21T10:00:00Z")], "which is not before ios PR #21"),
            ([pr(16, "OPEN", None)], "backend PR #16 is not merged"),
        ):
            with self.subTest(backend=backend):
                p = run_cli(backend, ios)
                self.assertEqual(p.returncode, 1, p.stdout)
                self.assertIn(reason, p.stderr)


if __name__ == "__main__":
    unittest.main()
