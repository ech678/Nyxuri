import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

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

    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: root.icon
            renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: Appearance.colors.colOnSurfaceVariant
            font.family: Fonts.materialSymbolsOutlined
            font.pixelSize: NexusStyle.icon.small
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: root.title
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: Appearance.colors.colOnSurface
            font.family: Fonts.ui
            font.bold: true
            font.pixelSize: NexusStyle.font.titleLarge
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            Layout.fillWidth: true
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        StyledButtonGroup {
            currentValue: root.currentTab
            model: [({
                        "value": 0,
                        "label": I18n.tr("Conditions")
                    }), ({
                        "value": 1,
                        "label": I18n.tr("Air quality")
                    }), ({
                        "value": 2,
                        "label": I18n.tr("Wind")
                    })]
            onValueSelected: value => {
                return root.tabSelected(value);
            }
        }

        Item {
            Layout.fillWidth: true
        }

        Text {
            visible: root.currentTab >= 3
            text: root.extraLabel
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            color: Appearance.colors.colPrimary
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.bodySmall
            font.bold: true
            Layout.alignment: Qt.AlignVCenter
        }

        IconButton {
            id: moreButton

            Layout.alignment: Qt.AlignVCenter
            controlSize: 36
            iconName: "more_horiz"
            iconSize: 20
            iconColor: Appearance.colors.colOnSurfaceVariant
            selected: root.currentTab >= 3 || extraMenu.opened
            selectedIconColor: Appearance.colors.colOnPrimaryContainer
            accessibleName: root.moreAccessibleName
            normalContainerColor: Appearance.colors.colLayer2
            selectedContainerColor: Appearance.colors.colPrimaryContainer
            hoverStateLayerColor: Appearance.colors.colLayer4
            pressedStateLayerColor: Appearance.colors.colLayer4Active
            onClicked: extraMenu.opened ? extraMenu.close() : extraMenu.open()

            WeatherMetricMenu {
                id: extraMenu

                anchorItem: moreButton
                selectedValue: root.currentTab
                openAbove: root.menuOpenAbove
                options: root.extraOptions
                onValueSelected: value => {
                    return root.tabSelected(value);
                }
            }
        }
    }
}
