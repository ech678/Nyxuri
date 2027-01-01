import unittest

from tests.utils import SHELL_DIR

UI = SHELL_DIR / "ui" / "containers"
CLIPBOARD = SHELL_DIR / "plugins" / "clipboard" / "components"
SERVICES = SHELL_DIR / "services" / "surfaces"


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


class HorizontalFadeFlickableTest(unittest.TestCase):
    def test_shared_horizontal_flickable_fades_both_edges_only_when_overflowing(self):
        source = read(UI / "HorizontalFadeFlickable.qml")
        self.assertIn("import QtQuick.Effects", source)
        self.assertIn("StyledFlickable {", source)
        self.assertIn("property real fadeWidth: 24", source)
        self.assertIn("readonly property bool horizontalOverflow: contentWidth > width + 0.5", source)
        self.assertIn("if (width <= 0 || !horizontalOverflow)", source)
        self.assertIn("function fadeShouldBeActive(isStart: bool): bool", source)
        self.assertIn("function revealItem(item, margin)", source)
        self.assertIn("flickableDirection: Flickable.HorizontalFlick", source)
        self.assertIn("showVerticalScrollBar: false", source)
        self.assertIn("layer.enabled: root.visible && (root.leftFadeOpacity < 1 || root.rightFadeOpacity < 1)", source)
        self.assertIn("layer.effect: MultiEffect {", source)
        self.assertIn("maskEnabled: true", source)
        self.assertIn("maskSource: mask", source)
        self.assertIn("orientation: Gradient.Horizontal", source)
        self.assertIn("position: root.fadeFraction", source)
        self.assertIn("position: 1 - root.fadeFraction", source)
        self.assertIn("color: Qt.rgba(0, 0, 0, root.leftFadeOpacity)", source)
        self.assertIn("color: Qt.rgba(0, 0, 0, root.rightFadeOpacity)", source)
        self.assertIn("item.mapToItem(root.contentItem, 0, 0)", source)
        self.assertIn("Behavior on leftFadeOpacity", source)
        self.assertIn("Behavior on rightFadeOpacity", source)


class ClipboardCategoryBarOverflowTest(unittest.TestCase):
    def test_category_bar_uses_fade_flickable_with_safe_padding_and_keyboard_reveal(self):
        source = read(CLIPBOARD / "ClipboardCategoryBar.qml")
        self.assertIn("HorizontalFadeFlickable {", source)
        self.assertIn("readonly property bool overflows: width > 0 && categoryGroup.implicitWidth > width + 0.5", source)
        self.assertIn("readonly property real edgePadding: overflows ? fadeWidth : 0", source)
        self.assertIn("fadeWidth: M3Tokens.dp(20)", source)
        self.assertIn("contentWidth: categoryGroup.implicitWidth + edgePadding * 2", source)
        self.assertIn("x: root.edgePadding", source)
        self.assertIn("boundsBehavior: Flickable.StopAtBounds", source)
        self.assertIn("function syncSelectedIndex()", source)
        self.assertIn("onActiveCategoryChanged:", source)
        self.assertIn("onCategoriesChanged:", source)
        self.assertIn("Component.onCompleted:", source)
        self.assertIn("function revealActive()", source)
        self.assertIn("root.categories.findIndex(", source)
        self.assertIn("root.revealItem(categoryGroup.segmentItemAt(index), root.fadeWidth)", source)
        self.assertIn("M3.ButtonGroup {", source)
        self.assertIn('variant: "connected"', source)
        self.assertIn("onItemClicked: idx => {", source)
        self.assertIn("signal categorySelected(string value)", source)
        self.assertIn("function categoryDefinitions()", source)
        self.assertEqual(source.count('value: "'), 7)

    def test_shared_button_group_exposes_segments_and_accessible_names(self):
        group_src = read(SHELL_DIR / "ui" / "m3" / "ButtonGroup.qml")
        button_src = read(SHELL_DIR / "ui" / "m3" / "Button.qml")
        self.assertIn("function segmentItemAt(index)", group_src)
        self.assertIn("modelRepeater.itemAt(index)", group_src)
        self.assertIn("id: modelRepeater", group_src)
        self.assertIn("Accessible.role: Accessible.Button", button_src)
        self.assertIn("Accessible.name:", button_src)
        self.assertIn("hoverEnabled: true", button_src)
        self.assertFalse((SHELL_DIR / "ui" / "legacy" / "StyledButtonGroup.qml").exists())


class NotificationActionRowOverflowTest(unittest.TestCase):
    def test_action_row_uses_fade_flickable_and_reveals_focused_actions(self):
        source = read(SERVICES / "NotificationContent.qml")
        self.assertIn("readonly property bool actionOverflows: actionFlick.width > 0 && actionRow.implicitWidth > actionFlick.width + 0.5", source)
        self.assertIn("HorizontalFadeFlickable {", source)
        self.assertIn("id: actionFlick", source)
        self.assertIn("fadeWidth: M3Tokens.dp(20)", source)
        self.assertIn("property real edgePadding: delegateRoot.actionOverflows ? fadeWidth : 0", source)
        self.assertIn("contentWidth: actionRow.implicitWidth + edgePadding * 2", source)
        self.assertIn("x: actionFlick.edgePadding", source)
        self.assertIn("onActiveFocusChanged:", source)
        self.assertIn("actionFlick.revealItem(actionButton, actionFlick.fadeWidth)", source)
        self.assertIn("flickableDirection: Flickable.HorizontalFlick", source)
        self.assertIn("boundsBehavior: Flickable.StopAtBounds", source)
        self.assertIn("accessibleName: actionButton.modelData.text", source)
        self.assertIn("onClicked: root.manager.invokeAction(actionButton.modelData)", source)
        self.assertIn("root.manager.invokeDefaultAction(delegateRoot.modelData.notificationId)", source)
        self.assertIn("root.manager.dismissPopup(delegateRoot.modelData.notificationId)", source)
        self.assertIn("StyledListView {", source)
        self.assertIn("sanitizedBody()", source)
        self.assertNotIn("contentWidth: actionRow.implicitWidth\n", source)


if __name__ == "__main__":
    unittest.main()
