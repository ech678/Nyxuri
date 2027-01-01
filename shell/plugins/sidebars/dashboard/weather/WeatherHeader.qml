import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

Item {
    id: root

    property string locationText: ""
    property string status: ""
    property bool loading: false
    property string updatedText: ""
    property color headerInk
    property color headerInkMuted
    property color headerErrorInk
    property real headerHeight: M3Tokens.dp(62)
    property real contentMargin: M3Tokens.padding.large

    signal editRequested
    signal refreshRequested

    height: root.headerHeight + root.contentMargin

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: root.contentMargin
        anchors.rightMargin: root.contentMargin
        anchors.topMargin: root.contentMargin
        height: root.headerHeight
        spacing: M3Tokens.dp(5)

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.dp(7)

                MaterialSymbol {
                    text: "location_on"
                    iconSize: M3Tokens.size.iconS
                    color: root.headerInkMuted
                    Layout.preferredWidth: M3Tokens.dp(20)
                    Layout.alignment: Qt.AlignVCenter
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyLarge"
                    emphasized: true
                    text: root.locationText || I18n.tr("Weather")
                    color: root.headerInk
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            M3.IconButton {
                Layout.alignment: Qt.AlignVCenter
                size: "s"
                variant: "standard"
                icon: "edit"
                contentColorOverride: root.headerInk
                accessibleName: I18n.tr("Edit weather location")
                onClicked: root.editRequested()
            }

            M3.IconButton {
                Layout.alignment: Qt.AlignVCenter
                size: "s"
                variant: "standard"
                enabled: !root.loading
                icon: "refresh"
                contentColorOverride: root.headerInk
                accessibleName: I18n.tr("Refresh weather")
                onClicked: root.refreshRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.dp(7)

            MaterialSymbol {
                text: "schedule"
                iconSize: M3Tokens.size.iconS
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInkMuted
                Layout.preferredWidth: M3Tokens.dp(20)
                Layout.alignment: Qt.AlignVCenter
            }

            M3.Label {
                Layout.fillWidth: true
                role: "bodySmall"
                fontKind: "mono"
                text: root.updatedText
                color: root.status === "stale" || root.status === "error" ? root.headerErrorInk : root.headerInk
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }
}
