pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Shared M3 Expressive row hosting an inline connected M3.ButtonGroup for
// closed-set enums (2–5 options). Reflows vertically on narrow viewports so
// button labels never clip, and lazy-loads the per-row reset button.
ConnectedRect {
    id: root

    property string icon: ""
    property string label: ""
    property string subtext: ""
    property var model: []
    property int selectedIndex: -1
    property bool selectionRequired: true
    property bool modified: false
    property string resetTooltip: ""

    signal itemClicked(int index)
    signal resetRequested

    readonly property bool stacked: root.width > 0 && root.width < M3Tokens.dp(560)

    Layout.fillWidth: true
    implicitHeight: Math.max(M3Tokens.dp(60), contentCol.implicitHeight + M3Tokens.padding.medium * 2)
    opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    ColumnLayout {
        id: contentCol

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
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
                Layout.fillWidth: true
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodyMedium"
                    color: M3Tokens.color.m3onSurface
                    text: root.label
                    elide: Text.ElideRight
                }

                M3.Label {
                    Layout.fillWidth: true
                    visible: root.subtext.length > 0
                    role: "labelSmall"
                    color: M3Tokens.color.m3onSurfaceVariant
                    text: root.subtext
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

            M3.ButtonGroup {
                visible: !root.stacked
                Layout.alignment: Qt.AlignVCenter
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: root.selectionRequired
                model: root.model
                selectedIndex: root.selectedIndex
                onItemClicked: idx => root.itemClicked(idx)
            }
        }

        M3.ButtonGroup {
            visible: root.stacked
            Layout.fillWidth: true
            variant: "connected"
            size: "xs"
            buttonVariant: "tonal"
            selectionMode: "single"
            selectionRequired: root.selectionRequired
            fillWidth: true
            model: root.model
            selectedIndex: root.selectedIndex
            onItemClicked: idx => root.itemClicked(idx)
        }
    }
}
