import re
import unittest

from tests.utils import SHELL_DIR

LAUNCHER = SHELL_DIR / "plugins" / "launcher"
LOCK_CARDS = SHELL_DIR / "plugins" / "lock" / "cards"
LOCK = SHELL_DIR / "plugins" / "lock"
REGION = SHELL_DIR / "plugins" / "regionselector"
UI = SHELL_DIR / "ui"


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


class SpotlightViewportMaskTest(unittest.TestCase):
    VIEWS = {
        "AppGridView.qml": ("root.width", "root.height", "root.maskRadius"),
        "WallpaperGridView.qml": ("root.width", "root.height", "root.maskRadius"),
        "CaelestiaResultList.qml": ("listView.width", "listView.height", "listView.maskRadius"),
    }

    def test_views_mask_their_own_rounded_viewport_and_carry_footer_space(self):
        for name, (width, height, radius) in self.VIEWS.items():
            source = read(LAUNCHER / "views" / name)
            self.assertIn("import Qt5Compat.GraphicalEffects", source, name)
            self.assertRegex(source, r"property real viewportMaskRadius:", name)
            self.assertRegex(source, r"property real bottomSpacer:", name)
            self.assertRegex(source, r"layer\.effect:\s*OpacityMask\s*\{", name)
            self.assertRegex(source, r"width:\s*" + re.escape(width), name)
            self.assertRegex(source, r"height:\s*" + re.escape(height), name)
            for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
                self.assertRegex(source, corner + r":\s*" + re.escape(radius), name)
            self.assertRegex(source, r"footer:\s*Item\s*\{[\s\S]*?height:\s*root\.bottomSpacer", name)

    def test_search_results_view_forwards_viewport_options(self):
        source = read(LAUNCHER / "views" / "SearchResultsView.qml")
        self.assertRegex(source, r"property real viewportMaskRadius:")
        self.assertRegex(source, r"property real bottomSpacer:")
        self.assertRegex(source, r"viewportMaskRadius:\s*root\.viewportMaskRadius")
        self.assertRegex(source, r"bottomSpacer:\s*root\.bottomSpacer")

    def test_panel_height_includes_footer_space_and_passes_mask_radii(self):
        source = read(LAUNCHER / "components" / "SpotlightResultsPanel.qml")
        self.assertRegex(source, r"resultMaskRadius:\s*M3Tokens\.innerRadius\(style\.resultRadius,\s*style\.resultPadding\)")
        self.assertRegex(
            source,
            r"wallpaperMaskRadius:\s*M3Tokens\.innerRadius\(style\.resultRadius,\s*style\.wallpaperPanelPadding\)",
        )
        self.assertRegex(source, r"resultBottomSpacer:\s*root\.resultMaskRadius\s*\+\s*M3Tokens\.spacing\.small")
        heights = block(source, "readonly property int targetHeight:")
        self.assertGreaterEqual(heights.count("root.resultBottomSpacer"), 3)
        self.assertEqual(source.count("bottomSpacer: root.resultBottomSpacer"), 4)
        self.assertEqual(source.count("viewportMaskRadius: root."), 4)
        self.assertIn("viewportMaskRadius: root.wallpaperMaskRadius", source)
        self.assertNotIn("layer.effect: OpacityMask", source)


class SplitMenuPopupMaskTest(unittest.TestCase):
    def test_popup_list_gets_rounded_viewport_footer_and_concentric_rows(self):
        source = read(UI / "SplitMenuButton.qml")
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertRegex(source, r"menuListSpacer:\s*M3Tokens\.dp\(16\)")
        self.assertRegex(
            source,
            r"menuListMaskRadius:\s*M3Tokens\.innerRadius\(M3Tokens\.shape\.large,\s*root\.menuPadding\)",
        )
        self.assertIn("root.menuListSpacer", block(source, "readonly property real menuPreferredHeight:"))
        self.assertRegex(source, r"clip:\s*true")
        self.assertRegex(source, r"background:\s*M3\.Surface\s*\{[\s\S]*?radius:\s*M3Tokens\.shape\.large")
        menu_list = block(source, "StyledListView {")
        self.assertRegex(menu_list, r"layer\.effect:\s*OpacityMask\s*\{")
        self.assertRegex(menu_list, r"width:\s*menuList\.width")
        self.assertRegex(menu_list, r"height:\s*menuList\.height")
        for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
            self.assertRegex(menu_list, corner + r":\s*menuList\.maskRadius")
        self.assertRegex(
            menu_list,
            r"footer:\s*Item\s*\{[\s\S]*?height:\s*root\.filteredModel\.length\s*>\s*0\s*\?\s*root\.menuListSpacer\s*:\s*0",
        )
        self.assertRegex(menu_list, r"M3\.Surface\s*\{[\s\S]*?radius:\s*root\.menuListMaskRadius")
        for token in ("optionsPopup", "closePolicy:", "onClosed:", "updatePopupGeometry"):
            self.assertIn(token, source)


