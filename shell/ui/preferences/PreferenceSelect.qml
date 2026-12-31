import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// Dropdown select row (Caelestia Nexus proportions on M3Tokens): clicking the
// row opens the tonal SplitMenuButton dropdown; reset button is lazy-loaded.
ConnectedRect {
    id: root

    property alias label: titleLabel.text
    property string subtext: ""
    property string icon: ""
    property alias model: splitButton.model
    property alias currentValue: splitButton.currentValue
    property alias fallbackText: splitButton.fallbackText
    property alias searchable: splitButton.searchable
    property alias searchPlaceholder: splitButton.searchPlaceholder
    property var inputRegionService: null
    property bool modified: false
    property string resetTooltip: ""

    signal selected(string value)
    signal resetRequested

    function closeMenu() {
        splitButton.closeMenu();
    }

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + M3Tokens.padding.medium * 2
    clip: false
    z: 0

    M3.StateLayer {
        id: stateLayer

        anchors.fill: parent
        color: M3Tokens.color.m3onSurface
        hovered: rowPress.containsMouse
        pressed: rowPress.pressed
    }

    MouseArea {
        id: rowPress

        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: splitButton.toggleMenu()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            visible: root.icon.length > 0
            Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
            text: root.icon
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: M3Tokens.color.m3onSurfaceVariant
        }

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: titleLabel

                Layout.fillWidth: true
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext.length > 0
                text: root.subtext
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
            }
        }

        Loader {
            active: root.modified
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: M3.IconButton {
                id: resetBtn

                size: "xs"
                variant: "standard"
                icon: "restart_alt"
                accessibleName: root.resetTooltip.length > 0 ? root.resetTooltip : I18n.tr("Reset to default")
                onClicked: root.resetRequested()

                PopupToolTip {
                    extraVisibleCondition: resetBtn.hovered
                    text: resetBtn.accessibleName
                }
            }
        }

        SplitMenuButton {
            id: splitButton

            inputRegionService: root.inputRegionService
            onValueSelected: value => root.selected(value)
        }
    }
}
