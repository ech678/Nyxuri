import json
import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from tests.utils import SHELL_DIR, TempEnv


class TestQsRsQmlCompatibility(unittest.TestCase):
    def test_no_declarative_parent_window_or_bare_start_system_move(self):
        parent_hits = []
        move_hits = []
        for path in sorted(SHELL_DIR.rglob("*.qml")):
            if "references" in path.parts:
                continue
            rel = str(path.relative_to(SHELL_DIR))
            text = path.read_text(encoding="utf-8", errors="ignore")
            for idx, line in enumerate(text.splitlines(), 1):
                stripped = line.strip()
                if stripped.startswith("//") or stripped.startswith("/*") or stripped.startswith("*"):
                    continue
                if re.match(r"parentWindow\s*:", stripped):
                    parent_hits.append(f"{rel}:{idx}: {stripped}")
                if "root.startSystemMove(" in stripped:
                    move_hits.append(f"{rel}:{idx}: {stripped}")
        self.assertEqual(parent_hits, [], f"declarative parentWindow binding breaks qs-rs: {parent_hits}")
        self.assertEqual(move_hits, [], f"bare root.startSystemMove() breaks qs-rs: {move_hits}")

    def test_window_compat_js_behavior(self):
        compat = SHELL_DIR / "commons" / "lib" / "WindowCompat.js"
        self.assertTrue(compat.is_file())
        source = compat.read_text(encoding="utf-8")
        self.assertTrue(source.startswith(".pragma library"))
        self.assertNotIn("import ", source)

        node = shutil.which("node")
        if not node:
            self.skipTest("node is not available")
        body = source.replace(".pragma library", "", 1)
        script = f"""
{body}
const results = {{}};
results.moveNull = startSystemMove(null);
let upstreamMoved = 0;
results.moveUpstream = startSystemMove({{ startSystemMove() {{ upstreamMoved++; return true; }} }});
results.upstreamMoved = upstreamMoved;
let backingMoved = 0;
results.moveBacking = startSystemMove({{ _backingWindow: {{ startSystemMove() {{ backingMoved++; return true; }} }} }});
results.backingMoved = backingMoved;
results.moveMissing = startSystemMove({{}});

const upWin = {{ parentWindow: null }};
const upParent = {{ id: "p" }};
results.parentUpstreamOk = syncTransientParent(upWin, upParent);
results.parentUpstreamSet = upWin.parentWindow === upParent;
syncTransientParent(upWin, null);
results.parentUpstreamCleared = upWin.parentWindow === null;

const rsBacking = {{ transientParent: null }};
const rsParentBacking = {{ tag: "parent" }};
const rsWin = {{ _backingWindow: rsBacking }};
const rsParent = {{ _backingWindow: rsParentBacking }};
results.parentRsOk = syncTransientParent(rsWin, rsParent);
results.parentRsSet = rsBacking.transientParent === rsParentBacking;
syncTransientParent(rsWin, null);
results.parentRsCleared = rsBacking.transientParent === null;

results.parentUnsupported = syncTransientParent({{}}, upParent);
console.log(JSON.stringify(results));
"""
        proc = subprocess.run([node, "-e", script], capture_output=True, text=True, check=False)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        data = json.loads(proc.stdout)
        self.assertFalse(data["moveNull"])
        self.assertTrue(data["moveUpstream"])
        self.assertEqual(data["upstreamMoved"], 1)
        self.assertTrue(data["moveBacking"])
        self.assertEqual(data["backingMoved"], 1)
        self.assertFalse(data["moveMissing"])
        self.assertTrue(data["parentUpstreamOk"])
        self.assertTrue(data["parentUpstreamSet"])
        self.assertTrue(data["parentUpstreamCleared"])
        self.assertTrue(data["parentRsOk"])
        self.assertTrue(data["parentRsSet"])
        self.assertTrue(data["parentRsCleared"])
        self.assertFalse(data["parentUnsupported"])

    def test_idle_inhibitor_service_probes_lazily_with_systemd_inhibit_fallback(self):
        src = (SHELL_DIR / "services" / "system" / "IdleInhibitorService.qml").read_text(encoding="utf-8")
        self.assertIn("import Quickshell.Io", src)
        self.assertIn("function _ensureNativeProbe()", src)
        self.assertIn("_ensureNativeProbe();", src)
        self.assertIn("!CompositorDriver.fullscreenActive", src)
        self.assertIn('"systemd-inhibit"', src)
        self.assertIn('"--what=idle"', src)
        self.assertIn("systemdInhibitProcess.running = false;", src)

    def test_compositor_blur_region_caches_transform_watcher_probe(self):
        src = (SHELL_DIR / "ui" / "effects" / "CompositorBlurRegion.qml").read_text(encoding="utf-8")
        self.assertIn("property bool _transformWatcherChecked: false", src)
        self.assertIn("property bool _transformWatcherSupported: true", src)
        self.assertIn("_transformWatcherChecked && !root._transformWatcherSupported", src)


