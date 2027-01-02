import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import qs.services.surfaces
import qs.ui.m3 as M3
import ".."

Item {
    id: root

    required property WlSessionLock lock
    required property var context
    property var snapshotProvider: null
    property var screen: null
    readonly property var snapshotResult: snapshotProvider && screen ? snapshotProvider.snapshot(screen) : null
    readonly property bool snapshotReady: snapshotResult !== null && snapshot.status === Image.Ready
    property bool useSnapshot: true
    property bool started: false
    property bool exiting: false
    property real reveal: 0
    property real sceneOpacity: 1
    readonly property string screenName: screen ? screen.name : ""

    function startReveal() {
        if (started || exiting || !screen)
            return;
        if (snapshotResult && snapshot.status !== Image.Ready && snapshot.status !== Image.Error)
            return;
        if (!wallpaper.ready && wallpaper.imageStatus !== Image.Error)
            return;
        useSnapshot = snapshotReady;
        started = true;
        if (snapshotReady)
            entrance.start();
        else
            reveal = 1;
        content.forceAuthFocus();
    }

    function forceAuthFocus() {
        content.forceAuthFocus();
    }

    function focusAuth() {
        forceAuthFocus();
    }

    Connections {
        target: root.context
        ignoreUnknownSignals: true
        function onShouldReFocus() {
            root.forceAuthFocus();
        }
    }

    // Safety fallback: if snapshot or wallpaper stalls, force reveal within 500ms
    Timer {
        id: safetyFallbackTimer
        interval: 500
        running: !root.started
        onTriggered: {
            if (!root.started) {
                console.warn("[Lock] Safety fallback triggered: forcing DefaultLock visible");
                root.started = true;
                root.reveal = 1;
                root.forceAuthFocus();
            }
        }
    }

    onScreenChanged: Qt.callLater(startReveal)
    Component.onCompleted: Qt.callLater(startReveal)

    // Captured before acquiring the session lock. Decode synchronously so the
    // first surface frame already has a desktop underneath the reveal, but drop
    // both the QPixmapCache entry and the image source once the reveal settles.
    Image {
        id: snapshot
        anchors.fill: parent
        source: (root.snapshotResult && root.reveal < 0.999) ? root.snapshotResult.url : ""
        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
        fillMode: Image.Stretch
        asynchronous: false
        cache: false
        visible: root.useSnapshot && root.reveal < 0.999
        onStatusChanged: Qt.callLater(root.startReveal)
    }

    Item {
        id: discMask
        anchors.fill: parent
        visible: false
        layer.enabled: root.useSnapshot && root.reveal < 0.999

        Rectangle {
            readonly property real discRadius: Math.hypot(root.width, root.height) * root.reveal
            x: -discRadius
            y: -discRadius
            width: discRadius * 2
            height: width
            radius: discRadius
            color: "white"
        }
    }

    Item {
        id: scene
        anchors.fill: parent
        opacity: root.started ? (root.useSnapshot ? root.sceneOpacity : 1) : 0
        layer.enabled: root.useSnapshot && root.reveal < 0.999
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: discMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.5
        }

        Rectangle {
            anchors.fill: parent
            color: "#15191D"
        }

        Loader {
            id: wallpaper
            anchors.fill: parent
            active: Boolean(ActionGateway.wallpaperHost)
            source: Paths.fileUrl(Quickshell.shellDir + "/services/surfaces/WallpaperImageViewport.qml")
            readonly property bool ready: item ? item.ready : true
            readonly property int imageStatus: item ? item.imageStatus : Image.Ready
            onLoaded: {
                if (item) {
                    const wp = ActionGateway.wallpaperHost;
                    item.sourcePath = wp ? wp.wallpaperForScreen(root.screenName) : "";
                    item.imageFillMode = wp ? wp.qtFillMode(wp.fillModeForScreen(root.screenName)) : Image.PreserveAspectCrop;
                    item.panoramaEnabled = wp ? wp.fillModeForScreen(root.screenName) === "panorama" : false;
                }
            }
            Connections {
                target: wallpaper.item
                function onReadyChanged() {
                    Qt.callLater(root.startReveal);
                }
                function onImageStatusChanged() {
                    Qt.callLater(root.startReveal);
                }
            }
            layer.enabled: visible && width > 0 && height > 0
            layer.textureSize: Qt.size(Math.max(1, Math.round(width * 0.25)), Math.max(1, Math.round(height * 0.25)))
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 64
                blur: 1
                blurMultiplier: 1
                saturation: -0.2
            }
        }

        Rectangle {
            anchors.fill: parent
            color: "#66000000"
        }

        DefaultLockContent {
            id: content
            anchors.fill: parent
            context: root.context
            active: root.lock ? root.lock.locked : false
            enabled: !root.exiting
        }
    }

    Connections {
        target: root.lock
        function onUnlock() {
            if (root.exiting)
                return;
            root.exiting = true;
            entrance.stop();
            exitAnimation.start();
        }
    }

    M3.SpatialAnim {
        id: entrance
        speed: M3Motion.slow
        target: root
        property: "reveal"
        from: 0
        to: 1
    }

    M3.EffectsAnim {
        id: exitAnimation
        speed: M3Motion.normal
        target: root
        property: "sceneOpacity"
        to: 0
        onFinished: root.context.finishUnlock()
    }
}
