"""Offline unit tests for shell/scripts/dev/perf-snapshot.py."""

from __future__ import annotations

import importlib.util
import io
import json
import sys
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

from tests.utils import REPO_ROOT, TempEnv

SCRIPT = REPO_ROOT / "shell" / "scripts" / "dev" / "perf-snapshot.py"
SPEC = importlib.util.spec_from_file_location("perf_snapshot", SCRIPT)
perf_snapshot = importlib.util.module_from_spec(SPEC)
sys.modules["perf_snapshot"] = perf_snapshot
SPEC.loader.exec_module(perf_snapshot)


class TestPerfSnapshotParsers(unittest.TestCase):
    def test_parse_proc_status_and_smaps_rollup_and_maps(self):
        status = (
            "Name:\tqs\n"
            "VmHWM:\t 512000 kB\n"
            "VmRSS:\t 307200 kB\n"
            "RssAnon:\t 120000 kB\n"
            "RssFile:\t 150000 kB\n"
            "RssShmem:\t 37200 kB\n"
            "Threads:\t18\n"
        )
        parsed = perf_snapshot.parse_proc_status(status)
        self.assertEqual(parsed["rss_kb"], 307200)
        self.assertEqual(parsed["vm_hwm_kb"], 512000)
        self.assertEqual(parsed["rss_anon_kb"], 120000)
        self.assertEqual(parsed["rss_file_kb"], 150000)
        self.assertEqual(parsed["rss_shmem_kb"], 37200)
        self.assertEqual(parsed["threads"], 18)

        rollup = "Rss: 307200 kB\nPss: 260000 kB\nPss_Dirty: 140000 kB\nAnonHugePages: 0 kB\n"
        r = perf_snapshot.parse_smaps_rollup(rollup)
        self.assertEqual(r["pss_kb"], 260000)
        self.assertEqual(r["pss_dirty_kb"], 140000)
        self.assertEqual(r["anon_huge_pages_kb"], 0)

        maps = (
            "7f000-7f010 rw-s 00000000 00:01 1 /memfd:JSGCHeap:QtQml (deleted)\n"
            "7f020-7f030 r-xp 00000000 08:01 2 /usr/lib/libc.so.6\n"
            "7f040-7f050 rw-s 00000000 00:01 3 /memfd:JITCode:QtQml (deleted)\n"
        )
        self.assertEqual(perf_snapshot.count_deleted_memfd(maps), 2)

    def test_read_proc_snapshot_handles_missing_optional_files(self):
        with TempEnv() as env:
            pid_dir = env.home / "proc" / "4242"
            (pid_dir / "fd").mkdir(parents=True)
            (pid_dir / "fd" / "0").write_text("", encoding="utf-8")
            (pid_dir / "fd" / "1").write_text("", encoding="utf-8")
            (pid_dir / "status").write_text("VmRSS:\t 102400 kB\nThreads:\t6\n", encoding="utf-8")
            snap = perf_snapshot.read_proc_snapshot(4242, proc_root=env.home / "proc")
            self.assertTrue(snap["available"])
            self.assertEqual(snap["rss_kb"], 102400)
            self.assertEqual(snap["threads"], 6)
            self.assertEqual(snap["fd_count"], 2)
            self.assertIsNone(snap["pss_kb"])
            self.assertIsNone(snap["deleted_memfd_count"])

    def test_parse_qs_rs_memory_and_errors(self):
        mem = perf_snapshot.parse_qs_rs_memory(
            "Process RSS: 256.5 MiB\nOffscreen layers: 12.0 MiB\n"
        )
        self.assertTrue(mem["available"])
        self.assertIn("process_rss_kb", mem["summary_metrics"])
        self.assertIn("offscreen_layers_kb", mem["summary_metrics"])

        clean = perf_snapshot.parse_qs_rs_errors("No errors logged.\n")
        self.assertEqual(clean["total_count"], 0)
        self.assertEqual(clean["error_lines"], [])

        dirty = perf_snapshot.parse_qs_rs_errors("3x Binding loop detected for property width\nTypeError: null\n")
        self.assertEqual(dirty["total_count"], 4)
        self.assertEqual(len(dirty["error_lines"]), 2)


class TestPerfSnapshotCompareAndCli(unittest.TestCase):
    def _snap(self, pss_kb=200000, memfd=4, errs=0, tripped=0):
        return {
            "schema": 1,
            "git_sha": "abc123456789",
            "git_dirty": False,
            "runtime_bin": "/opt/qs-rs/bin/qs",
            "runtime_version": "qs-rs 0.1.25",
            "pid": 1234,
            "proc": {
                "rss_kb": pss_kb + 20000,
                "pss_kb": pss_kb,
                "pss_dirty_kb": pss_kb // 2,
                "rss_anon_kb": pss_kb // 2,
                "vm_hwm_kb": pss_kb + 40000,
                "threads": 10,
                "fd_count": 40,
                "deleted_memfd_count": memfd,
            },
            "qs_rs_errors": {"available": True, "total_count": errs, "error_lines": []},
            "shell_metrics": {"tripped_units": tripped, "fatal_log_count": 0},
        }

    def test_compare_passes_within_budget_and_flags_regressions(self):
        base = self._snap(pss_kb=200000, memfd=4, errs=0)
        ok = perf_snapshot.compare_snapshots(base, self._snap(pss_kb=210000, memfd=6, errs=0))
        self.assertTrue(ok["passed"])
        self.assertEqual(ok["regressions"], [])

        bad = perf_snapshot.compare_snapshots(base, self._snap(pss_kb=240000, memfd=20, errs=2, tripped=1))
        self.assertFalse(bad["passed"])
        self.assertEqual(len(bad["regressions"]), 4)

        missing = perf_snapshot.compare_snapshots({"proc": {}}, {"proc": {}})
        self.assertTrue(missing["passed"])

    def test_cli_compare_exit_codes(self):
        with TempEnv() as env:
            baseline = env.home / "base.json"
            out = env.home / "curr.json"
            baseline.write_text(json.dumps(self._snap(pss_kb=200000, memfd=4, errs=0)), encoding="utf-8")

            with patch.object(perf_snapshot, "collect_snapshot", return_value=self._snap(pss_kb=205000, memfd=5, errs=0)):
                buf = io.StringIO()
                with redirect_stdout(buf):
                    rc = perf_snapshot.main(["--compare", str(baseline), "--output", str(out), "--json"])
                self.assertEqual(rc, 0)
                self.assertTrue(out.is_file())
                self.assertTrue(json.loads(buf.getvalue())["comparison"]["passed"])

            with patch.object(perf_snapshot, "collect_snapshot", return_value=self._snap(pss_kb=250000, memfd=30, errs=1)):
                buf = io.StringIO()
                with redirect_stdout(buf):
                    rc = perf_snapshot.main(["--compare", str(baseline), "--json"])
                self.assertEqual(rc, 1)
                self.assertFalse(json.loads(buf.getvalue())["comparison"]["passed"])


if __name__ == "__main__":
    unittest.main()
