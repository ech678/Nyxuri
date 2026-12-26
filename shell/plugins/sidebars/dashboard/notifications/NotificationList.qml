import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import M3Shapes
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property bool collapsed: false
    readonly property real innerPad: NexusStyle.padding.small
    readonly property real desiredContentHeight: root.collapsed ? (statusRow.implicitHeight + innerPad * 2) : (NotificationService.list.length === 0 ? 156 : Math.max(160, listView.contentHeight + statusRow.height + innerPad * 3))

    implicitHeight: desiredContentHeight
    radius: NexusStyle.rounding.largeIncreased
    color: Appearance.m3colors.m3surfaceContainer
    clip: true

    NotificationListView {
        id: listView
        visible: !root.collapsed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: statusRow.top
        anchors.margins: root.innerPad
        anchors.bottomMargin: root.innerPad

        clip: true
        footer: Item {
            width: 1
            height: listView.popup ? 0 : 16
        }
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: listView.width
                height: listView.height
                color: "white"
                antialiasing: true
                topLeftRadius: 16
                topRightRadius: 16
                bottomLeftRadius: 16
                bottomRightRadius: 16
            }
        }
        popup: false
    }

    Item {
        id: emptyState

        readonly property bool shown: !root.collapsed && NotificationService.list.length === 0

        anchors.fill: listView
        anchors.topMargin: -24 * (1 - opacity)
        anchors.bottomMargin: 24 * (1 - opacity)
        opacity: shown ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: NexusStyle.spacing.extraSmall

            MaterialShape {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 64
                shape: MaterialShape.Ghostish
                color: Appearance.m3colors.m3secondaryContainer
                rotation: -30 * (1 - emptyState.opacity)

                Text {
                    anchors.centerIn: parent
                    text: NotificationService.silent ? "notifications_paused" : "notifications_active"
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    font.family: Fonts.materialSymbolsRounded
                    font.pixelSize: NexusStyle.icon.large
                    color: Appearance.m3colors.m3onSecondaryContainer
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: NotificationService.silent ? I18n.tr("Muted") : I18n.tr("No notifications")
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurfaceVariant
            }
        }
    }

    RowLayout {
        id: statusRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.innerPad
        spacing: NexusStyle.spacing.extraSmall

        NotificationStatusButton {
            Layout.fillWidth: false
            buttonIcon: "notifications_paused"
            toggled: NotificationService.silent
            onClicked: NotificationService.setSilent(!NotificationService.silent)
        }

        NotificationStatusButton {
            Layout.fillWidth: true
            enabled: false
            buttonText: `${NotificationService.list.length} notifications`
        }

        NotificationStatusButton {
            Layout.fillWidth: false
            buttonIcon: "delete_sweep"
            enabled: NotificationService.list.length > 0
            onClicked: NotificationService.discardAllNotifications()
        }
    }
}
