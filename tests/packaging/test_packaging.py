
import importlib.util
import unittest
from pathlib import Path

from tests.utils import TempEnv
import os
import re
import subprocess
import tempfile


_GENDEPS = Path(__file__).resolve().parents[2] / "packaging" / "gen-deps.py"


def _load_gendeps():
    spec = importlib.util.spec_from_file_location("gendeps", _GENDEPS)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class TestGenDeps(unittest.TestCase):
    """T1 policy: depends=engine-only; optdepends=plugins ∪ session ∪ engine bases."""

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.repo_root = self._ctx.env.repo_dir
        self.gendeps = _load_gendeps()
        self.depends, self.optdepends = self.gendeps.compute_depends(self.repo_root)
        self.opt_names = [p for p, _ in self.optdepends]

    def tearDown(self):
        self._ctx.__exit__()

    def test_depends_is_engine_runtime_only(self):
        # The whole tree is pure Python + QML + scripts: pacman installs the
        # toolbox, the desktop is assembled later via `nyxuri on <plugin>`.
        self.assertEqual(self.depends, ["python"])

    def test_unit_packages_land_in_optdepends_labeled_by_unit(self):
        # Deployable plugins' packages (kitty/niri/fish/...), companion libs
        # (noctalia's python-gobject/gtk-layer-shell/wl-clipboard) and the
        # portal plugin all surface as optdepends with their plugin label.
        for pkg in ("kitty", "niri", "fish", "fastfetch", "noctalia",
                    "python-gobject", "gtk-layer-shell", "wl-clipboard",
                    "xdg-desktop-portal", "starship"):
            self.assertIn(pkg, self.opt_names)
        labels = dict(self.optdepends)
        self.assertEqual(labels["niri"], "niri")
        self.assertEqual(labels["python-gobject"], "noctalia")
        self.assertEqual(labels["python-cairo"], "noctalia")
        self.assertEqual(labels["xdg-desktop-portal"], "XDG Portals")

    def test_session_toolchain_lands_in_optdepends(self):
        # CORE_DEPS/AUR_DEPS are the session toolchain — optdepends, never hard.
        for pkg in ("wlsunset", "eza", "jq", "tmux", "inotify-tools", "fzf",
                    "ttf-jetbrains-mono", "ttf-jetbrains-mono-nerd",
                    "noto-fonts-cjk", "qt6-imageformats", "cliphist", "mpvpaper"):
            self.assertIn(pkg, self.opt_names)

    def test_engine_optdepends_and_known_gap(self):
        # qs-rs-bin is the default runtime spawned by the shipped Shell tree,
        # with upstream quickshell kept as fallback → ENGINE_OPTDEPENDS.
        self.assertIn("qs-rs-bin", self.opt_names)
        self.assertEqual(
            dict(self.optdepends)["qs-rs-bin"], "Nyxuri Shell runtime (AUR)")
        self.assertIn("quickshell", self.opt_names)
        self.assertEqual(
            dict(self.optdepends)["quickshell"], "Nyxuri Shell fallback runtime")
        # Wave 4 eliminated all Qt5Compat imports, so qt6-5compat is not needed.
        self.assertNotIn("qt6-5compat", self.opt_names)
        # Shell icons are Material Symbols ligatures from the system font and
        # the theme script spawns matugen — neither is pulled by qs-rs-bin/quickshell.
        labels = dict(self.optdepends)
        self.assertEqual(
            labels["ttf-material-symbols-variable"], "Nyxuri Shell icon font")
        self.assertEqual(
            labels["matugen"], "Nyxuri Shell wallpaper color extraction")
        # key-cli is external and deprecated: it must NOT appear here.
        self.assertNotIn("key-cli", self.opt_names)

    def test_optional_unit_packages_stay_optdepends(self):
        # nothing they declare may re-enter hard depends.
        for pkg in ("zed", "rime-ice-git", "greetd", "noctalia-greeter", "mangowm",
                    "umbriel", "xdg-desktop-portal-umbriel"):
            self.assertNotIn(pkg, self.depends)
            self.assertIn(pkg, self.opt_names)

    def test_retired_recommended_apps_stay_out_of_pkgbuild(self):
        for shortcut in ("nautilus", "mission-center", "kdenlive",
                         "libreoffice-fresh", "lutris", "motrix", "obs-studio",
                         "protonplus", "steam", "telegram-desktop",
                         "visual-studio-code-bin", "brave-origin-bin",
                         "flclash-bin", "shelly-bin"):
            self.assertNotIn(shortcut, self.depends, shortcut)
            self.assertNotIn(shortcut, self.opt_names, shortcut)

    def test_flatpak_ids_stay_out_of_pkgbuild(self):
        # Flathub app IDs are not pacman packages — never declared anywhere.
        for flatpak_id in ("com.qq.QQ", "com.tencent.WeChat", "com.spotify.Client"):
            self.assertNotIn(flatpak_id, self.depends)
            self.assertNotIn(flatpak_id, self.opt_names)
        for leaked in ("qq", "wechat", "spotify"):
            self.assertNotIn(leaked, self.depends, leaked)
            self.assertNotIn(leaked, self.opt_names, leaked)

    def test_optdepends_is_deduplicated_and_labeled(self):
        # Several plugins may declare the same package (e.g. CORE_DEPS ∩ plugin
        # manifests) — first claim wins, no duplicates may survive.
        self.assertEqual(len(self.opt_names), len(set(self.opt_names)))
        for pkg, label in self.optdepends:
            self.assertTrue(label, f"optdepends entry {pkg} needs a label")

    def test_render_and_update_roundtrip(self):
        rendered = self.gendeps._render(self.depends, self.optdepends)
        self.assertIn("depends=(", rendered)
        self.assertIn("optdepends=(", rendered)
        self.assertIn("'python'", rendered)
        self.assertIn("'qs-rs-bin: Nyxuri Shell runtime (AUR)'", rendered)
        self.assertIn("'quickshell: Nyxuri Shell fallback runtime'", rendered)

    def test_pkgbuild_generated_blocks_are_in_sync(self):
        pkgbuild = (_GENDEPS.parent / "PKGBUILD").read_text(encoding="utf-8")
        match = re.search(
            re.escape(self.gendeps._BEGIN) + r".*?" + re.escape(self.gendeps._OEND),
            pkgbuild,
            re.DOTALL,
        )
        self.assertIsNotNone(match, "PKGBUILD missing generated depends blocks")
        rendered = self.gendeps._render(self.depends, self.optdepends)
        self.assertEqual(
            match.group(0).strip(),
            rendered.strip(),
            "PKGBUILD generated blocks drifted — run python3 packaging/gen-deps.py --update",
        )


if __name__ == "__main__":
    unittest.main()


class TestGenDepsQuoting(unittest.TestCase):

    def _load(self):
        import importlib.util
        path = Path(__file__).resolve().parents[2] / "packaging" / "gen-deps.py"
        spec = importlib.util.spec_from_file_location("gen_deps_under_test", path)
        mod = importlib.util.module_from_spec(spec)
        try:
            spec.loader.exec_module(mod)
        except SystemExit:
            pass
        return mod

    def test_apostrophe_in_label_is_shell_quoted(self):
        mod = self._load()
        rendered = mod._render(["kitty"], [("mpvpaper", "Foo's App")])
        with tempfile.NamedTemporaryFile("w", suffix=".bash", delete=False) as handle:
            handle.write(rendered)
            script = handle.name
        try:
            result = subprocess.run(["bash", "-n", script], capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode, 0, result.stderr)
        finally:
            os.unlink(script)
