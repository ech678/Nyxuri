pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import "../../common"

M3.Surface {
    id: root
    required property QsMenuEntry menuEntry
    property bool forceIconColumn: false
    property bool forceSpecialInteractionColumn: false
    readonly property bool hasIcon: menuEntry.icon.length > 0
    readonly property bool hasSpecialInteraction: menuEntry.buttonType !== QsMenuButtonType.None

    signal dismiss
    signal openSubmenu(handle: QsMenuHandle)

    property real horizontalPadding: 12
    property real buttonRadius: M3Tokens.shape.small

    surfaceColor: menuEntry.isSeparator ? Appearance.colors.colOutlineVariant : "transparent"
    radius: menuEntry.isSeparator ? 0 : root.buttonRadius
    enabled: !menuEntry.isSeparator
    opacity: 1
    animateRadius: false

    implicitWidth: contentItem.implicitWidth + horizontalPadding * 2
    implicitHeight: menuEntry.isSeparator ? 1 : 36
    Layout.topMargin: menuEntry.isSeparator ? 4 : 0
    Layout.bottomMargin: menuEntry.isSeparator ? 4 : 0
    Layout.fillWidth: true

    HoverHandler {
        id: rowHover
        enabled: !root.menuEntry.isSeparator
    }

    M3.StateLayer {
        anchors.fill: parent
        enabled: !root.menuEntry.isSeparator
        hovered: rowHover.hovered
        color: M3Tokens.color.m3primary
        radius: root.radius
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        enabled: !root.menuEntry.isSeparator
        onTapped: {
            if (root.menuEntry.hasChildren) {
                root.openSubmenu(root.menuEntry);
                return;
            }
            root.menuEntry.triggered();
            root.dismiss();
        }
    }

    RowLayout {
        id: contentItem
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            right: parent.right
            leftMargin: root.horizontalPadding
            rightMargin: root.horizontalPadding
        }
        spacing: 8
        visible: !root.menuEntry.isSeparator

        Item {
            visible: root.hasSpecialInteraction || root.forceSpecialInteractionColumn
            implicitWidth: 20
            implicitHeight: 20

            Loader {
                anchors.fill: parent
                active: root.menuEntry.buttonType === QsMenuButtonType.RadioButton
                sourceComponent: MaterialSymbol {
                    text: root.menuEntry.checkState === Qt.Checked ? "radio_button_checked" : "radio_button_unchecked"
                    iconSize: 20
                }
            }

            Loader {
                anchors.fill: parent
                active: root.menuEntry.buttonType === QsMenuButtonType.CheckBox && root.menuEntry.checkState !== Qt.Unchecked
                sourceComponent: MaterialSymbol {
                    text: root.menuEntry.checkState === Qt.PartiallyChecked ? "check_indeterminate_small" : "check"
                    iconSize: 20
                }
            }
        }

        Item {
            visible: root.hasIcon || root.forceIconColumn
            implicitWidth: 20
            implicitHeight: 20

            Loader {
                anchors.centerIn: parent
                active: root.menuEntry.icon.length > 0
                sourceComponent: IconImage {
                    asynchronous: true
                    source: root.menuEntry.icon
                    implicitSize: 20
                    mipmap: true
                }
            }
        }

        StyledText {
            id: label
            text: root.menuEntry.text
            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.font
            Layout.fillWidth: true
        }

        Loader {
            active: root.menuEntry.hasChildren
            sourceComponent: MaterialSymbol {
                text: "chevron_right"
                iconSize: 20
            }
        }
    }
}
