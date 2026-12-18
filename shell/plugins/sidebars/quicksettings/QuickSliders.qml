import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    readonly property real gammaCutoff: 0.3
    property var screen: null
    property bool detailed: false
    property real pullExpansion: 0
    readonly property var brightnessMonitor: BrightnessService.getMonitorForScreen(screen)
    readonly property real brightnessValue: brightnessMonitor ? brightnessMonitor.brightness : BrightnessService.brightnessValue
    property real verticalPadding: detailed ? Metrics.spacingL : 4
    property real horizontalPadding: detailed ? Metrics.spacingL : 12

    Layout.fillWidth: true
    implicitWidth: contentItem.implicitWidth + horizontalPadding * 2
    implicitHeight: contentItem.implicitHeight + verticalPadding * 2
    radius: NexusStyle.rounding.largeIncreased
    color: Appearance.m3colors.m3surfaceContainer

    ColumnLayout {
        id: contentItem

        anchors {
            fill: parent
            leftMargin: root.horizontalPadding
            rightMargin: root.horizontalPadding
            topMargin: root.verticalPadding
            bottomMargin: root.verticalPadding
        }
        spacing: (root.detailed ? Metrics.spacingS : 0) + root.pullExpansion

        SliderHeading {
            visible: root.detailed
            title: I18n.tr("Brightness")
            detail: root.screen ? root.screen.name : ""
            locked: WidgetState.brightnessLocked
            onLockToggled: WidgetState.brightnessLocked = !WidgetState.brightnessLocked
        }

        Item {
            id: brightnessWrap
            Layout.fillWidth: true
            implicitHeight: brightnessSlider.implicitHeight
            property real shakeOffset: 0
            transform: Translate {
                x: brightnessWrap.shakeOffset
            }

            SequentialAnimation {
                id: brightnessShake
                NumberAnimation {
                    target: brightnessWrap
                    property: "shakeOffset"
                    to: -5
                    duration: 40
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: brightnessWrap
                    property: "shakeOffset"
                    to: 5
                    duration: 50
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: brightnessWrap
                    property: "shakeOffset"
                    to: -4
                    duration: 45
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: brightnessWrap
                    property: "shakeOffset"
                    to: 3
                    duration: 40
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: brightnessWrap
                    property: "shakeOffset"
                    to: 0
                    duration: 40
                    easing.type: Easing.OutQuad
                }
            }

            QuickMaterialSlider {
                id: brightnessSlider
                anchors.fill: parent
                Accessible.name: I18n.tr("Brightness")
                enabled: !WidgetState.brightnessLocked
                materialSymbol: "light_mode"
                secondaryMaterialSymbol: "wb_twilight"
                secondaryIconLocation: root.gammaCutoff
                stopIndicatorValues: (DisplayColor.dimming * 100) !== 100 && root.brightnessValue > 0 ? [root.gammaCutoff + root.brightnessValue * (1 - root.gammaCutoff)] : []
                // Single source of truth for slider position; keeps the wheel in
                // the same two-zone mapping as dragging instead of bypassing it.
                function currentPosition() {
                    return (DisplayColor.dimming * 100) === 100 ? root.gammaCutoff + root.brightnessValue * (1 - root.gammaCutoff) : ((DisplayColor.dimming * 100) - (DisplayColor.dimmingLowerLimit * 100)) / (100 - (DisplayColor.dimmingLowerLimit * 100)) * root.gammaCutoff;
                }

                function applyPosition(pos) {
                    if (pos >= root.gammaCutoff) {
                        BrightnessService.setBrightnessForScreen(root.screen, (pos - root.gammaCutoff) / (1 - root.gammaCutoff));
                        if ((DisplayColor.dimming * 100) !== 100)
                            DisplayColor.setDimming(1);
                    } else {
                        if (root.brightnessValue > 0)
                            BrightnessService.setBrightnessForScreen(root.screen, 0, true);
                        DisplayColor.setDimming(pos / root.gammaCutoff * (1 - DisplayColor.dimmingLowerLimit) + DisplayColor.dimmingLowerLimit);
                    }
                }

                value: currentPosition()
                percentText: (DisplayColor.dimming * 100) === 100 ? `${Math.round(root.brightnessValue * 100)}%` : `${Math.round(DisplayColor.dimming * 100)}%`
                tooltipContent: (DisplayColor.dimming * 100) === 100 ? `${Math.round(root.brightnessValue * 100)}%` : I18n.tr("Software dimming: %1%").arg(Math.round(DisplayColor.dimming * 100))
                onMoved: applyPosition(value)
                onPressedChanged: {
                    if (!pressed)
                        value = currentPosition();
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        BrightnessService.setBrightnessForScreen(root.screen, 1.0);
                        if ((DisplayColor.dimming * 100) !== 100)
                            DisplayColor.setDimming(1);
                        brightnessSlider.value = 1.0;
                    }
                    onWheel: event => {
                        if (event.angleDelta.y === 0)
                            return;
                        const next = Math.max(0, Math.min(1.0, brightnessSlider.currentPosition() + (event.angleDelta.y > 0 ? 0.05 : -0.05)));
                        brightnessSlider.applyPosition(next);
                        brightnessSlider.value = next;
                        event.accepted = true;
                    }
                }

                Connections {
                    target: root
                    function onBrightnessValueChanged() {
                        if (!brightnessSlider.pressed)
                            brightnessSlider.value = brightnessSlider.currentPosition();
                    }
                }

                Connections {
                    target: DisplayColor
                    function onDimmingChanged() {
                        if (!brightnessSlider.pressed)
                            brightnessSlider.value = brightnessSlider.currentPosition();
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 20
                visible: WidgetState.brightnessLocked
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.ForbiddenCursor
                onPressed: brightnessShake.restart()
                onWheel: brightnessShake.restart()
            }
        }

        SliderHeading {
            visible: root.detailed
            Layout.topMargin: (root.detailed ? Metrics.spacingS : 0) + root.pullExpansion * 1.5
            title: I18n.tr("Sound")
            detail: VolumeService.sinkName
            locked: WidgetState.volumeLocked
            onLockToggled: {
                if (!WidgetState.volumeLocked)
                    WidgetState.lockedSinkVolume = VolumeService.sinkVolume;
                WidgetState.volumeLocked = !WidgetState.volumeLocked;
            }
            onMenuRequested: {
                WidgetState.quickSettingsView = WidgetState.quickSettingsView === "audio" ? "settings" : "audio";
            }
        }

        Item {
            id: soundWrap
            Layout.fillWidth: true
            implicitHeight: soundSlider.implicitHeight
            property real shakeOffset: 0
            transform: Translate {
                x: soundWrap.shakeOffset
            }

            SequentialAnimation {
                id: soundShake
                NumberAnimation {
                    target: soundWrap
                    property: "shakeOffset"
                    to: -5
                    duration: 40
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: soundWrap
                    property: "shakeOffset"
                    to: 5
                    duration: 50
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: soundWrap
                    property: "shakeOffset"
                    to: -4
                    duration: 45
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: soundWrap
                    property: "shakeOffset"
                    to: 3
                    duration: 40
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: soundWrap
                    property: "shakeOffset"
                    to: 0
                    duration: 40
                    easing.type: Easing.OutQuad
                }
            }

            Connections {
                target: WidgetState
                function onSoundLockShakeRequested() {
                    soundShake.restart();
                }
            }

            QuickMaterialSlider {
                id: soundSlider
                anchors.fill: parent
                Accessible.name: I18n.tr("Sound")
                enabled: VolumeService.outputAvailable && !WidgetState.volumeLocked
                materialSymbol: VolumeService.sinkMuted ? "volume_off" : "volume_up"
                to: 1.5
                value: VolumeService.sinkVolume
                percentText: VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(value * 100) + "%"
                onMoved: VolumeService.setSinkVolume(value)

                Connections {
                    target: VolumeService
                    function onSinkVolumeChanged() {
                        if (!soundSlider.pressed)
                            soundSlider.value = VolumeService.sinkVolume;
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        VolumeService.setSinkVolume(1.0);
                        soundSlider.value = 1.0;
                    }
                    onWheel: event => {
                        if (event.angleDelta.y === 0)
                            return;
                        const next = Math.max(0, Math.min(1.5, soundSlider.value + (event.angleDelta.y > 0 ? 0.05 : -0.05)));
                        soundSlider.value = next;
                        VolumeService.setSinkVolume(next);
                        event.accepted = true;
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 20
                visible: WidgetState.volumeLocked
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.ForbiddenCursor
                onPressed: soundShake.restart()
                onWheel: soundShake.restart()
            }
        }

        SliderHeading {
            visible: root.detailed
            Layout.topMargin: (root.detailed ? Metrics.spacingS : 0) + root.pullExpansion * 1.5
            title: I18n.tr("Microphone")
            detail: VolumeService.sourceName
            locked: WidgetState.micLocked
            onLockToggled: WidgetState.micLocked = !WidgetState.micLocked
            onMenuRequested: {
                WidgetState.quickSettingsView = WidgetState.quickSettingsView === "microphone" ? "settings" : "microphone";
            }
        }

        Item {
            id: micWrap
            Layout.fillWidth: true
            implicitHeight: micSlider.implicitHeight
            property real shakeOffset: 0
            transform: Translate {
                x: micWrap.shakeOffset
            }

            SequentialAnimation {
                id: micShake
                NumberAnimation {
                    target: micWrap
                    property: "shakeOffset"
                    to: -5
                    duration: 40
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: micWrap
                    property: "shakeOffset"
                    to: 5
                    duration: 50
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: micWrap
                    property: "shakeOffset"
                    to: -4
                    duration: 45
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: micWrap
                    property: "shakeOffset"
                    to: 3
                    duration: 40
                    easing.type: Easing.InOutQuad
                }
                NumberAnimation {
                    target: micWrap
                    property: "shakeOffset"
                    to: 0
                    duration: 40
                    easing.type: Easing.OutQuad
                }
            }

            QuickMaterialSlider {
                id: micSlider
                anchors.fill: parent
                Accessible.name: I18n.tr("Microphone")
                enabled: VolumeService.inputAvailable && !WidgetState.micLocked
                materialSymbol: VolumeService.sourceMuted ? "mic_off" : "mic"
                value: VolumeService.sourceVolume
                percentText: VolumeService.sourceMuted ? I18n.tr("Muted") : Math.round(value * 100) + "%"
                onMoved: VolumeService.setSourceVolume(value)

                Connections {
                    target: VolumeService
                    function onSourceVolumeChanged() {
                        if (!micSlider.pressed)
                            micSlider.value = VolumeService.sourceVolume;
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        VolumeService.setSourceVolume(1.0);
                        micSlider.value = 1.0;
                    }
                    onWheel: event => {
                        if (event.angleDelta.y === 0)
                            return;
                        const next = Math.max(0, Math.min(1.0, micSlider.value + (event.angleDelta.y > 0 ? 0.05 : -0.05)));
                        micSlider.value = next;
                        VolumeService.setSourceVolume(next);
                        event.accepted = true;
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 20
                visible: WidgetState.micLocked
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.ForbiddenCursor
                onPressed: micShake.restart()
                onWheel: micShake.restart()
            }
        }
    }

    component SliderHeading: ColumnLayout {
        id: heading
        property string title: ""
        property string detail: ""
        property bool locked: false
        signal lockToggled
        signal menuRequested
        Layout.fillWidth: true
        spacing: Metrics.spacingXXS + root.pullExpansion * 0.5

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            StyledText {
                Layout.fillWidth: true
                text: heading.title
                color: Appearance.m3colors.m3onSurface
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.titleSmall
                font.weight: NexusStyle.font.titleWeight
                elide: Text.ElideRight
            }

            IconButton {
                controlSize: 28
                iconSize: 16
                iconName: heading.locked ? "lock" : "lock_open"
                selected: heading.locked
                normalContainerColor: Appearance.m3colors.m3surfaceContainerHigh
                selectedContainerColor: Appearance.m3colors.m3secondaryContainer
                iconColor: Appearance.m3colors.m3onSurfaceVariant
                selectedIconColor: Appearance.m3colors.m3onSecondaryContainer
                normalHoverStateLayerColor: Appearance.m3colors.m3onSurface
                normalPressedStateLayerColor: Appearance.m3colors.m3onSurface
                onClicked: heading.lockToggled()
            }

            IconButton {
                controlSize: 28
                iconSize: 18
                iconName: "chevron_right"
                normalContainerColor: Appearance.m3colors.m3surfaceContainerHigh
                iconColor: Appearance.m3colors.m3onSurfaceVariant
                normalHoverStateLayerColor: Appearance.m3colors.m3onSurface
                normalPressedStateLayerColor: Appearance.m3colors.m3onSurface
                onClicked: heading.menuRequested()
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: heading.detail
            visible: text.length > 0
            elide: Text.ElideRight
            color: Appearance.m3colors.m3onSurfaceVariant
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.bodySmall
        }
    }
}
