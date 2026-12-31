import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.media
import qs.services.system
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

ColumnLayout {
    id: quickSliders

    signal subViewRequested(string view, bool openSidebar)

    readonly property real gammaCutoff: 0.3
    property var screen: null
    readonly property var brightnessMonitor: BrightnessService.getMonitorForScreen(screen)
    readonly property real brightnessValue: brightnessMonitor ? brightnessMonitor.brightness : BrightnessService.brightnessValue
    readonly property bool dimmingActive: (DisplayColor.dimming * 100) !== 100

    Layout.fillWidth: true
    spacing: M3Tokens.spacing.medium

    component Shake: SequentialAnimation {
        id: shake

        required property Item targetItem

        NumberAnimation {
            target: shake.targetItem
            property: "shakeOffset"
            to: -5
            duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: shake.targetItem
            property: "shakeOffset"
            to: 5
            duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: shake.targetItem
            property: "shakeOffset"
            to: -4
            duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: shake.targetItem
            property: "shakeOffset"
            to: 3
            duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: shake.targetItem
            property: "shakeOffset"
            to: 0
            duration: M3Motion.scaledDuration(M3Motion.shakeStepDuration)
            easing.type: Easing.OutQuad
        }
    }

    component SliderHeader: RowLayout {
        id: header

        property string title: ""
        property string valueText: ""
        property bool locked: false
        property string lockOnText: ""
        property string lockOffText: ""
        property bool hasMenu: false
        property string menuText: ""

        signal lockToggled()
        signal menuRequested()

        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        M3.Label {
            Layout.fillWidth: true
            role: "titleSmall"
            text: header.title
            color: M3Tokens.color.m3onSurface
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        M3.Label {
            role: "labelMedium"
            text: header.valueText
            color: M3Tokens.color.m3onSurfaceVariant
        }

        M3.IconButton {
            id: lockButton

            size: "xs"
            variant: "tonal"
            toggleable: true
            autoToggle: false
            checked: header.locked
            icon: header.locked ? "lock" : "lock_open"
            accessibleName: header.locked ? header.lockOnText : header.lockOffText
            onClicked: header.lockToggled()

            PopupToolTip {
                extraVisibleCondition: lockButton.hovered
                text: lockButton.accessibleName
            }
        }

        M3.IconButton {
            id: menuButton

            visible: header.hasMenu
            size: "xs"
            variant: "tonal"
            icon: "chevron_right"
            accessibleName: header.menuText
            onClicked: header.menuRequested()

            PopupToolTip {
                extraVisibleCondition: menuButton.hovered
                text: menuButton.accessibleName
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        SliderHeader {
            title: I18n.tr("Brightness")
            valueText: quickSliders.dimmingActive
                ? I18n.tr("Software dimming: %1%").arg(Math.round(DisplayColor.dimming * 100))
                : Math.round(quickSliders.brightnessValue * 100) + "%"
            locked: WidgetState.brightnessLocked
            lockOnText: I18n.tr("Unlock brightness")
            lockOffText: I18n.tr("Lock brightness")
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

            Shake {
                id: brightnessShake
                targetItem: brightnessWrap
            }

            M3.Slider {
                id: brightnessSlider

                anchors.fill: parent
                size: "m"
                from: 0.0
                to: 1.0
                value: currentPosition()
                autoUpdateValue: false
                enabled: !WidgetState.brightnessLocked
                locked: WidgetState.brightnessLocked
                insetIcon: "light_mode"
                markerRatio: quickSliders.gammaCutoff
                showMarker: quickSliders.dimmingActive || brightnessSlider.pressed
                showStops: false
                showValueIndicator: true
                accessibleName: I18n.tr("Brightness")
                activeColorOverride: quickSliders.dimmingActive ? M3Tokens.color.m3tertiary : "transparent"
                activeOnColorOverride: quickSliders.dimmingActive ? M3Tokens.color.m3onTertiary : "transparent"

                function currentPosition() {
                    return (DisplayColor.dimming * 100) === 100 ? quickSliders.gammaCutoff + quickSliders.brightnessValue * (1 - quickSliders.gammaCutoff) : ((DisplayColor.dimming * 100) - (DisplayColor.dimmingLowerLimit * 100)) / (100 - (DisplayColor.dimmingLowerLimit * 100)) * quickSliders.gammaCutoff;
                }

                function applyPosition(pos) {
                    if (pos >= quickSliders.gammaCutoff) {
                        BrightnessService.setBrightnessForScreen(quickSliders.screen, (pos - quickSliders.gammaCutoff) / (1 - quickSliders.gammaCutoff));
                        if ((DisplayColor.dimming * 100) !== 100)
                            DisplayColor.setDimming(1);
                    } else {
                        if (quickSliders.brightnessValue > 0)
                            BrightnessService.setBrightnessForScreen(quickSliders.screen, 0, true);
                        DisplayColor.setDimming(pos / quickSliders.gammaCutoff * (1 - DisplayColor.dimmingLowerLimit) + DisplayColor.dimmingLowerLimit);
                    }
                }

                valueFormatter: function(v) {
                    if (v >= quickSliders.gammaCutoff)
                        return Math.round((v - quickSliders.gammaCutoff) / (1 - quickSliders.gammaCutoff) * 100) + "%";
                    const dimming = v / quickSliders.gammaCutoff * (1 - DisplayColor.dimmingLowerLimit) + DisplayColor.dimmingLowerLimit;
                    return Math.round(dimming * 100) + "%";
                }

                onMoved: next => applyPosition(next)
                onLockedInteraction: brightnessShake.restart()
                onPressedChanged: {
                    if (!pressed)
                        value = currentPosition();
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        if (WidgetState.brightnessLocked) {
                            brightnessShake.restart();
                            return;
                        }
                        BrightnessService.setBrightnessForScreen(quickSliders.screen, 1.0);
                        if ((DisplayColor.dimming * 100) !== 100)
                            DisplayColor.setDimming(1);
                        brightnessSlider.value = 1.0;
                    }
                    onWheel: event => {
                        if (event.angleDelta.y === 0)
                            return;
                        if (WidgetState.brightnessLocked) {
                            brightnessShake.restart();
                            event.accepted = true;
                            return;
                        }
                        const next = Math.max(0, Math.min(1.0, brightnessSlider.currentPosition() + (event.angleDelta.y > 0 ? 0.05 : -0.05)));
                        brightnessSlider.applyPosition(next);
                        brightnessSlider.value = next;
                        event.accepted = true;
                    }
                }

                Connections {
                    target: quickSliders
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
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        SliderHeader {
            title: I18n.tr("Sound")
            valueText: VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(VolumeService.sinkVolume * 100) + "%"
            locked: WidgetState.volumeLocked
            lockOnText: I18n.tr("Unlock volume")
            lockOffText: I18n.tr("Lock volume")
            hasMenu: true
            menuText: I18n.tr("Details")
            onLockToggled: {
                if (!WidgetState.volumeLocked)
                    WidgetState.lockedSinkVolume = VolumeService.sinkVolume;
                WidgetState.volumeLocked = !WidgetState.volumeLocked;
            }
            onMenuRequested: quickSliders.subViewRequested("audio", false)
        }

        Item {
            id: soundWrap

            Layout.fillWidth: true
            implicitHeight: soundSlider.implicitHeight
            property real shakeOffset: 0
            transform: Translate {
                x: soundWrap.shakeOffset
            }

            Shake {
                id: soundShake
                targetItem: soundWrap
            }

            Connections {
                target: WidgetState
                function onSoundLockShakeRequested() {
                    soundShake.restart();
                }
            }

            M3.Slider {
                id: soundSlider

                anchors.fill: parent
                size: "m"
                from: 0.0
                to: 1.5
                value: VolumeService.sinkVolume
                autoUpdateValue: false
                enabled: VolumeService.outputAvailable && !WidgetState.volumeLocked
                locked: WidgetState.volumeLocked
                insetIcon: VolumeService.sinkMuted ? "volume_off" : "volume_up"
                markerRatio: 1.0 / 1.5
                showMarker: VolumeService.sinkVolume > 0.95 || soundSlider.pressed
                showStops: false
                showValueIndicator: true
                accessibleName: I18n.tr("Sound")
                activeColorOverride: VolumeService.sinkVolume > 1.0 ? M3Tokens.color.m3tertiary : "transparent"
                activeOnColorOverride: VolumeService.sinkVolume > 1.0 ? M3Tokens.color.m3onTertiary : "transparent"
                valueFormatter: function(v) {
                    return VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(v * 100) + "%";
                }

                onMoved: next => VolumeService.setSinkVolume(next)
                onLockedInteraction: soundShake.restart()
                onPressedChanged: {
                    if (!pressed)
                        value = VolumeService.sinkVolume;
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        if (WidgetState.volumeLocked) {
                            soundShake.restart();
                            return;
                        }
                        VolumeService.setSinkVolume(1.0);
                        soundSlider.value = 1.0;
                    }
                    onWheel: event => {
                        if (event.angleDelta.y === 0)
                            return;
                        if (WidgetState.volumeLocked) {
                            soundShake.restart();
                            event.accepted = true;
                            return;
                        }
                        const next = Math.max(0, Math.min(1.5, soundSlider.value + (event.angleDelta.y > 0 ? 0.05 : -0.05)));
                        soundSlider.value = next;
                        VolumeService.setSinkVolume(next);
                        event.accepted = true;
                    }
                }

                Connections {
                    target: VolumeService
                    function onSinkVolumeChanged() {
                        if (!soundSlider.pressed)
                            soundSlider.value = VolumeService.sinkVolume;
                    }
                }
            }
        }
    }
}
