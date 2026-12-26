import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

// M3 Expressive segmented audio slider row for Audio / Microphone submenus.
// Drops directly into SegmentedGroup with 16dp outer / 4dp inner corners.
// Eliminates duplicate icons: icon sits once in the header row, slider track
// carries the 100% nominal marker dot + tertiary overdrive coloring (>100%).
M3.MorphSurface {
    id: root

    property string title: ""
    property string supportingText: ""
    property string iconName: "volume_up"
    property string iconSource: ""
    property real volume: 0
    property bool muted: false
    property bool available: true
    property bool showMuteButton: false
    property bool isSegmentedRow: true
    property bool first: true
    property bool last: true
    property real maxVolume: 1.5

    readonly property bool isOverdrive: root.maxVolume > 1.0 && root.volume > 1.001 && !root.muted
    readonly property string mutedIconName: root.iconName === "mic" ? "mic_off" : "volume_off"
    readonly property real outerRadius: M3Tokens.shape.large
    readonly property real innerRadius: M3Tokens.shape.extraSmall

    signal volumeMoved(real volume)
    signal muteRequested

    implicitHeight: contentLayout.implicitHeight + M3Tokens.padding.small * 2
    tonalElevation: 2
    surfaceColor: M3Tokens.color.m3surfaceContainerHigh
    animateRadius: false
    animateColor: M3Motion.activeFor(root)
    colorAnimSpeed: M3Motion.fast
    topLeftRadius: root.first ? root.outerRadius : root.innerRadius
    topRightRadius: root.first ? root.outerRadius : root.innerRadius
    bottomLeftRadius: root.last ? root.outerRadius : root.innerRadius
    bottomRightRadius: root.last ? root.outerRadius : root.innerRadius
    opacity: root.available ? 1 : M3Tokens.stateOpacity.disabledContent

    ColumnLayout {
        id: contentLayout

        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.medium
        anchors.rightMargin: M3Tokens.padding.medium
        anchors.topMargin: M3Tokens.padding.small
        anchors.bottomMargin: M3Tokens.padding.small
        spacing: M3Tokens.dp(2)

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            Item {
                Layout.preferredWidth: M3Tokens.size.iconS
                Layout.preferredHeight: M3Tokens.size.iconS
                Layout.alignment: Qt.AlignVCenter

                ThemeIcon {
                    id: applicationIcon
                    anchors.fill: parent
                    iconSource: root.iconSource
                    sourceSize: Qt.size(M3Tokens.size.iconS, M3Tokens.size.iconS)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: root.iconSource.length > 0 && status === Image.Ready
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: !applicationIcon.visible
                    text: root.muted ? root.mutedIconName : root.iconName
                    iconSize: M3Tokens.size.iconS
                    fill: root.muted ? 1 : 0
                    color: root.isOverdrive ? M3Tokens.color.m3tertiary : M3Tokens.color.m3onSurfaceVariant
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    emphasized: true
                    text: root.title
                    color: M3Tokens.color.m3onSurface
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                M3.Label {
                    Layout.fillWidth: true
                    visible: root.supportingText.length > 0
                    role: "bodySmall"
                    text: root.supportingText
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            M3.Label {
                Layout.alignment: Qt.AlignVCenter
                role: "labelMedium"
                emphasized: root.isOverdrive
                fontKind: "numeric"
                text: root.muted ? I18n.tr("Mute") : Math.round(root.volume * 100) + "%"
                color: root.isOverdrive ? M3Tokens.color.m3tertiary : M3Tokens.color.m3onSurfaceVariant
                maximumLineCount: 1
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            M3.Slider {
                id: volumeControl

                Layout.fillWidth: true
                enabled: root.available
                size: "m"
                from: 0.0
                to: root.maxVolume
                showStops: false
                outerCornerOverride: M3Tokens.shape.large
                markerRatio: root.maxVolume > 1.0 ? (1.0 / root.maxVolume) : -1.0
                value: Math.max(0, Math.min(root.maxVolume, root.volume))
                autoUpdateValue: false
                wheelEnabled: true
                activeColorOverride: root.isOverdrive ? M3Tokens.color.m3tertiary : "transparent"
                activeOnColorOverride: root.isOverdrive ? M3Tokens.color.m3onTertiary : "transparent"
                valueFormatter: v => root.muted ? I18n.tr("Mute") : Math.round(v * 100) + "%"
                accessibleName: I18n.tr("%1 volume").arg(root.title)
                onMoved: v => root.volumeMoved(v)
                onResetRequested: root.volumeMoved(1.0)
            }

            M3.IconButton {
                visible: root.showMuteButton
                enabled: root.available
                size: "s"
                variant: root.muted ? "filled" : "tonal"
                toggleable: true
                autoToggle: false
                checked: root.muted
                icon: root.iconName === "mic"
                    ? (root.muted ? "mic_off" : "mic")
                    : (root.muted ? "volume_off" : "volume_up")
                accessibleName: root.muted ? I18n.tr("Unmute %1").arg(root.title) : I18n.tr("Mute %1").arg(root.title)
                onClicked: root.muteRequested()
            }
        }
    }
}
