import hashlib
import json
import os
import signal
import shutil
import struct
import subprocess
import tempfile
import time
import unittest
import zlib
from pathlib import Path

from nyxuri.host.shell_paths import resolve_qs_bin
from tests.utils import SHELL_DIR

GENERATOR = SHELL_DIR / "scripts/theme/generate-matugen-colors.sh"
SERVICE = SHELL_DIR / "services/theme/ColorExtractionService.qml"
TEMPLATE_SERVICE = SHELL_DIR / "services/theme/TemplateService.qml"

TOKENS = [
    "background", "error", "error_container", "inverse_on_surface", "inverse_primary",
    "inverse_surface", "on_background", "on_error", "on_error_container", "on_primary",
    "on_primary_container", "on_primary_fixed", "on_primary_fixed_variant", "on_secondary",
    "on_secondary_container", "on_secondary_fixed", "on_secondary_fixed_variant",
    "on_surface", "on_surface_variant", "on_tertiary", "on_tertiary_container",
    "on_tertiary_fixed", "on_tertiary_fixed_variant", "outline", "outline_variant",
    "primary", "primary_container", "primary_fixed", "primary_fixed_dim", "scrim",
    "secondary", "secondary_container", "secondary_fixed", "secondary_fixed_dim",
    "shadow", "source_color", "surface", "surface_bright", "surface_container",
    "surface_container_high", "surface_container_highest", "surface_container_low",
    "surface_container_lowest", "surface_dim", "surface_tint", "surface_variant",
    "tertiary", "tertiary_container", "tertiary_fixed", "tertiary_fixed_dim",
]


def one_pixel_png() -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(b"\x00\x2b\x6c\xb0"))
        + chunk(b"IEND", b"")
    )


def signature(image: Path) -> str:
    stat = subprocess.run(["stat", "-c", "%s|%Y|%Z", str(image)], capture_output=True, text=True, check=True).stdout.strip()
    return f"image|{image}|{stat}"


def fixture_palettes():
    dark = {name: "#%06x" % (0x010000 + index * 0x0301) for index, name in enumerate(TOKENS)}
    light = {name: "#%06x" % (0x800000 + index * 0x0301) for index, name in enumerate(TOKENS)}
    return {"schemaVersion": 1, "mode": "dark", "scheme": "scheme-content", "source_color": dark["primary"], "dark": dark, "light": light}


def restricted_path(root: Path) -> str:
    tools = (
        "bash", "cat", "cmp", "cp", "cut", "dirname", "head", "jq", "ls", "mkdir", "mktemp", "mv",
        "readlink", "rm", "sha256sum", "stat", "tail", "touch", "tr", "xargs",
    )
    bin_dir = root / "restricted-bin"
    bin_dir.mkdir(exist_ok=True)
    for name in tools:
        located = shutil.which(name)
        if not located:
            raise RuntimeError("missing test tool: " + name)
        target = bin_dir / name
        if not target.exists():
            target.symlink_to(located)
    return str(bin_dir)


