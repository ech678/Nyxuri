import importlib.util
import os
import shutil
import struct
import subprocess
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

from tests.utils import REPO_ROOT, TempEnv

SCRIPT_PATH = REPO_ROOT / "shell" / "scripts" / "system" / "wallpaper-thumbs.py"


def _load_module():
    spec = importlib.util.spec_from_file_location("wallpaper_thumbs", SCRIPT_PATH)
    mod = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(mod)
    return mod


def _write_tiny_png(path: Path, width: int = 8, height: int = 6) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = b"".join(b"\x00" + b"\xff\x00\x00" * width for _ in range(height))
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )
    path.write_bytes(png)


class WallpaperThumbsTest(unittest.TestCase):
    def setUp(self):
        self.env = TempEnv()
        self.env.__enter__()
        self.addCleanup(self.env.__exit__, None, None, None)
        self.mod = _load_module()
        self.cache_dir = Path(self.env.home) / "thumbs"

    def test_detect_backend_priority(self):
        self.assertEqual(
            self.mod.detect_backend(lambda name: f"/usr/bin/{name}" if name in ("magick", "ffmpeg") else None),
            "magick",
        )
        self.assertEqual(
            self.mod.detect_backend(lambda name: f"/usr/bin/{name}" if name == "ffmpeg" else None),
            "ffmpeg",
        )
        self.assertEqual(
            self.mod.detect_backend(lambda name: f"/usr/bin/{name}"),
            "vipsthumbnail",
        )
        self.assertIsNone(self.mod.detect_backend(lambda _name: None))

    def test_build_command_argument_shapes(self):
        self.assertEqual(
            self.mod.build_command("vipsthumbnail", "/a/b.png", "/c/tmp.png", 480, 320),
            ["vipsthumbnail", "/a/b.png", "--size", "480x320", "-o", "/c/tmp.png"],
        )
        self.assertEqual(
            self.mod.build_command("magick", "/a/b.png", "/c/tmp.png", 480, 320),
            ["magick", "/a/b.png[0]", "-auto-orient", "-filter", "Lanczos", "-thumbnail", "480x320>", "/c/tmp.png"],
        )
        self.assertEqual(
            self.mod.build_command("ffmpeg", "/a/b.png", "/c/tmp.png", 480, 320),
            [
                "ffmpeg", "-v", "error", "-y", "-i", "/a/b.png", "-frames:v", "1",
                "-vf", "scale=w=480:h=320:force_original_aspect_ratio=decrease:flags=lanczos",
                "/c/tmp.png",
            ],
        )

    def test_cache_hit_invalidation_and_pruning(self):
        src = Path(self.env.home) / "wp.png"
        _write_tiny_png(src)

        calls = []

        def fake_run(cmd, **_kwargs):
            calls.append(cmd)
            out = Path(cmd[-1])
            _write_tiny_png(out, 4, 3)
            return subprocess.CompletedProcess(cmd, 0)

        res1 = self.mod.process_paths([str(src)], self.cache_dir, 480, 320, max_files=2, backend="vipsthumbnail", runner=fake_run)
        out1 = res1["items"][str(src)]
        self.assertTrue(Path(out1).is_file())
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][0], "vipsthumbnail")

        # Second call with unchanged file must hit cache without invoking runner.
        res2 = self.mod.process_paths([str(src)], self.cache_dir, 480, 320, max_files=2, backend="vipsthumbnail", runner=fake_run)
        self.assertEqual(res2["items"][str(src)], out1)
        self.assertEqual(len(calls), 1)

        # Modifying mtime/size invalidates the cache key.
        _write_tiny_png(src, 10, 8)
        st = src.stat()
        os.utime(src, ns=(st.st_atime_ns, st.st_mtime_ns + 10_000_000))
        res3 = self.mod.process_paths([str(src)], self.cache_dir, 480, 320, max_files=2, backend="vipsthumbnail", runner=fake_run)
        out3 = res3["items"][str(src)]
        self.assertNotEqual(out3, out1)
        self.assertEqual(len(calls), 2)

        # LRU/mtime pruning keeps at most max_files PNG entries.
        for idx, name in enumerate(("old1.png", "old2.png", "new.png")):
            p = self.cache_dir / name
            p.write_bytes(b"png")
            os.utime(p, (1000 + idx * 10, 1000 + idx * 10))
        removed = self.mod.prune_cache(self.cache_dir, 2)
        self.assertGreaterEqual(removed, 1)
        remaining = [p for p in self.cache_dir.iterdir() if p.suffix == ".png"]
        self.assertEqual(len(remaining), 2)

    def test_no_backend_and_failure_fallback_to_original(self):
        src = Path(self.env.home) / "fallback.png"
        _write_tiny_png(src)
        res_none = self.mod.process_paths([str(src)], self.cache_dir, 256, 256, backend=None, which=lambda _n: None)
        self.assertEqual(res_none["backend"], "none")
        self.assertEqual(res_none["items"][str(src)], str(src))

        def failing_run(cmd, **_kwargs):
            return subprocess.CompletedProcess(cmd, 1)

        res_fail = self.mod.process_paths([str(src)], self.cache_dir, 256, 256, backend="vipsthumbnail", runner=failing_run)
        self.assertEqual(res_fail["items"][str(src)], str(src))

    @unittest.skipUnless(shutil.which("vipsthumbnail") or shutil.which("magick") or shutil.which("ffmpeg"), "no image backend")
    def test_real_backend_generates_png_thumbnail(self):
        src = Path(self.env.home) / "real.png"
        _write_tiny_png(src, 32, 24)
        res = self.mod.process_paths([str(src)], self.cache_dir, 16, 16)
        out = Path(res["items"][str(src)])
        self.assertNotEqual(out, src)
        self.assertTrue(out.is_file())
        self.assertEqual(out.read_bytes()[:8], b"\x89PNG\r\n\x1a\n")


if __name__ == "__main__":
    unittest.main()
