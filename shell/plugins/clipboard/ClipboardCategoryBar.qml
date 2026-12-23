import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n

// Connected category filter chips (StyledButtonGroup; hidden in staggered notes mode)
Flickable {
    id: root

    property var categories: []
    property string activeCategory: "all"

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
    contentWidth: categoryGroup.implicitWidth
    contentHeight: categoryGroup.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    StyledButtonGroup {
        id: categoryGroup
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
