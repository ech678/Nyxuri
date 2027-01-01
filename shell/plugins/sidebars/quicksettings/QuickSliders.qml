// Android 16 Desktop M3E sliders: headerless M-size tracks paired with 44dp
// companion action buttons (Night Mode toggle beside Brightness, Audio details
// beside Sound). Right-click slider toggles lock even while locked.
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
    property bool frameless: false
    readonly property var brightnessMonitor: BrightnessService.getMonitorForScreen(screen)
    readonly property real brightnessValue: brightnessMonitor ? brightnessMonitor.brightness : BrightnessService.brightnessValue
    readonly property bool dimmingActive: (DisplayColor.dimming * 100) !== 100
    readonly property bool darkMode: Appearance.m3colors.darkmode
    readonly property color wellColor: quickSliders.darkMode ? Qt.alpha(M3Tokens.color.m3scrim, 0.30) : Qt.alpha(M3Tokens.color.m3onSurface, 0.05)
    readonly property bool nightActive: Boolean(DisplayColor.available && DisplayColor.preferences.nightEnabled)
    readonly property real actionSize: M3Tokens.dp(44)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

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

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        Item {
            id: brightnessWrap

            property real shakeOffset: 0

            Layout.fillWidth: true
            implicitHeight: brightnessSlider.implicitHeight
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
                enabled: true
                locked: WidgetState.brightnessLocked
                insetIcon: WidgetState.brightnessLocked ? "lock" : "brightness_medium"
                insetIconAnchor: "end"
                markerRatio: quickSliders.gammaCutoff
                showMarker: quickSliders.dimmingActive || brightnessSlider.pressed
                showStops: false
                showValueIndicator: true
                accessibleName: I18n.tr("Brightness")
                activeColorOverride: WidgetState.brightnessLocked ? M3Tokens.color.m3secondary : (quickSliders.dimmingActive ? M3Tokens.color.m3tertiary : "transparent")
                activeOnColorOverride: WidgetState.brightnessLocked ? M3Tokens.color.m3onSecondary : (quickSliders.dimmingActive ? M3Tokens.color.m3onTertiary : "transparent")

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

                valueFormatter: function (v) {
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

            HoverHandler {
                id: brightnessHover
            }

            MouseArea {
                anchors.fill: parent
                z: 10
                acceptedButtons: Qt.RightButton
                hoverEnabled: false

                onClicked: WidgetState.brightnessLocked = !WidgetState.brightnessLocked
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

            PopupToolTip {
                extraVisibleCondition: brightnessHover.hovered && !brightnessSlider.pressed
                text: {
                    const valueText = quickSliders.dimmingActive ? I18n.tr("Software dimming: %1%").arg(Math.round(DisplayColor.dimming * 100)) : Math.round(quickSliders.brightnessValue * 100) + "%";
                    const hint = WidgetState.brightnessLocked ? I18n.tr("Right-click to unlock") : I18n.tr("Right-click to lock");
                    return I18n.tr("Brightness") + " · " + valueText + "\n" + hint;
                }
            }
        }

        // Companion Night Mode toggle (left-click toggle, right-click details)
        M3.Surface {
            id: nightButton

            Layout.preferredWidth: quickSliders.actionSize
            Layout.preferredHeight: quickSliders.actionSize
            Layout.alignment: Qt.AlignVCenter
            radius: nightMouse.pressed ? M3Tokens.shape.medium : (quickSliders.nightActive ? M3Tokens.shape.large : height / 2)
            surfaceColor: quickSliders.nightActive ? M3Tokens.color.m3primary : quickSliders.wellColor
            tonalElevation: 0
            animateRadius: true
            animateColor: true
            radiusAnimSpeed: M3Motion.fast
            colorAnimSpeed: M3Motion.fast
            opacity: DisplayColor.available ? 1.0 : 0.45
            enabled: Boolean(DisplayColor.ready && DisplayColor.available)
            Accessible.role: Accessible.CheckBox
            Accessible.checked: quickSliders.nightActive
            Accessible.name: I18n.tr("Night Mode")

            M3.StateLayer {
                anchors.fill: parent
                hovered: nightMouse.containsMouse
                pressed: nightMouse.pressed
                color: quickSliders.nightActive ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
                pressX: nightMouse.mouseX
                pressY: nightMouse.mouseY
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "nightlight"
                iconSize: M3Tokens.dp(22)
                fill: quickSliders.nightActive ? 1 : 0
                animateFill: true
                color: quickSliders.nightActive ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface
            }

            MouseArea {
                id: nightMouse

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        quickSliders.subViewRequested("night", true);
                    else
                        DisplayColor.setPreference("nightEnabled", !DisplayColor.preferences.nightEnabled);
                }
            }

            PopupToolTip {
                extraVisibleCondition: nightMouse.containsMouse
                text: I18n.tr("Night Mode") + I18n.tr("\nRight-click to open the details panel")
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        Item {
            id: soundWrap

            property real shakeOffset: 0

            Layout.fillWidth: true
            implicitHeight: soundSlider.implicitHeight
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
                enabled: VolumeService.outputAvailable
                locked: WidgetState.volumeLocked
                insetIcon: WidgetState.volumeLocked ? "lock" : (VolumeService.sinkMuted ? "volume_off" : "volume_up")
                insetIconAnchor: "end"
                markerRatio: 1.0 / 1.5
                showMarker: VolumeService.sinkVolume > 0.95 || soundSlider.pressed
                showStops: false
                showValueIndicator: true
                accessibleName: I18n.tr("Sound")
                activeColorOverride: WidgetState.volumeLocked ? M3Tokens.color.m3secondary : (VolumeService.sinkVolume > 1.0 ? M3Tokens.color.m3tertiary : "transparent")
                activeOnColorOverride: WidgetState.volumeLocked ? M3Tokens.color.m3onSecondary : (VolumeService.sinkVolume > 1.0 ? M3Tokens.color.m3onTertiary : "transparent")
                valueFormatter: function (v) {
                    return VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(v * 100) + "%";
                }

                onMoved: next => VolumeService.setSinkVolume(next)
                onLockedInteraction: soundShake.restart()
                onPressedChanged: {
                    if (!pressed)
                        value = VolumeService.sinkVolume;
                }

                Connections {
                    target: VolumeService
                    function onSinkVolumeChanged() {
                        if (!soundSlider.pressed)
                            soundSlider.value = VolumeService.sinkVolume;
                    }
                }
            }

            HoverHandler {
                id: soundHover
            }

            MouseArea {
                anchors.fill: parent
                z: 10
                acceptedButtons: Qt.RightButton
                hoverEnabled: false

                onClicked: {
                    if (!WidgetState.volumeLocked)
                        WidgetState.lockedSinkVolume = VolumeService.sinkVolume;
                    WidgetState.volumeLocked = !WidgetState.volumeLocked;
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

            PopupToolTip {
                extraVisibleCondition: soundHover.hovered && !soundSlider.pressed
                text: {
                    const valueText = VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(VolumeService.sinkVolume * 100) + "%";
                    const hint = WidgetState.volumeLocked ? I18n.tr("Right-click to unlock") : I18n.tr("Right-click to lock");
                    return I18n.tr("Sound") + " · " + valueText + "\n" + hint;
                }
            }
        }

        // Companion Audio mixer / details button
        M3.Surface {
            id: audioDetailsButton

            Layout.preferredWidth: quickSliders.actionSize
            Layout.preferredHeight: quickSliders.actionSize
            Layout.alignment: Qt.AlignVCenter
            radius: audioDetailsMouse.pressed ? M3Tokens.shape.medium : height / 2
            surfaceColor: quickSliders.wellColor
            tonalElevation: 0
            animateRadius: true
            animateColor: true
            radiusAnimSpeed: M3Motion.fast
            colorAnimSpeed: M3Motion.fast
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Sound")

            M3.StateLayer {
                anchors.fill: parent
                hovered: audioDetailsMouse.containsMouse
                pressed: audioDetailsMouse.pressed
                color: M3Tokens.color.m3onSurface
                pressX: audioDetailsMouse.mouseX
                pressY: audioDetailsMouse.mouseY
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "tune"
                iconSize: M3Tokens.dp(22)
                color: M3Tokens.color.m3onSurface
            }

            MouseArea {
                id: audioDetailsMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: quickSliders.subViewRequested("audio", false)
            }

            PopupToolTip {
                extraVisibleCondition: audioDetailsMouse.containsMouse
                text: I18n.tr("Details")
            }
        }
    }
}
