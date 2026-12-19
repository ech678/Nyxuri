// Fork & Trim: end4-pC modules/ii/background/widgets/visualizer/VisualizerWidget.qml
// Wired to Nyxuri IslandVisualizerService (lazy cava lease; zero duplicate Process).
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import Quickshell.Services.Mpris
import qs.commons
import qs.services
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: false
    property Item frameItem: null

    readonly property string style: String(widgetConfig.style || "bars")
    readonly property bool shaderStyle: ["aurora", "ring", "dots", "mirror"].indexOf(style) !== -1
    readonly property bool isRing: style === "ring"
    readonly property real sensitivity: Number(widgetConfig.sensitivity) || 1.0
    readonly property real bandHeight: Number(widgetConfig.bandHeight) || 180
    readonly property real ringSize: Number(widgetConfig.ringSize) || 280
    readonly property MprisPlayer activePlayer: MediaService.barActive
    readonly property string artUrl: activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""

    readonly property var themePalette: {
        const c = Appearance.m3colors;
        switch (root.style) {
        case "aurora": return [c.m3primary, c.m3tertiary, c.m3secondary];
        case "ring": return [c.m3primary, c.m3tertiary, c.m3primaryContainer];
        case "dots": return [c.m3onBackground, c.m3primary, c.m3error];
        default: return [c.m3primary, c.m3primaryContainer, c.m3tertiary];
        }
    }

    implicitWidth: isRing ? ringSize : 460
    implicitHeight: isRing ? ringSize : bandHeight

    Component.onCompleted: IslandVisualizerService.acquire()
    Component.onDestruction: IslandVisualizerService.release()

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    VisualizerEngine {
        id: levelEngine

        active: root.shaderStyle
        sensitivity: root.sensitivity
    }

    // Pure QML bars style (zero shader dependency, always works)
    Loader {
        anchors.fill: parent
        anchors.margins: root.showSurface ? NexusStyle.padding.medium : 0
        active: root.style === "bars"

        sourceComponent: Item {
            id: barsWrap

            readonly property var pts: IslandVisualizerService.points || []
            readonly property int count: Math.max(16, Math.min(48, pts.length > 0 ? pts.length : 32))

            Row {
                anchors.fill: parent
                spacing: 4

                Repeater {
                    model: barsWrap.count

                    delegate: Rectangle {
                        required property int index
                        readonly property real raw: index < barsWrap.pts.length ? Number(barsWrap.pts[index]) || 0 : 0
                        readonly property real norm: Math.max(0.04, Math.min(1, (raw / 1000) * root.sensitivity))

                        anchors.bottom: parent.bottom
                        width: Math.max(3, (barsWrap.width - (barsWrap.count - 1) * 4) / barsWrap.count)
                        height: Math.max(4, barsWrap.height * norm)
                        radius: NexusStyle.rounding.full
                        color: Appearance.m3colors.m3primary

                        Behavior on height {
                            NumberAnimation {
                                duration: 80
                                easing.type: Easing.OutQuad
                            }
                        }
                    }
                }
            }
        }
    }

    // GPU shader styles (aurora, mirror, dots, ring)
    Loader {
        anchors.fill: parent
        active: root.shaderStyle

        sourceComponent: Item {
            Item {
                id: coverItem

                width: 512
                height: 512
                visible: false
                layer.enabled: root.isRing

                Image {
                    id: coverImg

                    anchors.fill: parent
                    source: root.isRing ? root.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(512, 512)
                    asynchronous: true
                }
            }

            VisualizerShader {
                anchors.fill: parent
                style: root.style
                engine: levelEngine
                color1: root.themePalette[0]
                color2: root.themePalette[1]
                color3: root.themePalette[2]
                cover: root.isRing ? coverItem : null
                hasCover: root.isRing && coverImg.status === Image.Ready ? 1 : 0
            }
        }
    }
}
