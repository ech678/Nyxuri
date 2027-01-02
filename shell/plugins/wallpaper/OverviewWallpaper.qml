pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import "components"

Variants {
    model: PersonalizationConfig.overviewEnabled ? Quickshell.screens : []

    PanelWindow {
        id: overviewWindow

        required property var modelData

        screen: modelData
        color: "transparent"
        visible: PersonalizationConfig.overviewEnabled

        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "nyxuri-overview-wallpaper"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        mask: Region {
            item: Item {}
        }

        Item {
            id: root

            anchors.fill: parent
            clip: true

            property int serviceRevision: WallpaperService.revision
            property int settingsRevision: WallpaperService.settingsRevision
            readonly property int blurOverflow: PersonalizationConfig.overviewBlurRadius > 0 ? 64 : 0
            readonly property string targetSource: serviceRevision >= 0 ? WallpaperService.overviewWallpaperForScreen(modelData.name) : ""
            readonly property string targetFillModeName: settingsRevision >= 0 ? WallpaperService.overviewFillModeForScreen(modelData.name) : "Fill"
            readonly property bool needsEffect: PersonalizationConfig.overviewBlurRadius > 0 || PersonalizationConfig.overviewSaturation !== 1 || PersonalizationConfig.overviewContrast !== 1
            readonly property size frozenTextureSize: {
                const scale = PersonalizationConfig.overviewBlurRadius > 0 ? 0.25 : 1.0;
                return Qt.size(Math.max(1, Math.round(root.width * scale)), Math.max(1, Math.round(root.height * scale)));
            }
            // Freeze blurred overview wallpaper into a 0.25x static texture after
            // 3 frames settle, then unload the live MultiEffect + transition surface.
            property bool _liveActive: true
            property int _settleFrames: 0

            function _requestRefreeze() {
                root._settleFrames = 0;
                root._liveActive = true;
            }

            function reportSurface() {
                const item = liveRendererLoader.item;
                if (item)
                    WallpaperService.reportOverviewSurface(modelData.name, !PersonalizationConfig.overviewEnabled || item.ready, item.lastError);
                else if (frozenSnapshot.sourceItem === null && root.targetSource !== "")
                    WallpaperService.reportOverviewSurface(modelData.name, true, "");
            }

            onTargetSourceChanged: {
                root._requestRefreeze();
                Qt.callLater(root.reportSurface);
            }
            onTargetFillModeNameChanged: root._requestRefreeze()
            onNeedsEffectChanged: root._requestRefreeze()
            onWidthChanged: root._requestRefreeze()
            onHeightChanged: root._requestRefreeze()
            Connections {
                target: PersonalizationConfig
                function onOverviewBlurRadiusChanged() { root._requestRefreeze(); }
                function onOverviewSaturationChanged() { root._requestRefreeze(); }
                function onOverviewContrastChanged() { root._requestRefreeze(); }
            }
            Component.onCompleted: Qt.callLater(root.reportSurface)

            // Keep frozenSnapshot bound to a persistent liveContainer Item so
            // unloading liveRendererLoader never nulls sourceItem and wipes the
            // cached blurred texture (matches dux-shell BlurredWallpaperBackground).
            Item {
                id: liveContainer
                anchors.fill: parent
                visible: root._liveActive

                Loader {
                    id: liveRendererLoader
                    anchors.fill: parent
                    active: root._liveActive
                    sourceComponent: Item {
                        id: liveRoot
                        anchors.fill: parent
                        readonly property bool ready: renderer.ready
                        readonly property string lastError: renderer.lastError

                        WallpaperTransitionSurface {
                            id: renderer

                            anchors.fill: parent
                            anchors.margins: -root.blurOverflow
                            sourcePath: root.targetSource
                            previewSource: WallpaperPaletteSession.previewForScreen("overview", modelData.name)
                            imageFillMode: WallpaperService.qtFillMode(root.targetFillModeName)
                            shaderFillMode: WallpaperService.shaderFillMode(root.targetFillModeName)
                            transitionType: PersonalizationConfig.overviewTransitionType
                            includedTransitions: PersonalizationConfig.includedTransitions
                            transitionDurationMs: PersonalizationConfig.transitionDurationMs
                            transitionEasingMode: PersonalizationConfig.transitionEasingMode
                            transitionBezierCurve: PersonalizationConfig.transitionBezierCurve
                            textureWidth: Math.min(Math.max(1, Math.round(root.width * (PersonalizationConfig.overviewBlurRadius > 0 ? 0.5 : Math.max(1, Number(modelData?.devicePixelRatio) || 1)))), 8192)
                            textureHeight: Math.min(Math.max(1, Math.round(root.height * (PersonalizationConfig.overviewBlurRadius > 0 ? 0.5 : Math.max(1, Number(modelData?.devicePixelRatio) || 1)))), 8192)

                            layer.enabled: root.needsEffect
                            layer.textureSize: root.frozenTextureSize
                            layer.effect: MultiEffect {
                                blurEnabled: PersonalizationConfig.overviewBlurRadius > 0
                                blur: PersonalizationConfig.overviewBlurRadius / 100
                                blurMax: 64
                                saturation: PersonalizationConfig.overviewSaturation - 1
                                contrast: PersonalizationConfig.overviewContrast - 1
                            }

                            onReadyChanged: {
                                root.reportSurface();
                                if (renderer.ready && !renderer.effectActive)
                                    freezeTimer.restart();
                            }
                            onEffectActiveChanged: {
                                if (!renderer.effectActive && renderer.ready)
                                    freezeTimer.restart();
                            }
                            onLastErrorChanged: root.reportSurface()
                            onLoadFailed: (source, message) => {
                                WallpaperService.reportOverviewSurface(modelData.name, false, message);
                            }
                        }

                        Timer {
                            id: freezeTimer
                            interval: 64
                            repeat: true
                            running: liveRendererLoader.active && renderer.ready && !renderer.effectActive && WallpaperPaletteSession.previewForScreen("overview", modelData.name) === ""
                            onTriggered: {
                                if (!renderer.ready || renderer.effectActive) {
                                    root._settleFrames = 0;
                                    return;
                                }
                                if (WallpaperPaletteSession.previewForScreen("overview", modelData.name) !== "") {
                                    root._settleFrames = 0;
                                    return;
                                }
                                frozenSnapshot.scheduleUpdate();
                                root._settleFrames += 1;
                                if (root._settleFrames >= 3) {
                                    stop();
                                    root._liveActive = false;
                                }
                            }
                        }
                    }
                }
            }

            ShaderEffectSource {
                id: frozenSnapshot
                anchors.fill: parent
                anchors.margins: -root.blurOverflow
                sourceItem: liveContainer
                live: false
                hideSource: false
                recursive: false
                mipmap: false
                smooth: true
                textureSize: root.frozenTextureSize
                visible: !root._liveActive
            }

            Rectangle {
                anchors.fill: parent
                color: Appearance.m3colors.m3scrim
                opacity: PersonalizationConfig.overviewDim
            }
        }
    }
}
