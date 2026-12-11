import json
import os
import stat
import subprocess
import sys
import tempfile
import time
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")
BACKEND = os.path.join(SHELL, "scripts", "system", "nyxuri-shell-backend.py")


def run_backend(args, env=None, timeout=20):
    return subprocess.run(
        [sys.executable, BACKEND, *args],
        capture_output=True, text=True, timeout=timeout, env=env or os.environ.copy(),
    )


def parse_json(result):
    return json.loads(result.stdout)


def write_executable(path, content):
    from pathlib import Path
    path = Path(path)
    path.write_text(content, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


class BackendPathContract(unittest.TestCase):
    def test_paths_default_to_in_tree_backend(self):
        with open(os.path.join(SHELL, "services", "Paths.qml"), "r", encoding="utf-8") as handle:
            content = handle.read()
        self.assertIn("shellBackend: systemScriptsDir + \"/nyxuri-shell-backend.py\"", content)
        self.assertIn("root.absoluteEnvironment(\"NYXURI_KEY\") || root.shellBackend", content)
        self.assertNotIn('|| "key"', content)

    def test_backend_is_executable_with_shebang(self):
        self.assertTrue(os.path.isfile(BACKEND))
        self.assertTrue(os.access(BACKEND, os.X_OK))
        with open(BACKEND, "r", encoding="utf-8") as handle:
            self.assertTrue(handle.readline().startswith("#!/usr/bin/env python3"))


class SysmonBackend(unittest.TestCase):
    def test_system_identity(self):
        result = run_backend(["sysmon", "system", "--format", "json"])
        self.assertEqual(result.returncode, 0, result.stderr)
        system = parse_json(result)["system"]
        for key in ("systemUser", "hostName", "kernel", "architecture", "cpuModelName",
                    "logicalCpuCount", "bootTimeMs", "distroId", "osName"):
            self.assertIn(key, system)
        self.assertGreater(system["logicalCpuCount"], 0)

    def test_stream_emits_valid_snapshots(self):
        proc = subprocess.Popen(
            [sys.executable, BACKEND, "sysmon", "stream", "--format", "jsonl",
             "--interval", "200", "--modules", "cpu,memory,disk,network"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        try:
            lines = [proc.stdout.readline().strip() for _ in range(2)]
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
        lines = [line for line in lines if line]
        self.assertGreaterEqual(len(lines), 2)
        for line in lines[:2]:
            snapshot = json.loads(line)
            self.assertEqual(snapshot["schemaVersion"], 1)
            self.assertIn("timestampMs", snapshot)
            self.assertIn("sequence", snapshot)
            self.assertIn("intervalMs", snapshot)
            self.assertIn("cpu", snapshot)
            self.assertIn("memory", snapshot)
            self.assertIn("disks", snapshot)
            self.assertIn("network", snapshot)
            self.assertIn("errors", snapshot)
            self.assertGreaterEqual(snapshot["cpu"]["usagePercent"], 0)
            self.assertLessEqual(snapshot["cpu"]["usagePercent"], 100)
            self.assertGreater(snapshot["memory"]["totalBytes"], 0)


class FileBackend(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.home = os.path.join(self.root, "home")
        self.bin = os.path.join(self.root, "bin")
        os.makedirs(self.home)
        os.makedirs(self.bin)
        with open(os.path.join(self.home, "needle-document.txt"), "w", encoding="utf-8") as handle:
            handle.write("hello")
        os.makedirs(os.path.join(self.home, "needle-folder"))
        self.log = os.path.join(self.root, "open.log")
        write_executable(os.path.join(self.bin, "xdg-open"), "#!/bin/sh\nprintf '%s\\n' \"$1\" >> \"$OPEN_LOG\"\n")
        self.env = {
            **os.environ,
            "HOME": self.home,
            "PATH": self.bin + os.pathsep + os.environ.get("PATH", ""),
            "OPEN_LOG": self.log,
            "XDG_STATE_HOME": os.path.join(self.root, "state"),
            "XDG_CACHE_HOME": os.path.join(self.root, "cache"),
        }

    def tearDown(self):
        self.tmp.cleanup()

    def test_status(self):
        result = run_backend(["file", "status", "--format", "json"], env=self.env)
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = parse_json(result)
        self.assertEqual(payload["command"], "file.status")
        self.assertTrue(payload["ok"])
        self.assertTrue(payload["capabilities"]["search"])

    def test_search_and_open(self):
        result = run_backend(["file", "search", "--format", "json", "--limit", "50", "--", "needle"],
                             env=self.env)
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = parse_json(result)
        self.assertEqual(payload["command"], "file.search")
        self.assertTrue(payload["ok"])
        self.assertTrue(payload["entries"])
        for entry in payload["entries"]:
            self.assertTrue(entry["path"].startswith("/"))
            self.assertIn(entry["kind"], ("file", "directory", "symlink"))
        document = os.path.join(self.home, "needle-document.txt")
        action = run_backend(["file", "open", document, "--format", "json"], env=self.env)
        self.assertEqual(action.returncode, 0, action.stderr)
        opened = parse_json(action)
        self.assertTrue(opened["ok"])
        self.assertTrue(opened["fileExists"])
        self.assertEqual(opened["mode"], "open")


class ClipboardBackend(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        self.bin = os.path.join(self.root, "bin")
        os.makedirs(self.bin)
        self.log = os.path.join(self.root, "clip.log")
        self.env = {
            **os.environ,
            "HOME": self.root,
            "PATH": self.bin + os.pathsep + os.environ.get("PATH", ""),
            "CLIP_LOG": self.log,
            "XDG_STATE_HOME": os.path.join(self.root, "state"),
            "XDG_CACHE_HOME": os.path.join(self.root, "cache"),
        }
        write_executable(os.path.join(self.bin, "wl-paste"), "#!/bin/sh\nexit 0\n")
        write_executable(os.path.join(self.bin, "wl-copy"), "#!/bin/sh\ncat >> \"$CLIP_LOG\"\n")
        write_executable(os.path.join(self.bin, "cliphist"), """#!/bin/sh
case "$1" in
  list) printf '1\\tHello\\n2\\tSecond\\n' ;;
  decode) case "$2" in 1) printf 'Hello world';; 2) printf 'Second entry';; esac ;;
  delete) cat >> "$CLIP_LOG"; echo DELETE >> "$CLIP_LOG" ;;
  wipe) echo WIPE >> "$CLIP_LOG" ;;
esac
""")

    def tearDown(self):
        self.tmp.cleanup()

    def test_list_config_inspect_restore_delete_clear(self):
        listing = run_backend(["clipboard", "list", "--format", "json", "--limit", "10"], env=self.env)
        self.assertEqual(listing.returncode, 0, listing.stderr)
        payload = parse_json(listing)
        self.assertEqual(payload["command"], "clipboard.list")
        self.assertTrue(payload["ok"])
        self.assertTrue(payload["available"])
        self.assertTrue(all(payload["capabilities"].values()))
        self.assertEqual(len(payload["entries"]), 2)
        first = payload["entries"][0]
        self.assertEqual(first["id"], "1")
        self.assertEqual(first["payloadKind"], "text")
        self.assertIn("Hello", first["preview"])
        self.assertTrue(first["restorable"])

        config = run_backend(["clipboard", "config", "--format", "json", "--max-items", "300"], env=self.env)
        self.assertEqual(config.returncode, 0, config.stderr)
        self.assertEqual(parse_json(config)["maxItems"], 300)

        inspect = run_backend(["clipboard", "inspect", "1", "--format", "json"], env=self.env)
        self.assertEqual(inspect.returncode, 0, inspect.stderr)
        inspected = parse_json(inspect)
        self.assertEqual(inspected["command"], "clipboard.inspect")
        self.assertEqual(inspected["id"], "1")
        self.assertIn("Hello", inspected["preview"])

        restore = run_backend(["clipboard", "restore", "1", "--format", "json"], env=self.env)
        self.assertEqual(restore.returncode, 0, restore.stderr)
        self.assertTrue(parse_json(restore)["ok"])
        self.assertIn("Hello world", open(self.log, encoding="utf-8").read())

        remove = run_backend(["clipboard", "delete", "1", "--format", "json"], env=self.env)
        self.assertEqual(remove.returncode, 0, remove.stderr)
        clear = run_backend(["clipboard", "clear", "--format", "json"], env=self.env)
        self.assertEqual(clear.returncode, 0, clear.stderr)
        log = open(self.log, encoding="utf-8").read()
        self.assertIn("DELETE", log)
        self.assertIn("WIPE", log)

    def test_missing_cliphist_is_a_reported_capability_gap(self):
        env = {**self.env, "PATH": os.path.join(self.root, "empty-bin")}
        os.makedirs(env["PATH"])
        listing = run_backend(["clipboard", "list", "--format", "json"], env=env)
        self.assertEqual(listing.returncode, 0, listing.stderr)
        payload = parse_json(listing)
        self.assertFalse(payload["dependencies"]["cliphist"])
        self.assertFalse(payload["available"])
        self.assertEqual(payload["entries"], [])


class ToolBackend(unittest.TestCase):
    def test_status_calculator_and_invalid_expression(self):
        status = run_backend(["tool", "status"])
        self.assertEqual(status.returncode, 0, status.stderr)
        self.assertTrue(parse_json(status)["capabilities"]["calculator"])

        calc = run_backend(["tool", "calculator", "--expression=2+2*3"])
        self.assertEqual(calc.returncode, 0, calc.stderr)
        payload = parse_json(calc)
        self.assertEqual(payload["state"], "valid")
        self.assertEqual(payload["answer"], "8")

        bad = run_backend(["tool", "calculator", "--expression=__import__('os')"])
        self.assertNotEqual(bad.returncode, 0)
        self.assertEqual(parse_json(bad)["state"], "error")
        self.assertEqual(parse_json(bad)["error"]["code"], "invalid_expression")


if __name__ == "__main__":
    unittest.main()
