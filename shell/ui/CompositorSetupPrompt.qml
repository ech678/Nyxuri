pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

ColumnLayout {
    id: root
    required property string title
    required property string description
    required property string integrationState
    property string compositorLabel: ""
    property bool busy: false
    property bool blocked: false
    property string error: ""
    signal setupRequested

    visible: integrationState !== "ready" && (integrationState !== "loading" || error.length > 0)
    spacing: M3Tokens.spacing.small

    ConnectedRect {
        Layout.fillWidth: true
        first: true
        last: true
        surfaceColor: M3Tokens.color.m3secondaryContainer
        implicitHeight: Math.max(M3Tokens.dp(64), row.implicitHeight + M3Tokens.padding.medium * 2)

        RowLayout {
            id: row
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.large

            MaterialSymbol {
                text: "warning"
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSecondaryContainer
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.dp(2)

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("First-time setup")
                    color: M3Tokens.color.m3onSecondaryContainer
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.emphasized.bodyLarge.size)
                    font.weight: M3Tokens.type.emphasized.bodyLarge.weight
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.integrationState === "unsupported"
                        ? (root.compositorLabel !== "" ? I18n.tr("Available in a %1 session").arg(root.compositorLabel) : I18n.tr("Unavailable in this session"))
                        : (root.description || root.title)
                    color: M3Tokens.color.m3onSecondaryContainer
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    wrapMode: Text.Wrap
                }
            }

            M3.Button {
                size: "xs"
                variant: "filled"
                text: I18n.tr("Set up")
                enabled: !root.busy && !root.blocked && root.integrationState !== "unsupported" && root.integrationState !== "loading"
                onClicked: root.setupRequested()
            }
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: root.error !== ""
        tone: "error"
        message: root.error
    }
}
