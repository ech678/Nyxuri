import importlib.util
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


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
        self.assertIn("def _managed(main):", niri)
        self.assertIn("return main.parent / 'nyxuri'", niri)
        self.assertNotIn("main.parent / 'clavis'", niri)
        self.assertNotIn("legacy_expected", niri)
        self.assertNotIn("def legacy(", niri)
        self.assertNotIn("'qs', '-c', 'clavis'", niri)
        templates = self.read("scripts/theme/manage-matugen-templates.sh")
        self.assertIn('chmod --reference="$config_path" "$config_temp"', templates)

    def test_niri_config_lazy_xkb(self):
        niri_config = self.read("scripts/system/niri_config.py")
        self.assertIn("def xkb_library():", niri_config)
        self.assertNotIn("ctypes.CDLL('libxkbcommon.so.0')\n_xkb.xkb", niri_config)


    def test_lyrics_stale_generation_and_refresh_cache(self):
        service = self.read("services/media/LyricsService.qml")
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
