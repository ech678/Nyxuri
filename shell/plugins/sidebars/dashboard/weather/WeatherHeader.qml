import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

Rectangle {
    id: root

    property string locationText: ""
    property string status: ""
    property bool loading: false
    property string updatedText: ""
    property color headerInk
    property color headerInkMuted
    property color headerErrorInk
    property real headerHeight: 62
    property real contentMargin: 16

    signal editRequested
    signal refreshRequested

    height: root.headerHeight + root.contentMargin
    color: "transparent"
    border.width: 0

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.contentMargin
        anchors.rightMargin: root.contentMargin
        anchors.topMargin: root.contentMargin
        height: root.headerHeight
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: "location_on"
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    color: root.headerInkMuted
                    font.family: Fonts.materialSymbolsOutlined
                    font.pixelSize: NexusStyle.icon.small
                    Layout.preferredWidth: 20
                    Layout.alignment: Qt.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    text: root.locationText || I18n.tr("Weather")
                    renderType: Fonts.renderType
                    font.hintingPreference: Fonts.hintingPreference
                    color: root.headerInk
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyLarge
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            IconButton {
                controlSize: 38
                Layout.alignment: Qt.AlignVCenter
                iconName: "edit"
                iconSize: 22
                iconColor: root.headerInk
                accessibleName: I18n.tr("Edit weather location")
                hoverStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.1)
                pressedStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.18)
                onClicked: root.editRequested()
            }

            IconButton {
                controlSize: 38
                Layout.alignment: Qt.AlignVCenter
                enabled: !root.loading
                iconName: "refresh"
                iconSize: 22
                iconColor: root.headerInk
                accessibleName: I18n.tr("Refresh weather")
                hoverStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.1)
                pressedStateLayerColor: Qt.rgba(root.headerInkMuted.r, root.headerInkMuted.g, root.headerInkMuted.b, 0.18)
                onClicked: root.refreshRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 7

            Text {
                text: "schedule"
                renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                font.hintingPreference: Font.PreferNoHinting
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInkMuted
                font.family: Fonts.materialSymbolsOutlined
                font.pixelSize: NexusStyle.icon.small
                Layout.preferredWidth: 20
                Layout.alignment: Qt.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
            }

            Text {
                text: root.updatedText
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInk
                font.family: Fonts.mono
                font.pixelSize: NexusStyle.font.monoSmall
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
