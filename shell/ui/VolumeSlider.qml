import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n

Item {
    id: root

    property string title: ""
    property string supportingText: ""
    property string iconName: "volume_up"
    property string iconSource: ""
    property real volume: 0
    property bool muted: false
    property bool available: true
    property bool showMuteButton: false
    readonly property string mutedIconName: root.iconName === "mic" ? "mic_off" : "volume_off"

    signal volumeMoved(real volume)
    signal muteRequested

    implicitHeight: contentLayout.implicitHeight
    opacity: root.available ? 1 : 0.45

    ColumnLayout {
        id: contentLayout

        width: parent.width
        spacing: Appearance.spacing.xSmall

        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 48
            spacing: Appearance.spacing.small

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: Appearance.rounding.full
                color: root.muted ? Appearance.colors.colSecondaryContainer :
                                    Appearance.colors.colPrimaryContainer

                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animation.expressiveFastEffects.duration
                        easing.type: Appearance.animation.expressiveFastEffects.type
                        easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
                    }
                }

                ThemeIcon {
                    id: applicationIcon

                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    iconSource: root.iconSource
                    sourceSize: Qt.size(24, 24)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: root.iconSource.length > 0 && status === Image.Ready
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: !applicationIcon.visible
                    text: root.muted ? root.mutedIconName : root.iconName
                    iconSize: 21
                    fill: root.muted ? 1 : 0
                    color: root.muted ? Appearance.colors.colOnSecondaryContainer :
                                        Appearance.colors.colOnPrimaryContainer
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    color: Appearance.colors.colOnLayer2
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyMedium
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.supportingText.length > 0
                    text: root.supportingText
                    color: Appearance.colors.colOnLayer1
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodySmall
                    elide: Text.ElideRight
                }
            }

            IconButton {
                visible: root.showMuteButton
                enabled: root.available
                selected: root.muted
                iconName: "volume_off"
                iconSize: 20
                iconFill: root.muted ? 1 : 0
                iconColor: Appearance.colors.colOnLayer2
                selectedIconColor: Appearance.colors.colPrimary
                selectedContainerColor: Appearance.colors.colLayer2Hover
                accessibleName: root.muted ? I18n.tr("Unmute %1").arg(root.title) : I18n.tr("Mute %1").arg(
                                                 root.title)
                tooltipText: root.muted ? I18n.tr("Unmute") : I18n.tr("Mute")
                hoverStateLayerColor: Appearance.colors.colLayer2Hover
                pressedStateLayerColor: Appearance.colors.colLayer2Active
                onClicked: root.muteRequested()
            }
        }

        QuickMaterialSlider {
            id: volumeControl

            Layout.fillWidth: true
            enabled: root.available
            materialSymbol: root.muted ? root.mutedIconName : root.iconName
            percentText: root.muted ? I18n.tr("Mute") : Math.round(value * 100) + "%"
            tooltipContent: Math.round(value * 100) + "%"
            Accessible.name: I18n.tr("%1 volume").arg(root.title)

            Binding {
                target: volumeControl
                property: "value"
                value: Math.max(0, Math.min(1, root.volume))
                when: !volumeControl.pressed
            }

            onMoved: root.volumeMoved(value)
        }
    }
}
