import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.services
import qs.services.media
import qs.commons
import qs.ui
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import "../../common/lib/BarStyle.js" as BarStyle
import qs.ui.m3 as M3

Item {
    id: root
    property var widgetEntry: null
    property var widgetBar: null
    property color contentColor: Appearance.colors.colPrimary
    property bool contentColorOverridden: false
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)
    readonly property bool hideWhenIdle: BarWidgetDefaults.option("visualizer", root.widgetEntry, "hideWhenIdle")
    property bool spectrumMirrored: BarWidgetDefaults.option("visualizer", root.widgetEntry, "spectrumMirrored")
    readonly property MprisPlayer activePlayer: MprisController.barActivePlayer
    readonly property bool isPlaying: activePlayer?.isPlaying ?? false
    // The host bar owns one cava process and hands its spectrum to every
    // visualizer it loaded (the showcase layout uses two, mirrored). Falling
    // back to a private process keeps the widget usable standalone, but the
    // bar always supplies `sharedPoints`, so only one cava ever runs.
    property var sharedPoints: null
    property real sharedCeiling: -1
    property bool sharedSignalActive: false
    readonly property list<real> points: root.sharedPoints ?? localCava.points
    readonly property real normalizationCeiling: root.sharedCeiling > 0 ? root.sharedCeiling : localCava.normalizationCeiling
    readonly property bool visualActive: root.sharedPoints === null ? localCava.audioSignalActive : root.sharedSignalActive
    readonly property bool barWidgetVisible: !root.hideWhenIdle || root.visualActive
    property int barCount: BarWidgetDefaults.option("visualizer", root.widgetEntry, "barCount")

    CavaProcess {
        id: localCava
        active: root.isPlaying && root.sharedPoints === null
        sampleCount: root.barCount
    }

    Component.onDestruction: {
        localCava.active = false;
    }
    property real dotSize: BarWidgetDefaults.option("visualizer", root.widgetEntry, "dotSize")
    property real dotSpacing: BarWidgetDefaults.option("visualizer", root.widgetEntry, "dotSpacing")
    property real maxBarHeight: (vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : PersonalizationConfig.resolvedBarHeight(root.barAxes)) * 0.7
    readonly property color barTint: root.contentColorOverridden ? root.contentColor : Appearance.colors.colPrimary
    visible: root.barWidgetVisible
    implicitWidth: !root.barWidgetVisible ? 0 : (vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : (isMaterial ? barsRow.implicitWidth + 16 : barCount * (dotSize + dotSpacing)))
    implicitHeight: !root.barWidgetVisible ? 0 : (vertical ? (isMaterial ? barsColumn.implicitHeight + 16 : barCount * (dotSize + dotSpacing)) : PersonalizationConfig.resolvedBarHeight(root.barAxes))

    transform: Scale {
        xScale: !root.vertical && root.spectrumMirrored ? -1 : 1
        origin.x: root.width / 2
    }

    Row {
        id: barsRow
        visible: !root.vertical
        anchors.centerIn: parent
        height: root.height
        spacing: root.dotSpacing

        Repeater {
            model: root.vertical ? 0 : root.barCount
            Rectangle {
                required property int index
                width: root.dotSize
                property real pointValue: {
                    if (!root.visualActive)
                        return root.dotSize;
                    if (root.points.length === 0)
                        return root.dotSize;
                    const idx = Math.floor(index * root.points.length / root.barCount);
                    const v = root.points[idx] ?? 0;
                    return Math.max(root.dotSize, (v / Math.max(1, root.normalizationCeiling)) * root.maxBarHeight);
                }
                height: pointValue
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.barTint
                opacity: root.visualActive ? 0.85 : 0
                Behavior on height {
                    NumberAnimation {
                        duration: 80
                        easing.type: Easing.OutQuad
                    }
                }
                Behavior on opacity {
                    M3.EffectsAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }
    }

    Column {
        id: barsColumn
        visible: root.vertical
        anchors.centerIn: parent
        width: root.width
        spacing: root.dotSpacing

        Repeater {
            model: root.vertical ? root.barCount : 0
            Rectangle {
                required property int index
                height: root.dotSize
                property real pointValue: {
                    if (!root.visualActive)
                        return root.dotSize;
                    if (root.points.length === 0)
                        return root.dotSize;
                    const rawIndex = root.spectrumMirrored ? (root.barCount - 1 - index) : index;
                    const idx = Math.floor(rawIndex * root.points.length / root.barCount);
                    const v = root.points[idx] ?? 0;
                    return Math.max(root.dotSize, (v / Math.max(1, root.normalizationCeiling)) * root.maxBarHeight);
                }
                width: pointValue
                radius: height / 2
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.barTint
                opacity: root.visualActive ? 0.85 : 0
                Behavior on width {
                    NumberAnimation {
                        duration: 80
                        easing.type: Easing.OutQuad
                    }
                }
                Behavior on opacity {
                    M3.EffectsAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }
    }
}