class PaletteModeReuseScript(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.generated = self.root / "generated"
        self.target = self.generated / "nyxuri"
        self.target.mkdir(parents=True)
        self.image = self.root / "cover.png"
        self.image.write_bytes(one_pixel_png())
        self.modes = self.target / "palette-modes.json"
        self.modes.write_text(json.dumps(fixture_palettes()), encoding="utf-8")
        (self.target / ".palette-source").write_text(signature(self.image), encoding="utf-8")
        self.env = {**os.environ, "HOME": str(self.root / "home"), "XDG_CONFIG_HOME": str(self.root / "home/.config")}
        self.env.pop("NYXURI_SHELL_GENERATED_HOME", None)
        self.no_matugen_env = {**self.env, "PATH": restricted_path(self.root)}

    def tearDown(self):
        self._tmp.cleanup()

    def run_from_modes(self, mode, scheme="scheme-content", path=None, extra=()):
        return subprocess.run(
            ["bash", str(GENERATOR), "--from-modes", "--image", str(path or self.image),
             "--scheme", scheme, "--mode", mode, "--generated-home", str(self.generated), "--no-previews", *extra],
            env=self.no_matugen_env,
            capture_output=True, text=True, timeout=60,
        )

    def run_from_modes_color(self, mode, color):
        return subprocess.run(
            ["bash", str(GENERATOR), "--from-modes", "--color", color,
             "--scheme", "scheme-content", "--mode", mode,
             "--generated-home", str(self.generated), "--no-previews"],
            env=self.no_matugen_env,
            capture_output=True, text=True, timeout=60,
        )

    def test_reuses_selected_mode_without_matugen(self):
        result = self.run_from_modes("light")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("core-ready", result.stdout)
        self.assertIn("finished", result.stdout)
        self.assertNotIn("cache-hit", result.stdout)
        palette = fixture_palettes()
        self.assertEqual(json.loads((self.target / "colors.json").read_text(encoding="utf-8")), palette["light"])
        self.assertEqual((self.target / "colors.json").read_text(encoding="utf-8"), json.dumps(palette["light"], indent=2) + "\n")
        updated = json.loads(self.modes.read_text(encoding="utf-8"))
        self.assertEqual(updated["mode"], "light")
        self.assertEqual(updated["dark"], palette["dark"])
        self.assertEqual(updated["light"], palette["light"])
        self.assertEqual(updated["scheme"], "scheme-content")
        self.assertFalse((self.target / "palette-cache").exists())

        back = self.run_from_modes("dark")
        self.assertEqual(back.returncode, 0, back.stdout + back.stderr)
        self.assertEqual(json.loads((self.target / "colors.json").read_text(encoding="utf-8")), palette["dark"])
        self.assertEqual((self.target / "colors.json").read_text(encoding="utf-8"), json.dumps(palette["dark"], indent=2) + "\n")
        self.assertEqual(json.loads(self.modes.read_text(encoding="utf-8"))["mode"], "dark")

    def test_dry_run_from_modes_validates_without_writing(self):
        before = self.modes.read_bytes()
        colors = self.target / "colors.json"
        self.assertFalse(colors.exists())
        result = self.run_from_modes("light", extra=("--dry-run",))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("core-ready", result.stdout)
        self.assertFalse(colors.exists())
        self.assertEqual(self.modes.read_bytes(), before)
        other = self.root / "other.png"
        other.write_bytes(one_pixel_png() + b"x")
        self.assertEqual(self.run_from_modes("light", path=other, extra=("--dry-run",)).returncode, 3)

    def test_rejects_mismatched_source_scheme_and_mode_shape(self):
        other = self.root / "other.png"
        other.write_bytes(one_pixel_png() + b"x")
        self.assertEqual(self.run_from_modes("light", path=other).returncode, 3)
        self.assertEqual(self.run_from_modes("light", scheme="scheme-tonal-spot").returncode, 3)
        self.assertEqual(self.run_from_modes("light").returncode, 0)
        broken = fixture_palettes()
        broken["light"] = {"primary": "#ffffff"}
        self.modes.write_text(json.dumps(broken), encoding="utf-8")
        self.assertEqual(self.run_from_modes("light").returncode, 3)
        broken = fixture_palettes()
        broken["schemaVersion"] = 2
        self.modes.write_text(json.dumps(broken), encoding="utf-8")
        self.assertEqual(self.run_from_modes("light").returncode, 3)

    def test_missing_sidecar_or_modes_falls_back(self):
        (self.target / ".palette-source").unlink()
        self.assertEqual(self.run_from_modes("light").returncode, 3)
        (self.target / ".palette-source").write_text(signature(self.image), encoding="utf-8")
        self.modes.unlink()
        self.assertEqual(self.run_from_modes("light").returncode, 3)
        self.modes.write_text("{not json", encoding="utf-8")
        self.assertEqual(self.run_from_modes("light").returncode, 3)

    def test_reuses_color_source_signature(self):
        palette = fixture_palettes()
        (self.target / ".palette-source").write_text("color|#6750a4", encoding="utf-8")
        result = self.run_from_modes_color("light", "#6750a4")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(json.loads((self.target / "colors.json").read_text(encoding="utf-8")), palette["light"])
        self.assertEqual(self.run_from_modes_color("dark", "#000000").returncode, 3)

    def test_from_modes_skips_rewriting_identical_outputs(self):
        palette = fixture_palettes()
        modes = fixture_palettes()
        modes["mode"] = "light"
        self.modes.write_text(json.dumps(modes, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        colors = self.target / "colors.json"
        colors.write_text(json.dumps(palette["light"], indent=2) + "\n", encoding="utf-8")
        old = time.time() - 600
        os.utime(colors, (old, old))
        os.utime(self.modes, (old, old))
        result = self.run_from_modes("light")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for line in result.stdout.splitlines():
            self.assertEqual(json.loads(line)["schemaVersion"], 1)
        self.assertAlmostEqual(colors.stat().st_mtime, old, delta=0.01)
        self.assertAlmostEqual(self.modes.stat().st_mtime, old, delta=0.01)

    def test_cache_hit_skips_rewriting_identical_sidecar(self):
        palette = fixture_palettes()
        cache_dir = self.target / "palette-cache"
        cache_dir.mkdir()
        source_sig = signature(self.image)
        cache_key = hashlib.sha256(("scheme-content\n" + source_sig + "\n").encode("utf-8")).hexdigest()
        cache = cache_dir / (cache_key + ".json")
        cache.write_text(json.dumps(palette), encoding="utf-8")
        old = time.time() - 600
        sidecar = self.target / ".palette-source"
        os.utime(sidecar, (old, old))
        result = subprocess.run(
            ["bash", str(GENERATOR), "--image", str(self.image), "--scheme", "scheme-content",
             "--mode", "light", "--generated-home", str(self.generated), "--no-previews"],
            env=self.no_matugen_env, capture_output=True, text=True, timeout=60,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("cache-hit", result.stdout)
        self.assertEqual(json.loads((self.target / "colors.json").read_text(encoding="utf-8")), palette["light"])
        self.assertAlmostEqual(sidecar.stat().st_mtime, old, delta=0.01)

    def test_missing_matugen_after_cache_miss_fails_cleanly(self):
        result = subprocess.run(
            ["bash", str(GENERATOR), "--image", str(self.image), "--scheme", "scheme-content",
             "--mode", "dark", "--generated-home", str(self.generated), "--no-previews"],
            env=self.no_matugen_env, capture_output=True, text=True, timeout=60,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("matugen is required", result.stderr)
        self.assertFalse((self.target / "colors.json").exists())


@unittest.skipUnless(shutil.which("matugen") and shutil.which("jq"), "matugen/jq not available in this environment")
class PaletteModeReuseMatchesMatugen(unittest.TestCase):
    def _envs(self, root: Path):
        env = {**os.environ, "HOME": str(root / "home"), "XDG_CONFIG_HOME": str(root / "home/.config")}
        env.pop("NYXURI_SHELL_GENERATED_HOME", None)
        return env, {**env, "PATH": restricted_path(root)}

    def _generate(self, image: Path, mode: str, generated: Path, scheme="scheme-content", env=None):
        result = subprocess.run(
            ["bash", str(GENERATOR), "--image", str(image), "--scheme", scheme,
             "--mode", mode, "--generated-home", str(generated), "--no-previews"],
            env=env, capture_output=True, text=True, timeout=120,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def test_from_modes_matches_normal_generation_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            image = root / "cover.png"
            image.write_bytes(one_pixel_png())
            env, no_matugen_env = self._envs(root)
            dark_dir = root / "dark"
            light_dir = root / "light"
            self._generate(image, "dark", dark_dir, env=env)
            self._generate(image, "light", light_dir, env=env)
            normal = {}
            for name, generated in (("dark", dark_dir), ("light", light_dir)):
                normal[name] = {
                    "colors": (generated / "nyxuri/colors.json").read_bytes(),
                    "modes": (generated / "nyxuri/palette-modes.json").read_bytes(),
                }
            self.assertNotEqual(normal["dark"]["colors"], normal["light"]["colors"])
            self.assertNotEqual(normal["dark"]["modes"], normal["light"]["modes"])

            for target_dir, source_mode in ((dark_dir, "dark"), (light_dir, "light")):
                for mode in ("dark", "light"):
                    result = subprocess.run(
                        ["bash", str(GENERATOR), "--from-modes", "--image", str(image),
                         "--scheme", "scheme-content", "--mode", mode,
                         "--generated-home", str(target_dir), "--no-previews"],
                        env=no_matugen_env, capture_output=True, text=True, timeout=60,
                    )
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertNotIn("cache-hit", result.stdout)
                    self.assertEqual((target_dir / "nyxuri/colors.json").read_bytes(), normal[mode]["colors"])
                    self.assertEqual((target_dir / "nyxuri/palette-modes.json").read_bytes(), normal[mode]["modes"])

    def test_cache_hit_avoids_matugen_and_matches_normal_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            image = root / "cover.png"
            image.write_bytes(one_pixel_png())
            env, no_matugen_env = self._envs(root)
            generated = root / "generated"
            normal_dir = root / "normal"
            self._generate(image, "dark", generated, env=env)
            self._generate(image, "light", normal_dir, env=env)
            cache_files = list((generated / "nyxuri/palette-cache").glob("*.json"))
            self.assertEqual(len(cache_files), 1)
            cache_file = cache_files[0]
            old_mtime = time.time() - 600
            os.utime(cache_file, (old_mtime, old_mtime))

            cached = subprocess.run(
                ["bash", str(GENERATOR), "--image", str(image), "--scheme", "scheme-content",
                 "--mode", "light", "--generated-home", str(generated), "--no-previews"],
                env=no_matugen_env, capture_output=True, text=True, timeout=60,
            )
            self.assertEqual(cached.returncode, 0, cached.stdout + cached.stderr)
            self.assertIn("cache-hit", cached.stdout)
            self.assertIn("core-ready", cached.stdout)
            self.assertIn("finished", cached.stdout)
            self.assertEqual((generated / "nyxuri/colors.json").read_bytes(), (normal_dir / "nyxuri/colors.json").read_bytes())
            self.assertEqual((generated / "nyxuri/palette-modes.json").read_bytes(), (normal_dir / "nyxuri/palette-modes.json").read_bytes())
            self.assertGreater(cache_file.stat().st_mtime, old_mtime + 300)
            self.assertEqual(list((generated / "nyxuri/palette-cache").glob("*.json")), [cache_file])

            scheme_miss = subprocess.run(
                ["bash", str(GENERATOR), "--image", str(image), "--scheme", "scheme-tonal-spot",
                 "--mode", "light", "--generated-home", str(generated), "--no-previews"],
                env=no_matugen_env, capture_output=True, text=True, timeout=60,
            )
            self.assertNotEqual(scheme_miss.returncode, 0)
            self.assertIn("matugen is required", scheme_miss.stderr)

            image.write_bytes(one_pixel_png() + b"changed")
            source_miss = subprocess.run(
                ["bash", str(GENERATOR), "--image", str(image), "--scheme", "scheme-content",
                 "--mode", "light", "--generated-home", str(generated), "--no-previews"],
                env=no_matugen_env, capture_output=True, text=True, timeout=60,
            )
            self.assertNotEqual(source_miss.returncode, 0)
            self.assertIn("matugen is required", source_miss.stderr)

            refreshed = subprocess.run(
                ["bash", str(GENERATOR), "--image", str(image), "--scheme", "scheme-content",
                 "--mode", "dark", "--generated-home", str(generated), "--no-previews"],
                env=env, capture_output=True, text=True, timeout=120,
            )
            self.assertEqual(refreshed.returncode, 0, refreshed.stdout + refreshed.stderr)
            self.assertNotIn("cache-hit", refreshed.stdout)
            self.assertEqual(len(list((generated / "nyxuri/palette-cache").glob("*.json"))), 2)

    def test_palette_cache_cap_evicts_oldest(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            image = root / "cover.png"
            image.write_bytes(one_pixel_png())
            env, _ = self._envs(root)
            generated = root / "generated"
            self._generate(image, "dark", generated, env=env)
            cache_dir = generated / "nyxuri/palette-cache"
            first = list(cache_dir.glob("*.json"))
            self.assertEqual(len(first), 1)
            dummies = []
            base = time.time() - 1000
            for index in range(32):
                dummy = cache_dir / f"dummy-{index:02d}.json"
                dummy.write_text("{}", encoding="utf-8")
                stamp = base - index
                os.utime(dummy, (stamp, stamp))
                dummies.append(dummy)
            self._generate(image, "dark", generated, scheme="scheme-tonal-spot", env=env)
            remaining = sorted(cache_dir.glob("*.json"))
            self.assertEqual(len(remaining), 32)
            self.assertIn(first[0], remaining)
            self.assertNotIn(dummies[-1], remaining)
            self.assertNotIn(dummies[-2], remaining)
            self.assertIn(dummies[0], remaining)


class PaletteModeReuseServiceContract(unittest.TestCase):
    def test_service_requests_reuse_and_falls_back(self):
        source = SERVICE.read_text(encoding="utf-8")
        for token in ("--from-modes", "_modesSource", "_modesScheme", "_modesData", "_modesSignature",
                      "palette reuse started", "exitCode === 3 && requestReuse", "pendingGeneration",
                      "palette cache hit", "applyCachedMode", "sourceSignatureMatches",
                      "reloadPaletteMetadata", "colorWriterFile", "_appliedColorsText",
                      '"nice", "-n", "5"', '"/nyxuri/scheme-previews.json"',
                      "applyColorMap", "generationCommand", "persistPaletteMode", "modesWriterFile",
                      "expectedImageSignature", "verifyReuseSource", "finishSignatureCheck",
                      "_colorsMissing", "resumeGeneration(reuseReady)", "_verifyProcess",
                      "signatureCheckComponent", '"stat", "-c", "%s|%Y|%Z", "--"',
                      "adoptCachedSource", "requestId"):
            self.assertIn(token, source)
        for removed in ("previewsProcess", "previewsDebounce", "schedulePreviews", "startPreviews",
                        "_pendingPreviewArgs"):
            self.assertNotIn(removed, source)
        self.assertIn("root.expectedImageSignature(path) !== \"\"", source)
        self.assertIn("root.verifyReuseSource(path, scheme, \"image\");", source)
        self.assertIn("root.applyCachedMode(pending.source, scheme, PersonalizationConfig.themeMode)", source)
        script = GENERATOR.read_text(encoding="utf-8")
        for token in ("palette-cache", "cache-hit", "--from-modes", ".palette-source",
                      "matugen is required for palette extraction", 'touch -- "$cache_path"',
                      'tail -n +33', "exit 3", "stored_source", "modes_valid", "cmp -s --",
                      '{"schemaVersion":1,"event":"%s","error":""}'):
            self.assertIn(token, script)
        template = TEMPLATE_SERVICE.read_text(encoding="utf-8")
        self.assertIn("const unchanged = Object.keys(root.tokenColors).length > 0 && signature === root._paletteSignature;", template)
        self.assertIn("const signature = JSON.stringify(dark) + \"\\n\" + JSON.stringify(light) + \"\\n\" + optsKey;", template)
        self.assertIn("root._paletteSignature = signature;", template)
        self.assertIn("if (!root._mirrorReady || root._mirrorText === \"\")", template)
        self.assertIn("if (root._mirrorReady && text === root._mirrorText)", template)
        self.assertIn("mirrorFile.setText(text);", template)
        self.assertNotIn("Hooks still run", template)
        self.assertNotIn("kitty-apply reloads live instances", template)

    def test_service_fallback_command_preserves_nice_and_request_metadata(self):
        source = SERVICE.read_text(encoding="utf-8")
        self.assertIn("generateColorsProcess.requestSource = request.source;", source)
        self.assertIn("generateColorsProcess.requestScheme = request.scheme;", source)
        self.assertIn("generateColorsProcess.requestReuse = request.reuse;", source)
        self.assertIn('let fallback = generateColorsProcess.command.filter(arg => arg !== "--from-modes");', source)
        self.assertIn('fallback = ["nice", "-n", "5", ...fallback];', source)
        self.assertIn("Qt.callLater(() => root.startGeneration(fallback, requestSource, scheme, false, requestKind));", source)

    def test_generator_keeps_no_previews_cli_behavior_and_cache_namespace(self):
        script = GENERATOR.read_text(encoding="utf-8")
        self.assertIn('[[ "$no_previews" != true ]] || return 0', script)
        self.assertIn("spawn_previews", script)
        self.assertIn('cache_dir="$target_dir/palette-cache"', script)
        self.assertIn('cache_key=$(printf \'%s\\n%s\\n\' "$scheme" "$(source_signature)" | sha256sum | cut -d\' \' -f1)', script)
        self.assertIn('source_file="$target_dir/.palette-source"', script)


def runtime_palettes():
    dark = dict(fixture_palettes()["dark"])
    light = dict(fixture_palettes()["light"])
    dark["primary"] = "#112233"
    dark["background"] = "#010203"
    light["primary"] = "#aabbcc"
    light["background"] = "#fefefe"
    modes = {"schemaVersion": 1, "mode": "dark", "scheme": "scheme-content",
             "source_color": dark["primary"], "dark": dark, "light": light}
    modes_light = dict(modes)
    modes_light["mode"] = "light"
    return dark, light, modes, modes_light


class PaletteReuseHarness:
    def __init__(self, root: Path):
        self.root = root
        self.home = root / "home"
        self.config = self.home / ".config"
        self.data = self.home / ".local/share"
        self.generated = self.data / "nyxuri/profiles/default/generated"
        self.target = self.generated / "nyxuri"
        self.shell = root / "shell"
        self.services = self.shell / "services"
        self.commons = self.shell / "commons"
        self.fixtures = root / "fixtures"
        self.image = self.home / "wallpapers/cover.png"
        self.log_path = root / "qs.log"
        self.generator_log = root / "generator.log"
        self.runtime = root / "run"
        self.dark, self.light, self.modes, self.modes_light = runtime_palettes()
        self.proc = None
        self._log_file = None
        self._build()

    def _build(self):
        self.target.mkdir(parents=True)
        self.fixtures.mkdir(parents=True)
        self.image.parent.mkdir(parents=True)
        self.image.write_bytes(one_pixel_png())
        (self.fixtures / "colors-dark.json").write_text(json.dumps(self.dark, indent=2) + "\n", encoding="utf-8")
        (self.fixtures / "colors-light.json").write_text(json.dumps(self.light, indent=2) + "\n", encoding="utf-8")
        (self.fixtures / "modes-dark.json").write_text(json.dumps(self.modes, indent=2), encoding="utf-8")
        (self.fixtures / "modes-light.json").write_text(json.dumps(self.modes_light, indent=2), encoding="utf-8")
        self.runtime.mkdir(mode=0o700)
        self.services.mkdir(parents=True, exist_ok=True)
        self.commons.mkdir(parents=True, exist_ok=True)
        (self.services / "theme").mkdir(parents=True, exist_ok=True)
        shutil.copy2(SERVICE, self.services / "theme" / "ColorExtractionService.qml")
        (self.commons / "lib").mkdir(parents=True, exist_ok=True)
        shutil.copy2(SHELL_DIR / "commons" / "lib" / "WallpaperSource.js", self.commons / "lib" / "WallpaperSource.js")
        for name in ("Appearance.qml", "Fonts.qml"):
            shutil.copy2(SHELL_DIR / "commons" / name, self.commons / name)
        i18n = self.commons / "i18n"
        i18n.mkdir(parents=True, exist_ok=True)
        (i18n / "qmldir").write_text("module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n", encoding="utf-8")
        (i18n / "I18n.qml").write_text("pragma Singleton\nimport QtQuick\nQtObject { function tr(s) { return s; } }\n", encoding="utf-8")
        (self.services / "Paths.qml").write_text("\n".join([
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            "    readonly property string homeDir: Quickshell.env(\"HOME\")",
            "    readonly property string xdgConfigHome: Quickshell.env(\"XDG_CONFIG_HOME\")",
            "    readonly property string xdgCacheHome: Quickshell.env(\"XDG_CACHE_HOME\")",
            "    readonly property string generatedHome: Quickshell.env(\"NYXURI_SHELL_GENERATED_HOME\")",
            "    readonly property string scriptsDir: Quickshell.shellDir + \"/scripts\"",
            "    function scriptPath(group, name) { return root.scriptsDir + \"/\" + group + \"/\" + name; }",
            "}",
        ]) + "\n", encoding="utf-8")
        (self.services / "LogService.qml").write_text("\n".join([
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            "    property var entries: []",
            "    function info(scope, message) { root.entries.push(scope + \":\" + message); }",
            "    function warn(scope, message) { root.entries.push(scope + \":\" + message); }",
            "    function error(scope, message) { root.entries.push(scope + \":\" + message); }",
            "}",
        ]) + "\n", encoding="utf-8")
        (self.services / "PersonalizationConfig.qml").write_text("\n".join([
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            "    property string themeMode: Quickshell.env(\"NYXURI_TEST_MODE\") || \"dark\"",
            "    property string matugenScheme: Quickshell.env(\"NYXURI_TEST_SCHEME\") || \"scheme-content\"",
            "    property string wallpaperPath: Quickshell.env(\"NYXURI_TEST_WALLPAPER\") || \"\"",
            "    property bool ready: true",
            "    signal settingsLoaded()",
            "}",
        ]) + "\n", encoding="utf-8")
        (self.services / "ThemeService.qml").write_text("\n".join([
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "import qs.commons",
            "Singleton {",
            "    function applyConfigToAppearance() {",
            "        Appearance.matugenScheme = PersonalizationConfig.matugenScheme;",
            "        Appearance.matugenMode = PersonalizationConfig.themeMode;",
            "    }",
            "}",
        ]) + "\n", encoding="utf-8")
        (self.services / "ActionGateway.qml").write_text("\n".join([
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton { readonly property var wallpaperHost: null }",
        ]) + "\n", encoding="utf-8")
        script_dir = self.shell / "scripts/theme"
        script_dir.mkdir(parents=True, exist_ok=True)
        generator = script_dir / "generate-matugen-colors.sh"
        generator.write_text("\n".join([
            "#!/usr/bin/env bash",
            "set -euo pipefail",
            "printf '%s\\n' \"$*\" >> \"$NYXURI_TEST_GENERATOR_LOG\"",
            "mode=dark",
            "image=\"\"",
            "color=\"\"",
            "gen=\"\"",
            "reuse=0",
            "while [[ $# -gt 0 ]]; do",
            "    case \"$1\" in",
            "        --mode) mode=$2; shift 2 ;;",
            "        --image) image=$2; shift 2 ;;",
            "        --color) color=$2; shift 2 ;;",
            "        --generated-home) gen=$2; shift 2 ;;",
            "        --from-modes) reuse=1; shift ;;",
            "        *) shift ;;",
            "    esac",
            "done",
            "target=\"$gen/nyxuri\"",
            "mkdir -p -- \"$target\"",
            "if [[ -n \"$image\" ]]; then",
            "    want=\"image|$image|$(stat -c '%s|%Y|%Z' -- \"$image\" 2>/dev/null || true)\"",
            "else",
            "    want=\"color|$color\"",
            "fi",
            "if [[ \"$reuse\" -eq 1 ]]; then",
            "    stored=\"\"",
            "    IFS= read -r -d '' stored < \"$target/.palette-source\" 2>/dev/null || true",
            "    [[ \"$stored\" == \"$want\" ]] || exit 3",
            "fi",
            "cp -- \"$NYXURI_TEST_FIXTURE/colors-$mode.json\" \"$target/colors.json\"",
            "cp -- \"$NYXURI_TEST_FIXTURE/modes-$mode.json\" \"$target/palette-modes.json\"",
            "printf '%s' \"$want\" > \"$target/.palette-source\"",
            "printf '{\"schemaVersion\":1,\"event\":\"core-ready\",\"error\":\"\"}\\n'",
            "printf '{\"schemaVersion\":1,\"event\":\"finished\",\"error\":\"\"}\\n'",
            "exit 0",
        ]) + "\n", encoding="utf-8")
        generator.chmod(0o755)
        (self.shell / "shell.qml").write_text("\n".join([
            "import QtQuick",
            "import Quickshell",
            "import Quickshell.Io",
            "import qs.commons",
            "import qs.services",
            "import qs.services.theme",
            "",
            "ShellRoot {",
            "    IpcHandler {",
            "        target: \"pal\"",
            "        function state(): string {",
            "            return JSON.stringify({",
            "                \"primary\": Appearance.m3colors.m3primary.toString(),",
            "                \"background\": Appearance.m3colors.m3background.toString(),",
            "                \"mode\": PersonalizationConfig.themeMode,",
            "                \"generating\": ColorExtractionService.generating,",
            "                \"paletteError\": ColorExtractionService.paletteError,",
            "                \"generationError\": ColorExtractionService.generationError,",
            "                \"source\": ColorExtractionService.lastSource,",
            "                \"modesSource\": ColorExtractionService._modesSource,",
            "                \"signature\": ColorExtractionService._modesSignature,",
            "                \"verifyActive\": ColorExtractionService._verifyActive !== null,",
            "                \"verifyPending\": ColorExtractionService._verifyPending !== null,",
            "                \"verifySequence\": ColorExtractionService._verifySequence,",
            "                \"logs\": LogService.entries",
            "            });",
            "        }",
            "        function regenerate(): string { ColorExtractionService.regenerateFromCurrentWallpaper(); return \"OK\"; }",
            "        function toggle(): string {",
            "            PersonalizationConfig.themeMode = PersonalizationConfig.themeMode === \"dark\" ? \"light\" : \"dark\";",
            "            ColorExtractionService.regenerateFromCurrentWallpaper();",
            "            return \"OK\";",
            "        }",
            "        function setWallpaper(source: string): string {",
            "            PersonalizationConfig.wallpaperPath = source;",
            "            ColorExtractionService.regenerateFromCurrentWallpaper();",
            "            return \"OK\";",
            "        }",
            "    }",
            "}",
        ]) + "\n", encoding="utf-8")
        self.env = {
            **os.environ,
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_DATA_HOME": str(self.data),
            "XDG_STATE_HOME": str(self.home / ".local/state"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_RUNTIME_DIR": str(self.runtime),
            "NYXURI_SHELL_GENERATED_HOME": str(self.generated),
            "NYXURI_TEST_FIXTURE": str(self.fixtures),
            "NYXURI_TEST_GENERATOR_LOG": str(self.generator_log),
            "NYXURI_TEST_WALLPAPER": str(self.image),
            "NYXURI_TEST_SCHEME": "scheme-content",
            "NYXURI_TEST_MODE": "dark",
            "QML_IMPORT_PATH": str(self.root / "no-such-import"),
            "QML2_IMPORT_PATH": str(self.root / "no-such-import"),
            "QT_QPA_PLATFORM": "offscreen",
            "LC_ALL": "C.UTF-8",
        }

    def start(self):
        qs_bin = resolve_qs_bin()
        if not qs_bin:
            raise RuntimeError("qs-rs / quickshell binary not available")
        self.qs_bin = qs_bin
        self._log_file = open(self.log_path, "w+", encoding="utf-8")
        self.proc = subprocess.Popen(
            [self.qs_bin, "-p", str(self.shell), "--no-duplicate"],
            env=self.env,
            stdout=self._log_file,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            if self.proc.poll() is not None:
                raise AssertionError("quickshell harness exited:\n" + self.qslog())
            try:
                state = self.state()
            except (RuntimeError, subprocess.TimeoutExpired, json.JSONDecodeError):
                state = None
            if state and state["modesSource"] == str(self.image) and not state["generating"]:
                return self
            time.sleep(0.05)
        raise AssertionError("quickshell harness never reached palette reuse state:\n" + self.qslog())

    def stop(self):
        if self.proc is None:
            return
        try:
            os.killpg(self.proc.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        if self.proc.poll() is None:
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(self.proc.pid, signal.SIGKILL)
                self.proc.wait(timeout=5)
        self.proc = None
        if self._log_file is not None:
            self._log_file.close()
            self._log_file = None

    def call(self, method, *args):
        return subprocess.run(
            [getattr(self, "qs_bin", None) or resolve_qs_bin() or "qs", "-p", str(self.shell), "ipc", "call", "pal", method, *args],
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def state(self):
        result = self.call("state")
        if result.returncode != 0 or not result.stdout.strip().startswith("{"):
            raise RuntimeError("state unavailable: " + result.stderr + result.stdout)
        return json.loads(result.stdout)

    def qslog(self):
        try:
            return self.log_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return ""

    def wait_until(self, predicate, description, timeout=20):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            if self.proc is not None and self.proc.poll() is not None:
                raise AssertionError("quickshell harness exited while waiting for " + description + ":\n" + self.qslog())
            try:
                last = self.state()
                if predicate(last):
                    return last
            except (RuntimeError, subprocess.TimeoutExpired, json.JSONDecodeError):
                pass
            time.sleep(0.05)
        raise AssertionError("timed out waiting for " + description + "; state=" + json.dumps(last) + "\n" + self.qslog())

    def generator_lines(self):
        if not self.generator_log.exists():
            return []
        return self.generator_log.read_text(encoding="utf-8").splitlines()

    def idle(self, state):
        return not state["generating"] and not state["verifyActive"] and not state["verifyPending"]


@unittest.skipUnless(resolve_qs_bin(), "qs-rs / quickshell not available")
class PaletteReuseRuntime(unittest.TestCase):
    def test_mode_switch_reuses_in_process_and_verifies_image_signature(self):
        with tempfile.TemporaryDirectory() as tmp:
            harness = PaletteReuseHarness(Path(tmp))
            try:
                harness.start()
                dark, light = harness.dark, harness.light
                boot = harness.wait_until(
                    lambda s: harness.idle(s) and s["primary"].lower() == dark["primary"] and s["generationError"] == "",
                    "boot palette",
                )
                self.assertEqual(len(harness.generator_lines()), 1)
                self.assertIn("--image", harness.generator_lines()[0])
                self.assertNotIn("--from-modes", harness.generator_lines()[0])
                self.assertEqual(boot["modesSource"], str(harness.image))
                self.assertEqual(boot["signature"], signature(harness.image))
                self.assertEqual(boot["verifySequence"], 0)
                self.assertEqual(json.loads((harness.target / "colors.json").read_text(encoding="utf-8")), dark)

                self.assertEqual(harness.call("toggle").returncode, 0)
                state = harness.wait_until(
                    lambda s: harness.idle(s) and s["mode"] == "light" and s["primary"].lower() == light["primary"],
                    "in-process light toggle",
                )
                self.assertEqual(len(harness.generator_lines()), 1)
                self.assertEqual(state["generationError"], "")
                self.assertEqual(state["verifySequence"], 1)
                self.assertTrue(any("palette reuse started" in line for line in state["logs"]))
                self.assertEqual(json.loads((harness.target / "colors.json").read_text(encoding="utf-8")), light)
                self.assertEqual(json.loads((harness.target / "palette-modes.json").read_text(encoding="utf-8"))["mode"], "light")
                self.assertEqual((harness.target / ".palette-source").read_text(encoding="utf-8"), signature(harness.image))

                self.assertEqual(harness.call("toggle").returncode, 0)
                state = harness.wait_until(
                    lambda s: harness.idle(s) and s["mode"] == "dark" and s["primary"].lower() == dark["primary"],
                    "in-process dark toggle",
                )
                self.assertEqual(len(harness.generator_lines()), 1)
                self.assertEqual(state["verifySequence"], 2)
                self.assertEqual(json.loads((harness.target / "colors.json").read_text(encoding="utf-8")), dark)
                self.assertEqual(json.loads((harness.target / "palette-modes.json").read_text(encoding="utf-8"))["mode"], "dark")

                with open(harness.image, "ab") as handle:
                    handle.write(b"changed")
                before = len(harness.generator_lines())
                self.assertEqual(harness.call("regenerate").returncode, 0)
                state = harness.wait_until(
                    lambda s: harness.idle(s) and len(harness.generator_lines()) >= before + 2 and s["generationError"] == "",
                    "signature fallback",
                )
                invoked = harness.generator_lines()[before:]
                self.assertTrue(any("--from-modes" in line for line in invoked))
                self.assertTrue(any("--from-modes" not in line for line in invoked))
                self.assertEqual(state["verifySequence"], 3)
                self.assertEqual((harness.target / ".palette-source").read_text(encoding="utf-8"), signature(harness.image))
                self.assertEqual(state["signature"], signature(harness.image))

                before = len(harness.generator_lines())
                self.assertEqual(harness.call("setWallpaper", "#123456").returncode, 0)
                state = harness.wait_until(
                    lambda s: harness.idle(s) and s["modesSource"] == "#123456" and s["signature"] == "color|#123456" and len(harness.generator_lines()) == before + 1,
                    "color source generation",
                )
                before = len(harness.generator_lines())
                verify_before = state["verifySequence"]
                self.assertEqual(harness.call("toggle").returncode, 0)
                state = harness.wait_until(
                    lambda s: harness.idle(s) and s["mode"] == "light" and s["primary"].lower() == light["primary"],
                    "color reuse toggle",
                )
                self.assertEqual(len(harness.generator_lines()), before)
                self.assertEqual(state["verifySequence"], verify_before)
                self.assertEqual(json.loads((harness.target / "palette-modes.json").read_text(encoding="utf-8"))["mode"], "light")
            finally:
                harness.stop()

    def test_warm_boot_reuses_cached_palette_without_generator(self):
        with tempfile.TemporaryDirectory() as tmp:
            harness = PaletteReuseHarness(Path(tmp))
            try:
                dark, light = harness.dark, harness.light
                (harness.target / "palette-modes.json").write_text(json.dumps(harness.modes, indent=2), encoding="utf-8")
                (harness.target / "colors.json").write_text(json.dumps(dark, indent=2) + "\n", encoding="utf-8")
                (harness.target / ".palette-source").write_text(signature(harness.image), encoding="utf-8")
                harness.start()
                state = harness.wait_until(
                    lambda s: harness.idle(s) and s["primary"].lower() == dark["primary"] and s["modesSource"] == str(harness.image),
                    "warm boot cached palette",
                )
                self.assertEqual(harness.generator_lines(), [])
                self.assertEqual(state["signature"], signature(harness.image))
                self.assertEqual(state["verifySequence"], 1)
                self.assertTrue(any("palette reuse started" in line for line in state["logs"]))
                self.assertEqual(json.loads((harness.target / "palette-modes.json").read_text(encoding="utf-8"))["mode"], "dark")
                self.assertEqual(harness.call("toggle").returncode, 0)
                harness.wait_until(
                    lambda s: harness.idle(s) and s["mode"] == "light" and s["primary"].lower() == light["primary"],
                    "warm boot mode toggle",
                )
                self.assertEqual(harness.generator_lines(), [])
                self.assertEqual(json.loads((harness.target / "palette-modes.json").read_text(encoding="utf-8"))["mode"], "light")
            finally:
                harness.stop()


if __name__ == "__main__":
    unittest.main()