class LockNotificationMaskTest(unittest.TestCase):
    def test_notification_list_masks_to_card_corners_and_adds_footer_space(self):
        source = read(LOCK_CARDS / "NotificationCard.qml")
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertRegex(source, r"listBottomSpacer:\s*M3Tokens\.shape\.large\s*\+\s*M3Tokens\.spacing\.small")
        for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
            self.assertRegex(
                source,
                r"list" + corner[0].upper() + corner[1:] + r":\s*Math\.max\(0,\s*root\." + corner + r"\s*-\s*root\.cardMargin\)",
            )
        view = item_block(source, "id: listView")
        self.assertRegex(view, r"clip:\s*true")
        self.assertRegex(view, r"layer\.effect:\s*OpacityMask\s*\{")
        self.assertRegex(view, r"width:\s*listView\.width")
        self.assertRegex(view, r"height:\s*listView\.height")
        for corner in ("topLeftRadius", "topRightRadius", "bottomLeftRadius", "bottomRightRadius"):
            self.assertRegex(view, corner + r":\s*root\.list" + corner[0].upper() + corner[1:])
        self.assertRegex(view, r"footer:\s*Item\s*\{[\s\S]*?height:\s*root\.listBottomSpacer")


class SharedControlRoundingTest(unittest.TestCase):
    def test_menu_rows_are_concentric_with_menu_surface(self):
        menu = read(UI / "containers" / "StyledMenu.qml")
        self.assertRegex(menu, r"padding:\s*8\b")
        self.assertRegex(menu, r"radius:\s*Appearance\.rounding\.small")
        item = read(UI / "containers" / "StyledMenuItem.qml")
        self.assertRegex(
            item,
            r"radius:\s*M3Tokens\.innerRadius\(Appearance\.rounding\.small,\s*8\)",
        )
        self.assertRegex(item, r"radius:\s*parent\.radius")

    def test_urgent_notification_icon_and_image_share_one_shape(self):
        source = read(UI / "NotificationVisual.qml")
        self.assertRegex(
            source,
            r"readonly property real tileRadius:\s*root\.isUrgent\s*\?\s*Appearance\.rounding\.normal\s*:\s*root\.width\s*/\s*2",
        )
        self.assertEqual(source.count("radius: root.tileRadius"), 2)

    def test_region_selection_frame_is_square_to_match_scrim_cutout(self):
        source = read(REGION / "RegionSelectionWindow.qml")
        frame = item_block(source, "id: selectionFrame")
        self.assertRegex(frame, r"radius:\s*0\b")
        self.assertRegex(frame, r"border\.width:\s*2\b")
        self.assertRegex(frame, r"visible:\s*root\.hasSelection")
        self.assertNotIn("Appearance.rounding.extraSmall", source)

    def test_m3_state_layer_ripple_uses_parent_corner_mask(self):
        source = read(UI / "m3" / "StateLayer.qml")
        self.assertIn("import QtQuick.Shapes", source)
        self.assertNotIn("import Qt5Compat", source)
        ripple = block(source, "id: rippleShapeComp")
        self.assertIn("ShapePath {", ripple)
        self.assertIn("RadialGradient {", ripple)
        self.assertIn("preferredRendererType: Shape.CurveRenderer", ripple)
        self.assertIn("asynchronous: false", ripple)
        self.assertNotIn('fillColor: "transparent"', ripple)
        self.assertIn("fillColor: Qt.alpha(root.pressedColor, 1.0)", ripple)
        for corner in ("topLeftRadius", "topRightRadius", "bottomRightRadius", "bottomLeftRadius"):
            self.assertIn(f"root._clampCorner(root.{corner})", ripple)


