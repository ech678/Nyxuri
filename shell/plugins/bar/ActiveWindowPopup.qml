import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    property var window: CompositorDriver.focusedWindow
    property string workspaceLabel: ""

    implicitWidth: 330
    implicitHeight: content.implicitHeight + 24
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1
    border.width: 1
    border.color: Appearance.colors.colOutlineVariant

    ColumnLayout {
        id: content

        anchors {
            fill: parent
            margins: 12
        }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2

                IconImage {
                    anchors.centerIn: parent
                    source: root.window ? String(root.window.iconPath || "") : ""
                    implicitSize: 24
                    visible: source !== ""
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "window"
                    iconSize: 20
                    color: Appearance.colors.colOnLayer2
                    visible: !root.window || !root.window.iconPath
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: root.window ? String(root.window.title || root.window.appId || "") : I18n.tr("No active window")
                    font.pixelSize: NexusStyle.font.bodyMedium * BarScale.font
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: {
                        const parts = [];
                        if (root.window && root.window.appId)
                            parts.push(String(root.window.appId));
                        if (root.workspaceLabel.length > 0)
                            parts.push(root.workspaceLabel);
                        return parts.length > 0 ? parts.join(" · ") : I18n.tr("Desktop");
                    }
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnLayer2
                    elide: Text.ElideRight
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                Layout.fillWidth: true
            }

            Rectangle {
                width: 108
                height: 34
                radius: 17
                color: closeArea.containsMouse ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer2
                visible: root.window !== null

                StyledText {
                    anchors.centerIn: parent
                    text: I18n.tr("Close window")
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnLayer2
                }

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.window && typeof CompositorDriver.closeWindow === "function")
                            CompositorDriver.closeWindow(Number(root.window.id));
                    }
                }
            }
        }
    }
}
