pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    property bool active: true
    property string weatherLeaseId: ""
    property string keyboardLeaseId: ""
    Component.onCompleted: {
        root.syncWeatherLease();
        root.syncKeyboardLease();
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
        if (keyboardLeaseId !== "")
            KeyboardIndicators.release(keyboardLeaseId);
    }
    function syncWeatherLease() {
        if (root.active && weatherLeaseId === "") {
            weatherLeaseId = WeatherService.allocateLeaseId("lock-status");
            WeatherService.acquire(weatherLeaseId);
        } else if (!root.active && weatherLeaseId !== "") {
            WeatherService.release(weatherLeaseId);
            weatherLeaseId = "";
        }
    }
    function syncKeyboardLease() {
        if (root.active && keyboardLeaseId === "") {
            keyboardLeaseId = KeyboardIndicators.allocateLeaseId("lock-status");
            KeyboardIndicators.acquire(keyboardLeaseId);
        } else if (!root.active && keyboardLeaseId !== "") {
            KeyboardIndicators.release(keyboardLeaseId);
            keyboardLeaseId = "";
        }
    }
    onActiveChanged: {
        root.syncWeatherLease();
        root.syncKeyboardLease();
    }

    readonly property var player: MediaService.active
    readonly property string title: player && player.trackTitle ? player.trackTitle : I18n.tr("No media")
    readonly property real batteryPercent: Math.max(0, Math.min(100, PowerService.percentage * 100))
    readonly property string networkIcon: NetworkService.wifiMaterialSymbol

    implicitWidth: statusRow.width
    implicitHeight: M3Tokens.size.controlS

    Row {
        id: statusRow
        spacing: M3Tokens.spacing.small
        height: M3Tokens.size.controlS

        Row {
            spacing: M3Tokens.dp(2)
            MediaButton {
                iconName: "skip_previous"
                accessibleName: I18n.tr("Previous track")
                enabled: root.player !== null && root.player.canGoPrevious
                onClicked: root.player.previous()
            }
            MediaButton {
                iconName: root.player && root.player.isPlaying ? "pause" : "play_arrow"
                accessibleName: root.player && root.player.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                enabled: root.player !== null && root.player.canTogglePlaying
                onClicked: root.player.togglePlaying()
            }
            MediaButton {
                iconName: "skip_next"
                accessibleName: I18n.tr("Next track")
                enabled: root.player !== null && root.player.canGoNext
                onClicked: root.player.next()
            }
        }

        Item {
            id: titleViewport
            readonly property int marqueePauseMs: 1800
            width: Math.max(40, Math.min(220, root.parent.width - 530))
            height: M3Tokens.size.controlS
            clip: true
            readonly property real overflow: Math.max(0, titleText.implicitWidth - width)
            onOverflowChanged: restartScroll()
            function restartScroll() {
                titleScroll.stop();
                titleText.x = 0;
                if (overflow > 0 && root.visible)
                    titleScroll.start();
            }
            M3.Label {
                id: titleText
                anchors.verticalCenter: parent.verticalCenter
                renderType: titleScroll.running ? (M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.QtRendering) : M3Tokens.font.renderType
                text: root.title
                role: "bodyLarge"
                color: "#F5F7FA"
                onTextChanged: Qt.callLater(titleViewport.restartScroll)
            }
            Connections {
                target: root
                function onVisibleChanged() {
                    titleViewport.restartScroll();
                }
            }
            SequentialAnimation {
                id: titleScroll
                loops: Animation.Infinite
                PauseAnimation {
                    duration: M3Motion.scaledDuration(titleViewport.marqueePauseMs)
                }
                NumberAnimation {
                    target: titleText
                    property: "x"
                    to: -titleViewport.overflow
                    duration: Math.max(1800, titleViewport.overflow * 35)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1]
                }
                PauseAnimation {
                    duration: M3Motion.scaledDuration(titleViewport.marqueePauseMs)
                }
                NumberAnimation {
                    target: titleText
                    property: "x"
                    to: 0
                    duration: Math.max(1800, titleViewport.overflow * 35)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1]
                }
            }
        }

        Row {
            spacing: M3Tokens.spacing.extraSmall
            StatusIcon {
                symbol: WeatherService.hasValidData ? WeatherService.currentIconName || "cloud" : "cloud_off"
                description: WeatherService.hasValidData ? WeatherService.currentWeatherText : I18n.tr("Weather unavailable")
            }
            M3.Label {
                height: M3Tokens.size.controlS
                verticalAlignment: Text.AlignVCenter
                text: WeatherService.hasValidData ? Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + UiPreferences.weatherTemperatureSymbol() : "—"
                role: "bodyLarge"
                fontKind: "numeric"
                color: "#F5F7FA"
            }
        }

        StatusIcon {
            symbol: root.networkIcon
            active: NetworkService.connected
            description: !NetworkService.available ? I18n.tr("Network unavailable") : NetworkService.connected ? NetworkService.activeConnection || I18n.tr("Connected") : I18n.tr("Disconnected")
        }
        StatusIcon {
            visible: KeyboardIndicators.available
            symbol: "keyboard_capslock"
            active: KeyboardIndicators.available && KeyboardIndicators.capsLock
            description: active ? I18n.tr("Caps Lock on") : I18n.tr("Caps Lock off")
        }
        StatusIcon {
            visible: KeyboardIndicators.available
            symbol: "pin"
            active: KeyboardIndicators.available && KeyboardIndicators.numLock
            description: active ? I18n.tr("Num Lock on") : I18n.tr("Num Lock off")
        }
        Row {
            visible: PowerService.present
            spacing: M3Tokens.spacing.extraSmall
            StatusIcon {
                symbol: PowerService.charging ? "battery_android_bolt" : !isFinite(root.batteryPercent) ? "battery_android_question" : root.batteryPercent >= 95 ? "battery_android_full" : "battery_android_" + Math.max(0, Math.min(6, Math.floor(root.batteryPercent / 15)))
                description: PowerService.full ? I18n.tr("Fully charged") : PowerService.charging ? I18n.tr("Charging") : PowerService.powerConnected ? I18n.tr("Plugged in") : I18n.tr("On battery")
            }
            M3.Label {
                height: M3Tokens.size.controlS
                verticalAlignment: Text.AlignVCenter
                text: isFinite(root.batteryPercent) ? Math.round(root.batteryPercent) + "%" : "—"
                role: "bodyLarge"
                fontKind: "numeric"
                color: "#F5F7FA"
            }
        }
    }

    component MediaButton: Item {
        id: mediaBtn
        property string iconName: ""
        property string accessibleName: ""
        signal clicked

        width: M3Tokens.size.controlS
        height: M3Tokens.size.controlS
        focus: false
        activeFocusOnTab: false
        opacity: enabled ? 1 : 0.35

        Accessible.role: Accessible.Button
        Accessible.name: mediaBtn.accessibleName
        Accessible.onPressAction: if (mediaBtn.enabled) mediaBtn.clicked()

        M3.StateLayer {
            id: btnState
            anchors.fill: parent
            enabled: mediaBtn.enabled
            radius: Math.min(width, height) / 2
            color: "#F5F7FA"
            showFocusRing: false
            hovered: btnMouse.containsMouse
            pressed: btnMouse.pressed
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: mediaBtn.iconName
            iconSize: M3Tokens.size.iconM
            color: "#F5F7FA"
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            enabled: mediaBtn.enabled
            hoverEnabled: true
            cursorShape: mediaBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: mouse => btnState.startRipple(mouse.x, mouse.y)
            onReleased: btnState.finishRipple()
            onCanceled: btnState.clearRipple()
            onClicked: mediaBtn.clicked()
        }
    }
    component StatusIcon: Item {
        id: status
        required property string symbol
        required property string description
        property bool active: true
        width: M3Tokens.dp(28)
        height: M3Tokens.size.controlS
        Accessible.role: Accessible.StaticText
        Accessible.name: description
        MaterialSymbol {
            anchors.centerIn: parent
            text: status.symbol
            iconSize: M3Tokens.size.iconM
            color: status.active ? "#F5F7FA" : "#80F5F7FA"
        }
    }
}
