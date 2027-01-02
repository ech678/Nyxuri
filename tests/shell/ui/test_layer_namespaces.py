"""Layer-shell namespace, floating window title, and compositor blur seam contracts.

Locks the Stage 1 United Design & Blur invariants:
1. Every WlrLayershell.namespace in live shell/ QML follows one of three clean
   groups: nyxuri-shell-* (interactive/visual), nyxuri-(overview-)wallpaper
   (wallpaper backdrop), or nyxuri-sys-* (invisible/utility).
2. Every FloatingWindow in live shell/ uses a canonical nyxuri-* title matched
   by niri_config.py / compositor rules.
3. Umbriel owns blur natively (client_requests = false) with noise = 0.001,
   no GTK blur_client_requests workarounds, [animation.layers] enabled = true,
   no Kitty window rules in Niri/Umbriel, no ^org\\.quickshell$ opacity override
   (inherits global focused/unfocused opacity + animation uniformly), and
   exposes supportsBlurRegions = false in shell/plugins/umbriel/Driver.qml
   (true in shell/plugins/niri/Driver.qml), with blurFollowsCompositorRules gone.
4. CompositorBlurRegion preserves 1px rounded-edge inset and window-bounds clip,
   without emptyBlurRegion or compositorFollowsRules pass-through branches.
"""

from __future__ import annotations

import re
import unittest

from tests.shell._scan import live_files
from tests.utils import REPO_ROOT, SHELL_DIR

NAMESPACE_RE = re.compile(r'WlrLayershell\.namespace\s*:\s*"([^"]+)"')
ALLOWED_NAMESPACE_RE = re.compile(
    r"^(nyxuri-shell-[a-z0-9-]+|nyxuri-sys-[a-z0-9-]+|nyxuri-wallpaper|nyxuri-overview-wallpaper)$"
)
CANONICAL_FLOATING_TITLES = {
    "nyxuri-settings",
    "nyxuri-file-picker",
    "nyxuri-color-picker",
}


class TestLayerNamespacesAndBlurSeams(unittest.TestCase):
    def test_all_live_layer_namespaces_follow_canonical_grammar(self) -> None:
        found = []
        violations = []
        for path in live_files(SHELL_DIR, (".qml",)):
            rel = path.relative_to(SHELL_DIR)
            if len(rel.parts) >= 2 and rel.parts[:2] == ("scripts", "dev"):
                continue
            text = path.read_text(encoding="utf-8")
            for match in NAMESPACE_RE.finditer(text):
                ns = match.group(1)
                found.append((rel.as_posix(), ns))
                if not ALLOWED_NAMESPACE_RE.match(ns):
                    violations.append(f"{rel.as_posix()}: {ns!r}")

        self.assertGreaterEqual(len(found), 18, "Expected at least 18 live layer namespaces")
        self.assertEqual(violations, [], f"Non-canonical WlrLayershell.namespace values: {violations}")

    def test_floating_window_titles_match_niri_config_rule(self) -> None:
        niri_cfg = (SHELL_DIR / "scripts" / "system" / "niri_config.py").read_text(encoding="utf-8")
        for title in CANONICAL_FLOATING_TITLES:
            self.assertIn(title, niri_cfg, f"niri_config.py missing floating window title: {title}")

        color_picker = (
            SHELL_DIR / "plugins" / "wallpaper" / "components" / "WallpaperColorPicker.qml"
        ).read_text(encoding="utf-8")
        self.assertIn('title: "nyxuri-color-picker"', color_picker)

    def test_umbriel_blur_and_layer_animation_seams(self) -> None:
        anim = (REPO_ROOT / "plugins" / "umbriel" / "animation.toml").read_text(encoding="utf-8")
        self.assertRegex(anim, r"(?ms)\[animation\.layers\][^\[]*enabled\s*=\s*true")

        appearance = (REPO_ROOT / "plugins" / "umbriel" / "appearance.toml").read_text(encoding="utf-8")
        self.assertRegex(appearance, r"(?ms)\[appearance\.blur\][^\[]*client_requests\s*=\s*false")
        self.assertRegex(appearance, r"(?ms)\[appearance\.blur\][^\[]*noise\s*=\s*0\.001\b")

        rules = (REPO_ROOT / "plugins" / "umbriel" / "rules.toml").read_text(encoding="utf-8")
        self.assertNotIn("nyxuri:dock", rules)
        self.assertNotIn('match.app_id = ["^kitty$"', rules)
        self.assertNotIn("blur_client_requests = false", rules)
        self.assertRegex(
            rules,
            r'(?ms)match\.app_id\s*=\s*"\^org\\\\\.quickshell\$"\s*\ndefault_floating\s*=\s*true\s*(?:\n\s*#|\n\s*\[\[)',
        )
        self.assertNotRegex(
            rules,
            r'(?ms)match\.app_id\s*=\s*"\^org\\\\\.quickshell\$"[^\[]*?opacity\s*=',
        )
        for token in ("dock", "desktop-cards", "popup"):
            self.assertIn(token, rules, f"plugins/umbriel/rules.toml missing overlay namespace token: {token}")

        niri_rules = (REPO_ROOT / "plugins" / "niri" / "rules.kdl").read_text(encoding="utf-8")
        self.assertNotIn('match app-id=r"^(kitty|scratchpad)$"', niri_rules)

        driver = (SHELL_DIR / "plugins" / "umbriel" / "Driver.qml").read_text(encoding="utf-8")
        self.assertIn("readonly property bool supportsBlurRegions: false", driver)
        self.assertNotIn("blurFollowsCompositorRules", driver)

        niri_driver = (SHELL_DIR / "plugins" / "niri" / "Driver.qml").read_text(encoding="utf-8")
        self.assertIn("readonly property bool supportsBlurRegions: true", niri_driver)
        self.assertNotIn("blurFollowsCompositorRules", niri_driver)

    def test_compositor_blur_region_inset_and_bounds_clip(self) -> None:
        src = (SHELL_DIR / "ui" / "effects" / "CompositorBlurRegion.qml").read_text(encoding="utf-8")
        self.assertIn("property real edgeInset: 1", src)
        self.assertIn("function _resolvedCornerRadius(", src)
        self.assertIn("id: windowClipRegion", src)
        self.assertNotIn("emptyBlurRegion", src)
        self.assertNotIn("compositorFollowsRules", src)


if __name__ == "__main__":
    unittest.main()
