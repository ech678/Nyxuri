pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

// Connected category filter chips (M3.ButtonGroup; hidden in staggered notes mode)
HorizontalFadeFlickable {
    id: root

    property var categories: []
    property string activeCategory: "all"
    readonly property bool overflows: width > 0 && categoryGroup.implicitWidth > width + 0.5
    readonly property real edgePadding: overflows ? fadeWidth : 0

    signal categorySelected(string value)

    function categoryDefinitions() {
        return [
            {
                value: "all",
                label: I18n.tr("All"),
                icon: "apps",
                tooltip: ""
            },
            {
                value: "pinned",
                label: I18n.tr("Pinned"),
                icon: "keep",
                tooltip: ""
            },
            {
                value: "image",
                label: I18n.tr("Images"),
                icon: "image",
                tooltip: ""
            },
            {
                value: "link",
                label: I18n.tr("Links"),
                icon: "link",
                tooltip: ""
            },
            {
                value: "code",
                label: I18n.tr("Code"),
                icon: "code",
                tooltip: ""
            },
            {
                value: "color",
                label: I18n.tr("Colors"),
                icon: "palette",
                tooltip: ""
            },
            {
                value: "file",
                label: I18n.tr("Files"),
                icon: "description",
                tooltip: ""
            }
        ];
    }

    function syncSelectedIndex() {
        const list = Array.isArray(root.categories) ? root.categories : [];
        const idx = list.findIndex(entry => String(entry && entry.value !== undefined ? entry.value : "") === root.activeCategory);
        categoryGroup.selectedIndex = idx;
    }

    Layout.fillWidth: true
    implicitHeight: categoryGroup.implicitHeight
    fadeWidth: M3Tokens.dp(20)
    contentWidth: categoryGroup.implicitWidth + edgePadding * 2
    contentHeight: categoryGroup.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onActiveCategoryChanged: {
        root.syncSelectedIndex();
        Qt.callLater(root.revealActive);
    }
    onCategoriesChanged: {
        root.syncSelectedIndex();
        Qt.callLater(root.revealActive);
    }
    onWidthChanged: Qt.callLater(root.revealActive)
    onContentWidthChanged: Qt.callLater(root.revealActive)
    Component.onCompleted: {
        root.syncSelectedIndex();
        Qt.callLater(root.revealActive);
    }

    function revealActive() {
        if (!root.overflows) {
            root.contentX = 0;
            return;
        }
        const index = root.categories.findIndex(entry => String(entry && entry.value !== undefined ? entry.value : "") === root.activeCategory);
        if (index < 0)
            return;
        root.revealItem(categoryGroup.segmentItemAt(index), root.fadeWidth);
    }

    M3.ButtonGroup {
        id: categoryGroup
        x: root.edgePadding
        variant: "connected"
        size: "xs"
        buttonVariant: "tonal"
        selectionMode: "single"
        selectionRequired: true
        model: root.categories
        onItemClicked: idx => {
            const entry = idx >= 0 && idx < root.categories.length ? root.categories[idx] : null;
            root.categorySelected(String(entry && entry.value !== undefined ? entry.value : "all"));
        }
    }
}
