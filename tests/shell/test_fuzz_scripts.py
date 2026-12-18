import importlib.util
import os
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "shell"


class MigrateConfigTest(unittest.TestCase):
    def test_migration_preserves_mode_and_symlink(self):
        script = SHELL / "scripts" / "system" / "migrate_config.py"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            config_dir = root / "config"
            config_dir.mkdir()
            config = config_dir / "config.toml"
            config.write_text("[keystone]\nfoo = 1\n", encoding="utf-8")
            config.chmod(0o600)
            result = subprocess.run(
                [sys.executable, str(script), "--config-dir", str(config_dir)],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(stat.S_IMODE(config.stat().st_mode), 0o600)
            self.assertIn("[island]", config.read_text(encoding="utf-8"))

            link_dir = root / "linked"
            link_dir.mkdir()
            real = link_dir / "real.toml"
            real.write_text("[keystone]\nbar = 2\n", encoding="utf-8")
            real.chmod(0o640)
            link = link_dir / "config.toml"
            link.symlink_to("real.toml")
            result = subprocess.run(
                [sys.executable, str(script), "--config-dir", str(link_dir)],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(link.is_symlink())
            self.assertEqual(stat.S_IMODE(real.stat().st_mode), 0o640)
            self.assertIn("[island]", real.read_text(encoding="utf-8"))


class CalculatorBackendTest(unittest.TestCase):
    def test_complex_result_returns_json_error(self):
        backend = SHELL / "scripts" / "system" / "nyxuri-shell-backend.py"
        for expression in ("(-1)**0.5", "(-8)**(1/3)"):
            result = subprocess.run(
                [sys.executable, str(backend), "tool", "calculator", "--expression", expression],
                capture_output=True,
                text=True,
                timeout=15,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stderr, "")
            self.assertIn('"ok":false', result.stdout)
            self.assertIn('"invalid_expression"', result.stdout)


class ScriptHardeningRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_backend_and_media_script_hardening(self):
        backend = self.read("scripts/system/nyxuri-shell-backend.py")
        self.assertIn('if (data.startswith(b"GIF87a") or data.startswith(b"GIF89a")) and len(data) >= 10:', backend)
        self.assertIn('errors="replace"', backend)
        self.assertIn("isinstance(data, dict)", backend)
        self.assertIn("cliphist_restore_failed", backend)
        self.assertIn("cliphist_delete_failed", backend)
        self.assertIn("cliphist_clear_failed", backend)
        self.assertIn("isinstance(node.value, bool)", backend)
        self.assertIn("invalid_arguments", backend)
        kugou = self.read("scripts/media/kugou_lyrics.py")
        self.assertIn("matched_by_hash", kugou)
        self.assertIn("deadline", kugou)
        self.assertIn("tempfile.mkstemp", kugou)
        self.assertIn("isinstance(payload, dict)", kugou)
        cover = self.read("scripts/media/fetch_cover.py")
        self.assertIn("redirects < 3", cover)
        self.assertIn("temporary = Path(temporary_name)", cover)
        self.assertIn("candidate.suffix not in {ext for _, ext in _MAGIC}", cover)
        preview = self.read("scripts/system/display_preview.py")
        self.assertIn("abs(wanted['refresh'] - got['refresh']) > 0.001", preview)
        niri = self.read("scripts/system/niri_config.py")
        self.assertIn("def _managed(main, migrate=True):", niri)
        self.assertIn("_managed(main, migrate=False)", niri)
        migrate = self.read("scripts/system/migrate_config.py")
        migrate_main = migrate[migrate.index("def main():"):]
        self.assertLess(migrate_main.index("if args.check:"), migrate_main.index("migrate_island_section("))
        templates = self.read("scripts/theme/manage-matugen-templates.sh")
        self.assertIn('chmod --reference="$config_path" "$config_temp"', templates)

    def test_niri_config_lazy_xkb(self):
        niri_config = self.read("scripts/system/niri_config.py")
        self.assertIn("def xkb_library():", niri_config)
        self.assertNotIn("ctypes.CDLL('libxkbcommon.so.0')\n_xkb.xkb", niri_config)


    def test_lyrics_stale_generation_and_refresh_cache(self):
        service = self.read("services/LyricsService.qml")
        self.assertIn("requestGeneration", service)
        self.assertIn("requestKey", service)
        self.assertIn("function startFetch(request)", service)
        self.assertIn("_pendingFetch", service)
        self.assertIn("onLyricSourceChanged", service)
        self.assertIn('args.push("--refresh")', service)
        script = self.read("scripts/media/kugou_lyrics.py")
        self.assertIn("def cache_path(title: str, artist: str, source_pref: str = \"kugou\")", script)
        self.assertIn('material += f"_{source_pref}"', script)

    def test_display_preview_and_cover_cache_regressions(self):
        import importlib.util
        system_dir = str(SHELL / "scripts" / "system")
        if system_dir not in sys.path:
            sys.path.insert(0, system_dir)
        spec = importlib.util.spec_from_file_location("dp_regress", SHELL / "scripts/system/display_preview.py")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        live = {
            "current_mode": 0,
            "modes": [{"width": 1920, "height": 1080, "refresh_rate": 60000}],
            "logical": {"scale": 1, "x": 0, "y": 0, "transform": "Normal"},
            "vrr_enabled": False,
        }
        for mode in ("1920x1080@60", "1920x1080@60.0", "1920x1080@60.000"):
            self.assertTrue(module.verified({"enabled": True, "mode": mode}, live), mode)
        self.assertFalse(module.verified({"enabled": True, "mode": "1920x1080@59.9"}, live))
        cover = importlib.util.spec_from_file_location("fc_regress", SHELL / "scripts/media/fetch_cover.py")
        fc = importlib.util.module_from_spec(cover)
        cover.loader.exec_module(fc)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "abc.part").write_bytes(b"partial")
            self.assertIsNone(fc.find_cached(root, "abc"))
            (root / "abc.png").write_bytes(b"png")
            self.assertEqual(fc.find_cached(root, "abc").name, "abc.png")


if __name__ == "__main__":
    unittest.main()
