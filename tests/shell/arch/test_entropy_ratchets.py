"""Permanent anti-entropy ratchets locking the 16-Pillar Shell & repo invariants."""

from __future__ import annotations

import collections
import re
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, SHELL_DIR

_EXCLUDED_PARTS = {"references", "vendor", "archive", "__pycache__"}
_ALLOWED_DUP_BASENAMES = {"Driver.qml", "IconButton.qml", "StateLayer.qml", "WeatherCard.qml"}


def _live_shell_files(*suffixes: str) -> list[Path]:
    out: list[Path] = []
    for path in sorted(SHELL_DIR.rglob("*")):
        if not path.is_file():
            continue
        if _EXCLUDED_PARTS & set(path.relative_to(SHELL_DIR).parts):
            continue
        if not suffixes or path.suffix in suffixes:
            out.append(path)
    return out


def _flat_count(directory: Path) -> int:
    return sum(1 for p in directory.iterdir() if p.is_file() and p.suffix in (".qml", ".js"))


class TestShellEntropyRatchets(unittest.TestCase):
    def test_protocol_spec_single_source_in_sync(self):
        proc = subprocess.run(
            [sys.executable, "-m", "nyxuri.deploy.protocol_spec", "--check"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_flat_directory_file_ceilings(self):
        # +1 for KeepWarm.qml (shared TTL retention helper used by Clipboard/Launcher/Settings hosts)
        self.assertLessEqual(_flat_count(SHELL_DIR / "services"), 38)
        self.assertLessEqual(_flat_count(SHELL_DIR / "commons"), 18)
        self.assertLessEqual(_flat_count(SHELL_DIR / "ui"), 13)
        for plugin_dir in sorted((SHELL_DIR / "plugins").iterdir()):
            if plugin_dir.is_dir():
                self.assertLessEqual(
                    _flat_count(plugin_dir), 22,
                    f"shell/plugins/{plugin_dir.name}/ exceeds flat file ceiling",
                )

    def test_commons_purity_no_timers(self):
        offenders = [
            p.relative_to(SHELL_DIR).as_posix()
            for p in sorted((SHELL_DIR / "commons").rglob("*.qml"))
            if "Timer {" in p.read_text(encoding="utf-8")
        ]
        self.assertEqual(offenders, [], f"Illegal Timer in shell/commons/: {offenders}")

    def test_no_elapsed_timer_and_no_non_weather_empty_catch(self):
        empty_catch_re = re.compile(r"catch\s*(?:\([^)]*\))?\s*\{\s*\}")
        elapsed_hits = []
        catch_hits = []
        for path in _live_shell_files(".qml", ".js"):
            rel = path.relative_to(SHELL_DIR).as_posix()
            text = path.read_text(encoding="utf-8", errors="ignore")
            if "ElapsedTimer" in text:
                elapsed_hits.append(rel)
            if "weather" in rel.lower():
                continue
            if empty_catch_re.search(text):
                catch_hits.append(rel)
        self.assertEqual(elapsed_hits, [], f"ElapsedTimer reintroduced: {elapsed_hits}")
        self.assertEqual(catch_hits, [], f"Empty catch block reintroduced: {catch_hits}")

    def test_deep_relative_import_ceiling(self):
        deep_hits = []
        for path in _live_shell_files(".qml", ".js"):
            rel = path.relative_to(SHELL_DIR).as_posix()
            for idx, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
                if "../../../" in line:
                    deep_hits.append(f"{rel}:{idx}:{line.strip()}")
        self.assertLessEqual(len(deep_hits), 4, f"Deep ../../../ imports grew: {deep_hits}")

    def test_duplicate_basenames_restricted_to_whitelist(self):
        by_name: dict[str, list[str]] = collections.defaultdict(list)
        for path in _live_shell_files(".qml", ".js"):
            by_name[path.name].append(path.relative_to(SHELL_DIR).as_posix())
        unexpected = {
            name: paths for name, paths in by_name.items()
            if len(paths) > 1 and name not in _ALLOWED_DUP_BASENAMES
        }
        self.assertEqual(unexpected, {}, f"Unexpected duplicate basenames: {unexpected}")

    def test_shellcheck_zero_warnings(self):
        if not shutil.which("shellcheck"):
            self.skipTest("shellcheck is not installed")
        scripts = (
            sorted((SHELL_DIR / "scripts").glob("*/*.sh"))
            + sorted((REPO_ROOT / "nyxuri" / "scripts").glob("*.sh"))
            + sorted((REPO_ROOT / "plugins").glob("*/scripts/*.sh"))
        )
        proc = subprocess.run(
            ["shellcheck", "-f", "gcc", *(str(p) for p in scripts)],
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(proc.returncode, 0, f"shellcheck warnings:\n{proc.stdout}{proc.stderr}")

    def test_tests_private_touch_ratchet(self):
        pattern = re.compile(r"\._[a-zA-Z]")
        total = 0
        for path in sorted((REPO_ROOT / "tests").rglob("*.py")):
            if "__pycache__" in path.parts:
                continue
            total += sum(1 for ln in path.read_text(encoding="utf-8", errors="ignore").splitlines() if pattern.search(ln))
        self.assertLessEqual(total, 2175, f"tests/ ._private touch count grew: {total}")


if __name__ == "__main__":
    unittest.main()
