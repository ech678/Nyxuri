import unittest

from tests.utils import REPO_ROOT, SHELL_DIR

SHELL = SHELL_DIR
PLUGINS = REPO_ROOT / "plugins"


def read(path):
    return path.read_text(encoding="utf-8")


def block(source, marker):
    start = source.index("{", source.index(marker))
    depth = 0
    for end in range(start, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise ValueError("unclosed block: " + marker)


def item_block(source, id_marker):
    idx = source.index(id_marker)
    line_start = source.rfind("\n", 0, idx) + 1
    indent = len(source[line_start:idx]) - len(source[line_start:idx].lstrip())
    pos = line_start
    while pos > 0:
        prev_start = source.rfind("\n", 0, pos - 1) + 1
        line = source[prev_start:pos]
        if line.strip().endswith("{") and (len(line) - len(line.lstrip())) < indent:
            start = source.index("{", prev_start)
            depth = 0
            for end in range(start, len(source)):
                if source[end] == "{":
                    depth += 1
                elif source[end] == "}":
                    depth -= 1
                    if depth == 0:
                        return source[start:end + 1]
            raise ValueError("unclosed enclosing block: " + id_marker)
        pos = prev_start
    raise ValueError("enclosing block not found: " + id_marker)


class FloatingWindowCompositorCornersTest(unittest.TestCase):
    WINDOWS = {
        "services/FilePickerWindow.qml": ("outerBackground", "outerBackground"),
        "plugins/settings/NetworkConfigWindow.qml": ("windowBackground", "windowBackground"),
        "plugins/settings/ControlCenterWindow.qml": ("outerBackground", "outerBackground"),
        "plugins/wallpaper/WallpaperColorPicker.qml": ("background", "background"),
        "plugins/wallpaper/BezierCurveLayerEditor.qml": ("dialogBackground", "dialogBackground"),
    }

    def test_floating_windows_remain_full_bleed_toplevels_owned_by_the_compositor(self):
        for relative, (background_id, background_name) in self.WINDOWS.items():
            source = read(SHELL / relative)
            self.assertIn("FloatingWindow {", source, relative)
            self.assertIn('color: "transparent"', source, relative)
            self.assertIn(f"id: {background_id}", source, relative)
            background = item_block(source, f"id: {background_id}")
            self.assertNotIn("radius:", background, f"{relative} toplevel corners are compositor-owned")
            blur = block(source, "CompositorBlurRegion {")
            self.assertIn(f"backgroundItem: {background_name}", blur, relative)
            self.assertNotIn("radius:", blur, f"{relative} blur radius stays compositor-owned")

    def test_control_center_network_and_color_picker_blur_regions_target_their_windows(self):
        for relative, target in (
            ("plugins/settings/NetworkConfigWindow.qml", "targetWindow: root"),
            ("plugins/settings/ControlCenterWindow.qml", "targetWindow: root"),
            ("services/FilePickerWindow.qml", "targetWindow: root"),
            ("plugins/wallpaper/BezierCurveLayerEditor.qml", "targetWindow: root"),
            ("plugins/wallpaper/WallpaperColorPicker.qml", "targetWindow: window"),
        ):
            source = read(SHELL / relative)
            self.assertIn(target, block(source, "CompositorBlurRegion {"), relative)

    def test_niri_and_umbriel_supply_the_toplevel_corner_radius(self):
        niri_layout = read(PLUGINS / "niri" / "layout.kdl")
        self.assertIn("geometry-corner-radius 16", niri_layout)
        self.assertIn("clip-to-geometry true", niri_layout)
        for form in ("compact", "expressive"):
            form_layout = read(PLUGINS / "niri" / "__forms__" / "layout" / f"{form}.kdl")
            self.assertRegex(form_layout, r"geometry-corner-radius \d+")
        umbriel_appearance = read(PLUGINS / "umbriel" / "appearance.toml")
        self.assertRegex(umbriel_appearance, r"(?m)^corner_radius = 16$")
        niri_rules = read(PLUGINS / "niri" / "rules.kdl")
        self.assertIn('match app-id=r"^org\\.quickshell$"', niri_rules)
        self.assertIn("open-floating true", niri_rules)
        umbriel_rules = read(PLUGINS / "umbriel" / "rules.toml")
        self.assertIn('match.app_id = "^org\\\\.quickshell$"', umbriel_rules)
        self.assertIn("default_floating = true", umbriel_rules)


if __name__ == "__main__":
    unittest.main()
