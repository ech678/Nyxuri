import unittest

from tests.utils import SHELL_DIR


class BarUiRadiusContractsTest(unittest.TestCase):
    def _read(self, relative):
        return (SHELL_DIR / relative).read_text(encoding="utf-8")

    def test_live_editor_rounds_viewport_and_keeps_bottom_clearance(self):
        text = self._read("plugins/bar/settings/BarLiveEditorWindow.qml")
        self.assertIn("readonly property real viewportRadius: 20", text)
        self.assertIn("layer.effect: OpacityMask", text)
        self.assertIn("bottomLeftRadius: root.viewportRadius", text)
        self.assertIn("bottomRightRadius: root.viewportRadius", text)
        self.assertIn("topLeftRadius: flick.contentY > 0.5 ? root.viewportRadius : 0", text)
        self.assertIn("topRightRadius: flick.contentY > 0.5 ? root.viewportRadius : 0", text)
        self.assertIn("contentHeight: editorHost.implicitHeight", text)
        self.assertIn("headerRow.implicitHeight + flick.contentHeight + M3Tokens.padding.large * 3", text)
        self.assertIn("id: bottomSpacer", text)
        self.assertIn("height: root.viewportRadius", text)
        self.assertIn("y: editorHost.contentNaturalHeight", text)

    def test_zen_palette_canvas_clips_rounded_pad_before_grid(self):
        text = self._read("plugins/wallpaper/ZenPaletteEditor.qml")
        self.assertIn("const radius = Math.min(pad.radius, width / 2, height / 2)", text)
        self.assertIn("ctx.quadraticCurveTo(width, 0, width, radius)", text)
        clip_at = text.index("ctx.clip();")
        dots_at = text.index('ctx.fillStyle = "#22888888"')
        self.assertLess(clip_at, dots_at)
        self.assertIn("id: wheel", text)

    def test_visual_picker_masks_preview_box_for_bar_style_only(self):
        text = self._read("plugins/bar/components/PreferenceVisualPicker.qml")
        self.assertIn('layer.enabled: root.previewMode === "barStyle"', text)
        self.assertIn("radius: previewBox.radius", text)
        self.assertIn('visible: root.previewMode === "edge"', text)
        self.assertIn("radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)", text)

    def test_media_popup_single_surface_and_thumb_mask(self):
        popup = self._read("plugins/bar/widgets/media/BarMediaPopup.qml")
        self.assertIn('color: "transparent"', popup)
        self.assertIn("layer.effect: OpacityMask", popup)
        self.assertIn("thumbImage.status !== Image.Ready", popup)
        self.assertNotIn("border.width: 1", popup)
        media = self._read("plugins/bar/widgets/media/Media.qml")
        self.assertIn("implicitWidth: popupCard.implicitWidth", media)
        self.assertNotIn("popupCard.implicitWidth + 16", media)
        styled = self._read("plugins/bar/common/StyledPopup.qml")
        self.assertIn("readonly property real margin: 8", styled)
        self.assertIn("radius: Appearance.rounding.large + 5", styled)

    def test_systray_menu_stack_masks_to_inner_radius(self):
        text = self._read("plugins/bar/widgets/tray/SysTrayMenu.qml")
        self.assertIn("layer.effect: OpacityMask", text)
        self.assertIn("radius: Math.max(0, popupBackground.radius - popupBackground.padding)", text)
        self.assertIn("margins: popupBackground.padding", text)

    def test_capsule_fused_corners_and_state_layer_match(self):
        capsule = self._read("plugins/bar/host/BarCapsule.qml")
        self.assertIn("(root.separateCorners ? root.fullRadius : root.startRadius)", capsule)
        self.assertIn("(root.separateCorners ? root.fullRadius : (root.vertical ? root.endRadius : root.startRadius))", capsule)
        for corner in ("topLeftRadius: root.computedTL", "topRightRadius: root.computedTR", "bottomLeftRadius: root.computedBL", "bottomRightRadius: root.computedBR"):
            self.assertIn(corner, capsule)

    def test_weather_popup_header_top_radius_is_concentric(self):
        text = self._read("plugins/bar/widgets/WeatherPopup.qml")
        self.assertIn("topLeftRadius: Appearance.rounding.large + 5 - 8", text)
        self.assertIn("topRightRadius: Appearance.rounding.large + 5 - 8", text)
        self.assertNotIn("Layout.topMargin: -8", text)


if __name__ == "__main__":
    unittest.main()
