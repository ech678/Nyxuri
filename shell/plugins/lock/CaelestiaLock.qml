import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import qs.services.theme
import qs.ui.m3 as M3
import "components"

Item {
    id: root

    property var screen: null
    required property WlSessionLock lock
    property var context: null
    property var snapshotProvider: null
    property var snapshotResult: null
    property bool componentReady: false
    property bool snapshotResolved: false
    property bool startupStarted: false
    property bool isExiting: false
    property real morphProgress: 0
    property real containerScale: 0
    property real containerRotation: 180
    property real contentOpacity: 0
    property real contentScale: 0
    property real backgroundBlur: 0
    readonly property real lockHeightMult: 0.7
    readonly property real lockRatio: 16 / 9
    readonly property real targetHeight: Math.max(1, height * root.lockHeightMult)
    readonly property real targetWidth: targetHeight * root.lockRatio
    readonly property real compactSize: Math.min(LockMetrics.iconPanelSize, targetHeight)
    readonly property real compactRadius: compactSize / 4
    readonly property real panelRadius: LockMetrics.panelRadius
    readonly property bool contentMaskActive: root.contentOpacity > 0 && (root.isExiting || root.morphProgress < 0.999 || root.contentScale < 0.999)

    function resolveSnapshot() {
        if (!componentReady || snapshotResolved || !root.screen || !root.screen.name)
            return;

        snapshotResolved = true;
        snapshotResult = snapshotProvider ? snapshotProvider.snapshot(root.screen) : null;
        maybeStartStartupAnimation();
    }

    function maybeStartStartupAnimation() {
        if (startupStarted || !snapshotResolved)
            return;

        if (snapshotResult && snapshotImage.status !== Image.Ready && snapshotImage.status !== Image.Error)
            return;

        if (snapshotResult && snapshotImage.status === Image.Error)
            console.warn("Unable to display pre-lock snapshot for output " + root.screen.name);

        startupStarted = true;
        startupAnim.start();
    }

    function focusAuth() {
        lockContent.forceAuthFocus();
    }

    function forceAuthFocus() {
        focusAuth();
    }

    function startExitAnimation() {
        if (isExiting)
            return;

        startupAnim.stop();
        isExiting = true;
        exitAnim.start();
    }

    onScreenChanged: resolveSnapshot()
    Component.onCompleted: {
        componentReady = true;
        resolveSnapshot();
    }

    // Safety fallback: if snapshot or animation stalls, force lock UI visible within 500ms
    Timer {
        id: safetyFallbackTimer
        interval: 500
        running: root.containerScale < 1 || root.contentOpacity < 1
        onTriggered: {
            if (root.containerScale < 1 || root.contentOpacity < 1) {
                console.warn("[Lock] Safety fallback triggered: forcing CaelestiaLock visible");
                root.startupStarted = true;
                root.containerScale = 1;
                root.containerRotation = 360;
                root.morphProgress = 1;
                root.contentOpacity = 1;
                root.contentScale = 1;
                lockIcon.opacity = 0;
                root.focusAuth();
            }
        }
    }

    Rectangle {
        id: immediateFallback

        anchors.fill: parent
        color: M3Tokens.color.m3surface
    }

    Image {
        id: snapshotImage

        anchors.fill: parent
        source: root.snapshotResult ? root.snapshotResult.url : ""
        fillMode: Image.Stretch
        asynchronous: false
        cache: true
        visible: source !== ""
        layer.enabled: visible && status === Image.Ready && root.backgroundBlur > 0
        onStatusChanged: root.maybeStartStartupAnimation()

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: true
            blur: root.backgroundBlur
            blurMax: 64
            blurMultiplier: 1
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onPressed: root.focusAuth()
        onPositionChanged: root.focusAuth()
        onClicked: root.focusAuth()
    }

    Keys.onPressed: event => {
        root.focusAuth();
    }

    Connections {
        target: root.context
        ignoreUnknownSignals: true

        function onUnlockFailed() {
            root.isExiting = false;
            root.focusAuth();
        }

        function onShouldReFocus() {
            root.focusAuth();
        }
    }

    Connections {
        function onUnlock() {
            root.startExitAnimation();
        }

        target: root.lock
    }

    ParallelAnimation {
        id: startupAnim

        running: false
        onFinished: root.focusAuth()

        M3.EffectsAnim {
            speed: M3Motion.slow
            target: root
            property: "backgroundBlur"
            to: 1
        }

        SequentialAnimation {
            ParallelAnimation {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                    target: root
                    property: "containerScale"
                    to: 1
                }

                M3.SpatialAnim {
                    speed: M3Motion.fast
                    target: root
                    property: "containerRotation"
                    to: 360
                }
            }

            ParallelAnimation {
                M3.SpatialAnim {
                    speed: M3Motion.normal
                    target: root
                    property: "morphProgress"
                    to: 1
                }

                M3.SpatialAnim {
                    speed: M3Motion.fast
                    target: lockIcon
                    property: "rotation"
                    to: 360
                }

                M3.EffectsAnim {
                    speed: M3Motion.fast
                    target: lockIcon
                    property: "opacity"
                    to: 0
                }

                M3.EffectsAnim {
                    speed: M3Motion.fast
                    target: root
                    property: "contentOpacity"
                    to: 1
                }

                M3.SpatialAnim {
                    speed: M3Motion.normal
                    target: root
                    property: "contentScale"
                    to: 1
                }
            }
        }
    }

    Rectangle {
        id: morphContainer

        anchors.centerIn: parent
        clip: true
        width: root.compactSize + (root.targetWidth - root.compactSize) * root.morphProgress
        height: root.compactSize + (root.targetHeight - root.compactSize) * root.morphProgress
        radius: root.compactRadius + (root.panelRadius - root.compactRadius) * root.morphProgress
        rotation: root.containerRotation
        scale: root.containerScale
        color: BlurService.backgroundColor(M3Tokens.color.m3surface)
        layer.enabled: true

        Text {
            id: lockIcon

            anchors.centerIn: parent
            text: "lock"
            rotation: 180
            renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.QtRendering
            color: M3Tokens.color.m3onSurface
            font.family: Fonts.materialSymbolsRounded
            font.pixelSize: root.compactSize * 0.56
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        Item {
            id: contentClip

            anchors.fill: parent
            clip: true
            layer.enabled: root.contentMaskActive
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: contentClip.width
                    height: contentClip.height
                    radius: morphContainer.radius
                    color: "white"
                    antialiasing: true
                }
            }

            LockContent {
                id: lockContent

                anchors.centerIn: parent
                width: root.targetWidth - LockMetrics.outerPadding * 2
                height: root.targetHeight - LockMetrics.outerPadding * 2
                context: root.context
                screenHeight: root.height
                opacity: root.contentOpacity
                scale: root.contentScale
                visible: opacity > 0 || root.morphProgress > 0.96
            }
        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: M3Tokens.color.m3shadow
            shadowBlur: 0.8
            shadowVerticalOffset: 8
        }
    }

    SequentialAnimation {
        id: exitAnim

        onFinished: {
            if (root.context)
                root.context.finishUnlock();
            else
                root.lock.locked = false;
        }

        ParallelAnimation {
            M3.SpatialAnim {
                speed: M3Motion.normal
                target: root
                property: "morphProgress"
                to: 0
            }

            M3.SpatialAnim {
                speed: M3Motion.normal
                target: root
                property: "contentScale"
                to: 0
            }

            M3.EffectsAnim {
                speed: M3Motion.fast
                target: root
                property: "contentOpacity"
                to: 0
            }

            M3.EffectsAnim {
                speed: M3Motion.slow
                target: lockIcon
                property: "opacity"
                to: 1
            }

            M3.SpatialAnim {
                speed: M3Motion.fast
                target: lockIcon
                property: "rotation"
                to: 360
            }

            M3.EffectsAnim {
                speed: M3Motion.slow
                target: root
                property: "backgroundBlur"
                to: 0
            }
        }

        SequentialAnimation {
            PauseAnimation {
                duration: M3Motion.scaledDuration(M3Motion.effectsSpec(M3Motion.normal).duration)
            }

            M3.EffectsAnim {
                speed: M3Motion.fast
                target: morphContainer
                property: "opacity"
                to: 0
            }
        }
    }
}