class TestQsRsRuntimeResolution(unittest.TestCase):
    def setUp(self):
        self.ctx = TempEnv()
        self.ctx.__enter__()

    def tearDown(self):
        self.ctx.__exit__()

    def make_exec(self, path: Path) -> Path:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        path.chmod(0o755)
        return path

    def test_resolve_qs_bin_precedence_and_is_qs_rs_bin(self):
        from nyxuri.host import shell_paths

        home = self.ctx.home
        env_bin = self.make_exec(home / "custom-qs")
        opt_bin = self.make_exec(home / "opt" / "qs-rs" / "bin" / "qs")
        missing_opt = home / "missing" / "qs-rs" / "bin" / "qs"
        path_qs_rs = self.make_exec(home / "bin" / "qs-rs")
        path_qs = self.make_exec(home / "bin" / "qs")

        which_both = lambda name: str(path_qs_rs) if name == "qs-rs" else (str(path_qs) if name == "qs" else None)
        which_qs_only = lambda name: str(path_qs) if name == "qs" else None
        which_none = lambda _name: None

        # 1. QS_BIN wins over everything
        with patch.dict(os.environ, {"QS_BIN": str(env_bin)}):
            self.assertEqual(shell_paths.resolve_qs_bin(which=which_both, qs_rs_bin=opt_bin), str(env_bin))
        # 2. /opt/qs-rs/bin/qs wins over PATH qs-rs and qs
        with patch.dict(os.environ, {"QS_BIN": ""}):
            self.assertEqual(shell_paths.resolve_qs_bin(which=which_both, qs_rs_bin=opt_bin), str(opt_bin))
            # 3. PATH qs-rs wins over PATH qs
            self.assertEqual(shell_paths.resolve_qs_bin(which=which_both, qs_rs_bin=missing_opt), str(path_qs_rs))
            # 4. PATH qs fallback
            self.assertEqual(shell_paths.resolve_qs_bin(which=which_qs_only, qs_rs_bin=missing_opt), str(path_qs))
            # 5. None when nothing available
            self.assertIsNone(shell_paths.resolve_qs_bin(which=which_none, qs_rs_bin=missing_opt))

        self.assertTrue(shell_paths.is_qs_rs_bin(str(opt_bin)))
        self.assertTrue(shell_paths.is_qs_rs_bin(str(path_qs_rs)))
        self.assertFalse(shell_paths.is_qs_rs_bin(str(path_qs)))
        self.assertFalse(shell_paths.is_qs_rs_bin(None))

    def test_probe_running_shells_recognizes_qs_rs(self):
        from nyxuri.host import shell_paths

        real_read = Path.read_bytes
        cmdline = b"qs-rs\x00-p\x00" + str(SHELL_DIR).encode("utf-8") + b"\x00"
        ipc_cmdline = b"qs-rs\x00-p\x00" + str(SHELL_DIR).encode("utf-8") + b"\x00ipc\x00call\x00shell\x00status\x00"

        def fake_read(path):
            if str(path) == "/proc/99998/cmdline":
                return cmdline
            if str(path) == "/proc/99999/cmdline":
                return ipc_cmdline
            return real_read(path)

        with patch.object(
            shell_paths,
            "find_pids",
            side_effect=lambda pat: [99998, 99999] if pat == "qs-rs" else [],
        ), patch.object(Path, "read_bytes", fake_read):
            self.assertEqual(shell_paths.probe_running_shells(), [("nyxuri-shell", 99998)])

    def test_lock_snapshot_sh_honors_qs_bin_argv(self):
        script = SHELL_DIR / "plugins" / "lock" / "lock-snapshot.sh"
        argv_log = self.ctx.home / "argv.txt"
        stub = self.ctx.home / "stub-qs-rs"
        stub.write_text(
            "#!/usr/bin/env bash\n"
            f'printf "%s\\n" "$@" > "{argv_log}"\n'
            'printf "bmp" > "$NYXURI_SNAPSHOT_PATH"\n',
            encoding="utf-8",
        )
        stub.chmod(0o755)
        env = dict(os.environ, QS_BIN=str(stub), XDG_RUNTIME_DIR=str(self.ctx.home))
        proc = subprocess.run(
            ["bash", str(script), "DP-1"],
            input="release\n",
            text=True,
            capture_output=True,
            env=env,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        args = argv_log.read_text(encoding="utf-8").splitlines()
        self.assertEqual(args, ["--path", str(SHELL_DIR / "plugins" / "lock" / "LockSnapshot.qml")])

    def test_nyxuri_shell_resolve_qs_bin_honors_override(self):
        launcher = SHELL_DIR / "nyxuri-shell"
        stub = self.ctx.home / "custom-qs-rs"
        stub.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        stub.chmod(0o755)
        env = dict(os.environ, QS_BIN=str(stub), NYXURI_QSIPC_DISABLE="1")
        proc = subprocess.run(
            ["bash", "-c", f'source <(sed "/^ACTION=/,\\$d" "{launcher}") && resolve_qs_bin'],
            text=True,
            capture_output=True,
            env=env,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout.strip(), str(stub))

    def test_resolve_qs_bin_respects_patched_shutil_which(self):
        from nyxuri.host import shell_paths

        missing_opt = self.ctx.home / "missing-opt" / "qs"
        fake_qs_rs = self.make_exec(self.ctx.home / "patched" / "qs-rs")
        with patch.object(shell_paths, "QS_RS_DEFAULT_BIN", missing_opt), \
             patch("nyxuri.host.shell_paths.shutil.which", side_effect=lambda name: str(fake_qs_rs) if name == "qs-rs" else None), \
             patch.dict(os.environ, {"QS_BIN": ""}):
            self.assertEqual(shell_paths.resolve_qs_bin(), str(fake_qs_rs))

    def test_shell_services_recognize_qs_rs_runtime(self):
        updates_src = (SHELL_DIR / "services" / "system" / "UpdatesService.qml").read_text(encoding="utf-8")
        self.assertIn('"qs-rs-bin"', updates_src)
        self.assertIn('"qs-rs"', updates_src)

        registry_src = (SHELL_DIR / "services" / "PluginRegistry.qml").read_text(encoding="utf-8")
        self.assertIn("quickshell|qs|qs-rs)", registry_src)

        identity_src = (SHELL_DIR / "services" / "system" / "SystemIdentityService.qml").read_text(encoding="utf-8")
        self.assertIn('["/opt/qs-rs/bin/qs", "qs-rs", "quickshell"]', identity_src)


if __name__ == "__main__":
    unittest.main()
