pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string tone: "info"
    property string message: ""
    property string detail: ""
    property string iconName: tone === "error" ? "error" : tone === "warning" ? "warning" : "info"

    readonly property color _fgColor: tone === "error"
        ? M3Tokens.color.m3onErrorContainer
        : tone === "warning"
            ? M3Tokens.color.m3onTertiaryContainer
            : M3Tokens.color.m3onSurface

    implicitHeight: statusRow.implicitHeight + M3Tokens.padding.small * 2
    radius: M3Tokens.shape.medium
    color: tone === "error"
        ? M3Tokens.color.m3errorContainer
        : tone === "warning"
            ? M3Tokens.color.m3tertiaryContainer
            : M3Tokens.color.m3surfaceContainerHigh

    RowLayout {
        id: statusRow

        anchors {
            fill: parent
            margins: M3Tokens.padding.small
        }
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: root.detail !== "" && root.detail !== root.message ? M3Tokens.dp(1) : 0
            text: root.iconName
            iconSize: M3Tokens.size.iconS
            color: root._fgColor
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.dp(2)

            M3.Label {
                Layout.fillWidth: true
                role: "bodySmall"
                text: root.message
                color: root._fgColor
                wrapMode: Text.Wrap
            }

            M3.Label {
                Layout.fillWidth: true
                visible: root.detail !== "" && root.detail !== root.message
                role: "bodySmall"
                text: root.detail
                color: root._fgColor
                opacity: 0.82
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
            }
        }
    }
}
