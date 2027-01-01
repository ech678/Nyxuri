import QtQuick
import QtQuick.Window
import QtQuick.Effects
import qs.commons
import qs.services
import qs.services.shell
import qs.services.system
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    required property var context
    property bool active: true
    property date now: new Date()
    property string dateText: ""
    property string _dateKey: ""
    readonly property bool authenticating: context.authRevealed
    readonly property bool busy: context.unlockInProgress
    readonly property real uiScale: Math.max(0, Math.min(1, (width - 48) / 360, height / 720))
    readonly property real contentWidth: 360 * uiScale
    readonly property real avatarSize: 240 * uiScale
    readonly property real fieldHeight: 64 * uiScale
    property real clockScale: authenticating ? 0.72 : 1
    property real authScale: authenticating ? 1 : 0.94

    Behavior on clockScale {
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }
    Behavior on authScale {
        M3.SpatialAnim {
            speed: M3Motion.slow
        }
    }
    property real clockOpacity: authenticating ? 0 : 1
    property real clockOffset: authenticating ? -80 * uiScale : 0
    property real authOpacity: authenticating ? 1 : 0
    property real authOffset: authenticating ? 0 : 56 * uiScale

    function forceAuthFocus() {
        capture.forceAuthFocus();
    }

    function refreshDate() {
        const date = root.now;
        const key = date.getFullYear() + "-" + (date.getMonth() + 1) + "-" + date.getDate()
            + "|" + I18n.language + "|" + Qt.uiLanguage;
        if (key === root._dateKey)
            return;
        root._dateKey = key;
        root.dateText = date.toLocaleDateString(Qt.locale(Qt.uiLanguage), I18n.tr("yyyy MMMM d, dddd"));
    }

    // Independent effects and spatial curves keep the incoming form legible
    // while the clock clears it. Reversing midway continues from current values.
    Behavior on clockOpacity {
        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on clockOffset {
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }
    Behavior on authOpacity {
        M3.EffectsAnim {
            speed: M3Motion.normal
        }
    }
    Behavior on authOffset {
        M3.SpatialAnim {
            speed: M3Motion.slow
        }
    }

    Timer {
        id: clockTimer
        interval: 1000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = new Date();
            root.refreshDate();
        }
    }

    Connections {
        target: root.context
        ignoreUnknownSignals: true
        function onShouldReFocus() {
            root.forceAuthFocus();
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onPressed: {
            root.context.authRevealed = true;
            root.forceAuthFocus();
        }
        onPositionChanged: {
            root.forceAuthFocus();
        }
        onClicked: {
            root.context.authRevealed = true;
            root.forceAuthFocus();
        }
    }

    DefaultLockStatus {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 24
        active: root.active
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24 * root.uiScale + root.clockOffset
        width: parent.width - 48
        spacing: M3Tokens.spacing.medium
        opacity: root.clockOpacity
        scale: root.clockScale

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: M3Tokens.dp(18)

            Text {
                text: (UiPreferences.useTwelveHourClock ? String((root.now.getHours() + 11) % 12 + 1) : String(root.now.getHours()).padStart(2, "0")) + ":" + Qt.formatTime(root.now, "mm")
                color: "white"
                font.family: Fonts.numeric
                font.pixelSize: Math.min(root.width * 0.19, root.height * 0.24, 240)
                font.weight: Font.DemiBold
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: parent.height * 0.18
                visible: UiPreferences.useTwelveHourClock
                text: root.now.getHours() < 12 ? Qt.locale(Qt.uiLanguage).amText : Qt.locale(Qt.uiLanguage).pmText
                color: "white"
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                font.family: Fonts.numeric
                font.pixelSize: Math.min(root.width * 0.045, 48)
                font.weight: Font.Medium
            }
        }

        Text {
            width: parent.width
            text: root.dateText
            color: "white"
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            font.family: Fonts.ui
            font.pixelSize: Math.min(26, root.width * 0.035)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }
    }

    Column {
        id: authRow
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24 * root.uiScale + root.authOffset
        width: root.contentWidth
        spacing: M3Tokens.spacingRaw.extraLarge * root.uiScale
        opacity: root.authOpacity
        scale: root.authScale

        Rectangle {
            width: root.avatarSize
            height: width
            radius: width / 2
            color: "#53616B"
            anchors.horizontalCenter: parent.horizontalCenter

            Text {
                anchors.centerIn: parent
                text: SystemIdentityService.accountName.slice(0, 1).toUpperCase()
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                font.family: Fonts.ui
                font.pixelSize: parent.width * 0.4
                color: "#F5F7FA"
            }

            Image {
                anchors.fill: parent
                source: AvatarService.avatarUrl
                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: status === Image.Ready
                layer.enabled: status === Image.Ready
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: avatarMask
                }
            }

            Rectangle {
                id: avatarMask
                anchors.fill: parent
                radius: width / 2
                layer.enabled: true
                visible: false
            }
        }

        Column {
            width: parent.width
            spacing: M3Tokens.dp(18) * root.uiScale

            Text {
                width: parent.width
                height: 52 * root.uiScale
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                text: SystemIdentityService.accountName
                color: "white"
                renderType: M3Tokens.font.renderType
                font.hintingPreference: M3Tokens.font.hintingPreference
                font.family: M3Tokens.font.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.displaySmall.size) * root.uiScale
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Rectangle {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                width: 280 * root.uiScale
                height: root.fieldHeight
                radius: height / 2
                color: "#D6DCE0"
                border.width: 2 * root.uiScale
                border.color: "#647078"

                PasswordCapture {
                    id: capture
                    anchors.fill: parent
                    anchors.leftMargin: 24 * root.uiScale
                    anchors.rightMargin: 24 * root.uiScale
                    context: root.context
                    onKeyPressed: event => {
                        root.context.authRevealed = true;
                        if (event.key === Qt.Key_Escape)
                            root.context.authRevealed = false;
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.context.currentText.length === 0 && !root.busy
                    text: I18n.tr("Password")
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    font.family: M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size) * root.uiScale
                    color: "#4D5861"
                }

                ListModel {
                    id: dots
                }

                ListView {
                    id: dotsView
                    readonly property real availableWidth: field.width - 48 * root.uiScale
                    readonly property real naturalWidth: count > 0 ? count * (26 * root.uiScale) - spacing + 8 * root.uiScale : 0
                    anchors.centerIn: parent
                    width: Math.min(availableWidth, naturalWidth)
                    leftMargin: 4 * root.uiScale
                    rightMargin: 4 * root.uiScale
                    height: 28 * root.uiScale
                    orientation: ListView.Horizontal
                    interactive: false
                    clip: true
                    spacing: M3Tokens.dp(10) * root.uiScale
                    model: dots
                    // Center short input; smoothly follow the tail once it fills
                    // the viewport. Never jump by a whole dot with positionViewAtEnd.
                    // Use capacity, not the animated width, to avoid transient overflow.
                    contentX: Math.max(0, naturalWidth - availableWidth) - leftMargin
                    cacheBuffer: 52 * root.uiScale
                    Behavior on contentX {
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                            schemeOverride: "standard"
                        }
                    }
                    Behavior on width {
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }

                    delegate: Item {
                        id: dot
                        readonly property real viewportCenter: x + width / 2 - dotsView.contentX
                        readonly property real edgeFade: dotsView.naturalWidth > dotsView.availableWidth ? Math.min(1, Math.max(0, viewportCenter / (14 * root.uiScale)), Math.max(0, (dotsView.width - viewportCenter) / (14 * root.uiScale))) : 1
                        opacity: edgeFade
                        width: 16 * root.uiScale
                        height: 28 * root.uiScale
                        ListView.onRemove: {
                            ListView.delayRemove = true;
                            appear.stop();
                            disappear.start();
                        }
                        Rectangle {
                            id: circle
                            anchors.centerIn: parent
                            width: 16 * root.uiScale
                            height: width
                            radius: width / 2
                            color: "#20252B"
                            M3.EffectsAnim {
                                id: appear
                                speed: M3Motion.fast
                                running: true
                                target: circle
                                properties: "scale,opacity"
                                from: 0
                                to: 1
                            }
                            M3.EffectsAnim {
                                id: disappear
                                speed: M3Motion.fast
                                target: circle
                                properties: "scale,opacity"
                                to: 0
                                onFinished: dot.ListView.delayRemove = false
                            }
                        }
                    }
                }

                Rectangle {
                    id: errorBorder
                    anchors.fill: parent
                    radius: field.radius
                    color: "#30FFB4BC"
                    border.width: 3 * root.uiScale
                    border.color: "#FFB4BC"
                    opacity: 0

                    SequentialAnimation {
                        id: failureFlash
                        loops: 2
                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorBorder
                            property: "opacity"
                            from: 0
                            to: 1
                        }
                        PauseAnimation {
                            duration: M3Motion.scaledDuration(80)
                        }
                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorBorder
                            property: "opacity"
                            to: 0
                        }
                        PauseAnimation {
                            duration: M3Motion.scaledDuration(80)
                        }
                    }
                }

                M3.LoadingIndicator {
                    anchors.centerIn: parent
                    size: M3Tokens.size.iconM
                    contained: false
                    running: root.busy && root.context.currentText.length === 0
                    visible: running
                    indicatorColor: "#20252B"
                }
            }
        }
    }

    M3.LoadingIndicator {
        anchors.top: authRow.bottom
        anchors.topMargin: 12 * root.uiScale
        anchors.horizontalCenter: parent.horizontalCenter
        size: M3Tokens.size.iconM
        contained: false
        running: root.busy && root.context.currentText.length > 0
        visible: running
        indicatorColor: "#F5F7FA"
        opacity: root.authOpacity
    }

    Connections {
        target: root.context
        function onCurrentTextChanged() {
            const length = root.context.currentText.length;
            if (length > 0)
                root.context.authRevealed = true;
            while (dots.count < length)
                dots.append({});
            while (dots.count > length)
                dots.remove(dots.count - 1);
        }
        function onUnlockFailed() {
            failureFlash.restart();
            root.forceAuthFocus();
        }
    }

    Component.onDestruction: {
        clockTimer.stop();
    }
}
