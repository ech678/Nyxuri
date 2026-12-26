import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

// Connected category filter chips (StyledButtonGroup; hidden in staggered notes mode)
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

    Layout.fillWidth: true
    implicitHeight: categoryGroup.implicitHeight
    fadeWidth: 20
    contentWidth: categoryGroup.implicitWidth + edgePadding * 2
    contentHeight: categoryGroup.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    onActiveCategoryChanged: Qt.callLater(root.revealActive)
    onWidthChanged: Qt.callLater(root.revealActive)
    onContentWidthChanged: Qt.callLater(root.revealActive)
    Component.onCompleted: Qt.callLater(root.revealActive)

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

    StyledButtonGroup {
        id: categoryGroup
        x: root.edgePadding
        model: root.categories
        currentValue: root.activeCategory
        buttonHeight: 32
        horizontalPadding: 14
        iconSize: NexusStyle.icon.small
        textPixelSize: NexusStyle.font.labelMedium
        contentSpacing: 6
        onValueSelected: value => root.categorySelected(String(value || "all"))
    }
}