class LockMorphContentMaskTest(unittest.TestCase):
    def test_morph_transition_masks_content_without_touching_shadow_layer(self):
        source = read(SHELL_DIR / "plugins" / "lock" / "CaelestiaLock.qml")
        self.assertIn("import QtQuick.Effects", source)
        self.assertIn("import Qt5Compat.GraphicalEffects", source)
        self.assertIn(
            "readonly property bool contentMaskActive: root.contentOpacity > 0 && (root.isExiting || root.morphProgress < 0.999 || root.contentScale < 0.999)",
            source,
        )
        container = item_block(source, "id: morphContainer")
        self.assertIn("clip: true", container)
        self.assertIn("layer.enabled: true", container)
        self.assertRegex(container, r"layer\.effect:\s*MultiEffect\s*\{[\s\S]*?shadowEnabled:\s*true")
        self.assertIn("shadowBlur: 0.8", container)
        self.assertIn("shadowVerticalOffset: 8", container)
        self.assertNotIn("maskEnabled", container)
        clip = item_block(source, "id: contentClip")
        self.assertIn("anchors.fill: parent", clip)
        self.assertIn("clip: true", clip)
        self.assertIn("layer.enabled: root.contentMaskActive", clip)
        self.assertRegex(clip, r"layer\.effect:\s*OpacityMask\s*\{")
        mask = block(clip, "maskSource: Rectangle")
        self.assertIn("width: contentClip.width", mask)
        self.assertIn("height: contentClip.height", mask)
        self.assertIn("radius: morphContainer.radius", mask)
        self.assertIn("color: \"white\"", mask)
        self.assertIn("antialiasing: true", mask)
        self.assertIn("LockContent {", clip)
        self.assertIn("id: lockContent", clip)
        self.assertIn("opacity: root.contentOpacity", clip)
        self.assertIn("scale: root.contentScale", clip)
        self.assertIn("visible: opacity > 0 || root.morphProgress > 0.96", clip)
        self.assertIn("id: safetyFallbackTimer", source)
        self.assertIn("root.morphProgress = 1;", source)


class AuthPillClippingTest(unittest.TestCase):
    def test_auth_pill_removes_rectangular_clip_and_keeps_rounded_ripple(self):
        source = read(LOCK_CARDS / "AuthCard.qml")
        frame = item_block(source, "id: inputFrame")
        frame_head = frame[:frame.index("M3.StateLayer {")]
        self.assertIn("radius: height / 2", frame_head)
        self.assertNotIn("clip: true", frame_head)
        self.assertIn("M3.StateLayer {", frame)
        self.assertIn("id: inputStateLayer", frame)
        self.assertIn("radius: inputFrame.radius", frame)
        self.assertIn("inputStateLayer.startRipple(mouse.x, mouse.y)", frame)
        self.assertEqual(source.count("clip: true"), 1)
        mid = item_block(source, "Layout.fillWidth: true\n                Layout.fillHeight: true\n                clip: true")
        self.assertIn("PasswordCapture {", mid)
        self.assertIn("ListModel {", mid)
        self.assertIn("id: dotsList", mid)
        self.assertIn("enterButton", frame)
        self.assertIn("frameMouse", frame)
        self.assertIn("capture.forceActiveFocus();", frame)
        self.assertIn("root.requestUnlock();", frame)
        self.assertIn("onKeyPressed: event => {", source)
        self.assertIn("Qt.Key_Return", source)

    def test_password_capture_accessibility_and_error_feedback_survive(self):
        capture = read(LOCK / "components" / "PasswordCapture.qml")
        self.assertIn("Accessible.role: Accessible.EditableText", capture)
        self.assertIn("Accessible.name: I18n.tr(\"Password\")", capture)
        self.assertIn("signal keyPressed(var event)", capture)
        self.assertIn("Keys.onPressed: event => {", capture)
        self.assertIn("Qt.Key_Backspace", capture)
        self.assertIn("function forceAuthFocus()", capture)
        content = read(LOCK / "components" / "LockContent.qml")
        self.assertIn("id: errorMessage", content)
        self.assertIn("root.context && root.context.showFailure", content)
        self.assertIn("I18n.tr(\"Incorrect password. Try again.\")", content)


if __name__ == "__main__":
    unittest.main()
