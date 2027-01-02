import unittest

from tests.utils import SHELL_DIR

VIEW = SHELL_DIR / "plugins" / "sidebars" / "dashboard" / "weather" / "WeatherView.qml"


class WeatherScrollChromeTest(unittest.TestCase):
    def test_scroll_viewport_masks_bottom_corners_to_card_radius(self):
        text = VIEW.read_text(encoding="utf-8")
        self.assertIn("maskCornerRadius: 26", text)
        self.assertIn("maskTopCorners: true", text)
        self.assertIn("maskBottomCorners: true", text)
        self.assertIn("height: 26", text)
        self.assertNotIn("Only the full-bleed background needs a rounded offscreen mask", text)
        flickable = (SHELL_DIR / "plugins" / "sidebars" / "common" / "SidebarFlickable.qml").read_text(encoding="utf-8")
        self.assertIn("layer.effect: RoundedMaskEffect", flickable)
        self.assertNotIn("Qt5Compat", flickable)
        self.assertIn("topLeftRadius: root.maskTopCorners ? root.maskCornerRadius : 0", flickable)
        self.assertIn("bottomRightRadius: root.maskBottomCorners ? root.maskCornerRadius : 0", flickable)


if __name__ == "__main__":
    unittest.main()
