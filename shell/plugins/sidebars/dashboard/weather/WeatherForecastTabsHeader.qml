import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

ColumnLayout {
    id: root

    property string title: ""
    property string icon: ""
    property var extraOptions: []
    property int currentTab: 0
    property string moreAccessibleName: ""
    property bool menuOpenAbove: false
    readonly property string extraLabel: {
        for (let i = 0; i < root.extraOptions.length; ++i) {
            if (Number(root.extraOptions[i].value) === root.currentTab)
                return root.extraOptions[i].label;
        }
        return "";
    }

    signal tabSelected(int value)

    spacing: M3Tokens.dp(10)

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.icon
            iconSize: M3Tokens.size.iconS
            color: M3Tokens.color.m3onSurfaceVariant
            Layout.alignment: Qt.AlignVCenter
        }

        M3.Label {
            Layout.alignment: Qt.AlignVCenter
            role: "titleLarge"
            emphasized: true
            text: root.title
            color: M3Tokens.color.m3onSurface
        }

        Item {
            Layout.fillWidth: true
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.dp(10)

        M3.ButtonGroup {
            variant: "connected"
            size: "xs"
            selectionMode: "single"
            selectionRequired: true
            selectedIndex: root.currentTab >= 0 && root.currentTab <= 2 ? root.currentTab : -1
            model: [
                { "text": I18n.tr("Conditions") },
                { "text": I18n.tr("Air quality") },
                { "text": I18n.tr("Wind") }
            ]
            onItemClicked: idx => root.tabSelected(idx)
        }

        Item {
            Layout.fillWidth: true
        }

        M3.Label {
            visible: root.currentTab >= 3
            Layout.alignment: Qt.AlignVCenter
            role: "bodySmall"
            emphasized: true
            text: root.extraLabel
            color: M3Tokens.color.m3primary
        }

        M3.IconButton {
            id: moreButton
            Layout.alignment: Qt.AlignVCenter
            size: "s"
            variant: (root.currentTab >= 3 || extraMenu.opened) ? "tonal" : "standard"
            toggleable: true
            autoToggle: false
            checked: root.currentTab >= 3 || extraMenu.opened
            icon: "more_horiz"
            accessibleName: root.moreAccessibleName
            onClicked: extraMenu.opened ? extraMenu.close() : extraMenu.open()

            WeatherMetricMenu {
                id: extraMenu
                anchorItem: moreButton
                selectedValue: root.currentTab
                openAbove: root.menuOpenAbove
                options: root.extraOptions
                onValueSelected: value => root.tabSelected(value)
            }
        }
    }
}
