import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.effects
import qs.services
import qs.services.input
import qs.services.shell
import "../cards"
import qs.commons.i18n
import qs.ui.m3 as M3
import ".."

Item {
    id: root

    property var context: null
    property real screenHeight: height
    readonly property real availableWidth: width
    readonly property real availableHeight: height
    readonly property bool veryCompact: availableHeight < LockMetrics.veryCompactBreakpoint
    readonly property bool compact: availableHeight < LockMetrics.compactBreakpoint
    readonly property bool spacious: availableHeight >= LockMetrics.fetchExpandedBreakpoint
    readonly property real centerScale: Math.min(1, root.screenHeight / 1440)
    readonly property real centerWidth: LockMetrics.centerWidth * centerScale
    readonly property int clockHour24: clockTimer.now.getHours()
    readonly property int clockHour: UiPreferences.useTwelveHourClock ? ((clockHour24 + 11) % 12) + 1 : clockHour24

    function forceAuthFocus() {
        authCard.forceActiveFocus();
    }

    RowLayout {
        anchors.fill: parent
        spacing: LockMetrics.columnGap

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: LockMetrics.cardGap

            WeatherCard {
                Layout.fillWidth: true
                radius: LockMetrics.cardRadiusSmall
                topLeftRadius: LockMetrics.cardRadius
                availableHeight: root.availableHeight
            }

            LockFetchCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                detailLevel: root.spacious ? 3 : root.compact ? (root.veryCompact ? 0 : 1) : 2
                radius: LockMetrics.cardRadiusSmall
            }

            MediaCard {
                Layout.fillWidth: true
                compact: root.compact
                radius: LockMetrics.cardRadiusSmall
                bottomLeftRadius: LockMetrics.cardRadius
            }
        }

        ColumnLayout {
            Layout.preferredWidth: root.centerWidth
            Layout.fillHeight: true
            Layout.fillWidth: false
            spacing: LockMetrics.columnGap

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: M3Tokens.spacing.small

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: String(root.clockHour).padStart(2, "0")
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3secondary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: Math.floor(LockMetrics.timeFontSize * root.centerScale)
                    font.bold: true
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: ":"
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3primary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: Math.floor(LockMetrics.timeFontSize * root.centerScale)
                    font.bold: true
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: Qt.formatTime(clockTimer.now, "mm")
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3secondary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: Math.floor(LockMetrics.timeFontSize * root.centerScale)
                    font.bold: true
                }

                Text {
                    Layout.leftMargin: M3Tokens.spacing.small
                    Layout.alignment: Qt.AlignVCenter
                    visible: UiPreferences.useTwelveHourClock
                    text: Qt.formatTime(clockTimer.now, "AP")
                    renderType: M3Tokens.font.renderType
                    font.hintingPreference: M3Tokens.font.hintingPreference
                    color: M3Tokens.color.m3primary
                    font.family: M3Tokens.font.numeric
                    font.pixelSize: Math.floor(LockMetrics.timeSuffixFontSize * root.centerScale)
                    font.bold: true
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: -LockMetrics.outerPadding * 2
                text: Qt.formatDate(clockTimer.now, "dddd, d MMMM yyyy")
                renderType: M3Tokens.font.renderType
                font.hintingPreference: M3Tokens.font.hintingPreference
                color: M3Tokens.color.m3tertiary
                font.family: M3Tokens.font.numeric
                font.pixelSize: Math.floor(LockMetrics.dateFontSize * root.centerScale)
                font.bold: true
            }

            Item {
                Layout.preferredWidth: root.centerWidth / 2
                Layout.preferredHeight: root.centerWidth / 2
                Layout.topMargin: LockMetrics.columnGap
                Layout.alignment: Qt.AlignHCenter

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: M3Tokens.color.m3surfaceContainer
                }

                Image {
                    id: fallbackAvatarImg

                    anchors.fill: parent
                    source: Paths.fileUrl(Paths.defaultAvatar)
                    sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: avatarImg.status !== Image.Ready && status === Image.Ready
                    cache: true
                    layer.enabled: visible && width > 0 && height > 0
                    layer.effect: RoundedMaskEffect {
                        radius: Math.min(fallbackAvatarImg.width, fallbackAvatarImg.height) / 2
                    }
                }

                Image {
                    id: avatarImg

                    anchors.fill: parent
                    source: AvatarService.avatarUrl
                    sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                    cache: false
                    layer.enabled: visible && width > 0 && height > 0
                    layer.effect: RoundedMaskEffect {
                        radius: Math.min(avatarImg.width, avatarImg.height) / 2
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: "person"
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
                    font.hintingPreference: Font.PreferNoHinting
                    visible: avatarImg.status !== Image.Ready && fallbackAvatarImg.status !== Image.Ready
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.family: M3Tokens.font.iconRounded
                    font.pixelSize: parent.width * 0.45
                }
            }

            AuthCard {
                id: authCard

                Layout.preferredWidth: root.centerWidth * 0.8
                Layout.preferredHeight: LockMetrics.authHeight
                Layout.alignment: Qt.AlignHCenter
                context: root.context
                onRequestUnlock: {
                    if (root.context)
                        root.context.tryUnlock();
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.topMargin: -M3Tokens.spacing.extraLarge
                implicitHeight: Math.max(errorMessage.implicitHeight, stateMessage.implicitHeight, 18)

                M3.Label {
                    id: errorMessage

                    role: "bodyMedium"
                    fontKind: "numeric"
                    property string msg: root.context && root.context.showFailure ? I18n.tr("Incorrect password. Try again.") : ""
                    property string pendingText: ""

                    function showText(newText) {
                        if (newText === text && opacity > 0) {
                            errorExitAnim.stop();
                            if (scale < 1)
                                errorAppearAnim.restart();
                            else
                                errorFlashAnim.restart();
                            return;
                        }
                        errorExitAnim.stop();
                        errorFlashAnim.stop();
                        if (opacity > 0 && text.length > 0) {
                            pendingText = newText;
                            errorSwapAnim.restart();
                            return;
                        }
                        text = newText;
                        errorAppearAnim.restart();
                    }

                    function hideText() {
                        pendingText = "";
                        errorAppearAnim.stop();
                        errorFlashAnim.stop();
                        errorSwapAnim.stop();
                        errorExitAnim.restart();
                    }

                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: ""
                    opacity: 0
                    scale: 0.7
                    color: M3Tokens.color.m3error
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.2
                    onMsgChanged: {
                        if (msg.length > 0)
                            showText(msg);
                        else
                            hideText();
                    }

                    ParallelAnimation {
                        id: errorAppearAnim

                        onFinished: errorFlashAnim.restart()

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: errorMessage
                            property: "scale"
                            to: 1
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    SequentialAnimation {
                        id: errorSwapAnim

                        onFinished: errorFlashAnim.restart()

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: errorMessage
                                property: "scale"
                                to: 0.7
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: errorMessage
                                property: "opacity"
                                to: 0
                            }
                        }

                        ScriptAction {
                            script: {
                                errorMessage.text = errorMessage.pendingText;
                                errorMessage.pendingText = "";
                            }
                        }

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: errorMessage
                                property: "scale"
                                to: 1
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: errorMessage
                                property: "opacity"
                                to: 1
                            }
                        }
                    }

                    SequentialAnimation {
                        id: errorFlashAnim

                        loops: 2
                        onFinished: {
                            if (root.context && root.context.showFailure)
                                root.context.showFailure = false;
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 0.3
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: errorMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    ParallelAnimation {
                        id: errorExitAnim

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: errorMessage
                            property: "scale"
                            to: 0.7
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.slow
                            target: errorMessage
                            property: "opacity"
                            to: 0
                        }
                    }
                }

                M3.Label {
                    id: stateMessage
                    role: "bodyLarge"
                    fontKind: "numeric"
                    // Hide immediately on loss of trust, including any fading old text.
                    visible: KeyboardIndicators.available

                    property string msg: {
                        if (!KeyboardIndicators.available)
                            return "";
                        if (KeyboardIndicators.capsLock && KeyboardIndicators.numLock)
                            return I18n.tr("Caps Lock and Num Lock are on.");

                        if (KeyboardIndicators.capsLock)
                            return I18n.tr("Caps Lock is on.");

                        if (KeyboardIndicators.numLock)
                            return I18n.tr("Num Lock is on.");

                        return "";
                    }
                    property bool blocked: errorMessage.msg.length > 0
                    property bool shouldBeVisible: false
                    property string pendingText: ""

                    function refresh() {
                        if (blocked || msg.length === 0) {
                            hideText();
                            return;
                        }
                        showText(msg);
                    }

                    function showText(newText) {
                        shouldBeVisible = true;
                        stateExitAnim.stop();
                        if (newText === text && opacity > 0)
                            return;

                        if (opacity > 0 && text.length > 0) {
                            pendingText = newText;
                            stateSwapAnim.restart();
                            return;
                        }
                        text = newText;
                        stateEnterAnim.restart();
                    }

                    function hideText() {
                        shouldBeVisible = false;
                        pendingText = "";
                        stateEnterAnim.stop();
                        stateSwapAnim.stop();
                        stateExitAnim.restart();
                    }

                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: ""
                    opacity: 0
                    scale: 0.7
                    color: M3Tokens.color.m3onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeight: 1.2
                    onMsgChanged: {
                        refresh();
                    }
                    onBlockedChanged: refresh()

                    ParallelAnimation {
                        id: stateEnterAnim

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: stateMessage
                            property: "scale"
                            to: 1
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.fast
                            target: stateMessage
                            property: "opacity"
                            to: 1
                        }
                    }

                    SequentialAnimation {
                        id: stateSwapAnim

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: stateMessage
                                property: "scale"
                                to: 0.7
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: stateMessage
                                property: "opacity"
                                to: 0
                            }
                        }

                        ScriptAction {
                            script: {
                                stateMessage.text = stateMessage.pendingText;
                                stateMessage.pendingText = "";
                            }
                        }

                        ParallelAnimation {
                            M3.SpatialAnim {
                                speed: M3Motion.normal
                                target: stateMessage
                                property: "scale"
                                to: 1
                            }

                            M3.EffectsAnim {
                                speed: M3Motion.fast
                                target: stateMessage
                                property: "opacity"
                                to: 1
                            }
                        }
                    }

                    ParallelAnimation {
                        id: stateExitAnim

                        onFinished: {
                            if (!stateMessage.shouldBeVisible)
                                stateMessage.text = "";
                        }

                        M3.SpatialAnim {
                            speed: M3Motion.normal
                            target: stateMessage
                            property: "scale"
                            to: 0.7
                        }

                        M3.EffectsAnim {
                            speed: M3Motion.slow
                            target: stateMessage
                            property: "opacity"
                            to: 0
                        }
                    }
                }

                Behavior on implicitHeight {
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: LockMetrics.cardGap

            SystemGrid {
                Layout.fillWidth: true
                radius: LockMetrics.cardRadiusSmall
                topRightRadius: LockMetrics.cardRadius
            }

            NotificationCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                compact: root.compact
                veryCompact: root.veryCompact
                radius: LockMetrics.cardRadiusSmall
                bottomRightRadius: LockMetrics.cardRadius
            }
        }
    }

    Timer {
        id: clockTimer

        property date now: new Date()

        interval: 1000
        running: true
        repeat: true
        onTriggered: now = new Date()
    }

    ServiceRef {
        service: KeyboardIndicators
    }

    Component.onDestruction: {
        clockTimer.stop();
    }
}
