// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Widgets/Taskbar.qml
// SPDX-License-Identifier: MIT
//
// Adapted to Nyxuri's CompositorDriver projection (`windows`,
// `activeWorkspaceForOutput`, `focusWindow`, `closeWindow`): shows app icons
// (with optional titles) for open windows on the active workspace or screen.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.commons
import qs.services
import qs.ui
import "../../common"
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property bool onlySameOutput: BarWidgetDefaults.option("taskbar", root.widgetEntry, "onlySameOutput")
    readonly property bool onlyActiveWorkspace: BarWidgetDefaults.option("taskbar", root.widgetEntry, "onlyActiveWorkspace")
    readonly property bool showTitle: BarWidgetDefaults.option("taskbar", root.widgetEntry, "showTitle")
    readonly property int maxTaskWidth: Math.max(60, Number(BarWidgetDefaults.option("taskbar", root.widgetEntry, "maxWidth") ?? 140))
    readonly property string hideMode: String(BarWidgetDefaults.option("taskbar", root.widgetEntry, "hideMode") || "hideEmpty")

    readonly property string outputName: root.QsWindow.window?.screen?.name ?? ""
    readonly property var activeWorkspace: CompositorDriver.activeWorkspaceForOutput(root.outputName)
    readonly property int focusedWindowId: Number(CompositorDriver.focusedWindow?.id ?? -1)

    readonly property var matchingWindows: {
        const list = CompositorDriver.windows ?? [];
        const activeWsId = Number(root.activeWorkspace?.id ?? -1);
        const wsList = CompositorDriver.workspaceList ?? [];
        const wsOutputMap = {};
        for (let i = 0; i < wsList.length; i += 1) {
            const ws = wsList[i];
            if (ws)
                wsOutputMap[Number(ws.id)] = String(ws.output || "");
        }
        return list.filter(win => {
            if (!win)
                return false;
            const winWs = Number(win.workspaceId ?? -1);
            if (root.onlyActiveWorkspace && activeWsId > 0 && winWs !== activeWsId)
                return false;
            if (root.onlySameOutput && root.outputName !== "") {
                const winOut = wsOutputMap[winWs] ?? "";
                if (winOut !== "" && winOut !== root.outputName)
                    return false;
            }
            return true;
        });
    }

    readonly property bool barWidgetVisible: root.hideMode !== "hideEmpty" || root.matchingWindows.length > 0
    visible: root.barWidgetVisible

    implicitWidth: !root.barWidgetVisible ? 0 : (root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : flow.implicitWidth + 4)
    implicitHeight: !root.barWidgetVisible ? 0 : (root.vertical ? flow.implicitHeight + 4 : PersonalizationConfig.resolvedBarHeight(root.barAxes))

    Flow {
        id: flow
        anchors.centerIn: parent
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 4

        Repeater {
            model: root.matchingWindows
            delegate: Rectangle {
                required property var modelData
                readonly property bool focused: Number(modelData?.id ?? -2) === root.focusedWindowId
                readonly property real baseH: Math.max(22, Math.min(28, PersonalizationConfig.resolvedBarHeight(root.barAxes) - 6))
                width: root.vertical ? baseH : (root.showTitle ? Math.min(root.maxTaskWidth, taskRow.implicitWidth + 12) : baseH)
                height: baseH
                radius: root.widgetEntry?.overrides?.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : baseH / 2
                color: focused ? Qt.alpha(Appearance.colors.colPrimary, 0.22) : (taskMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent")
                border.width: focused ? 1 : 0
                border.color: Appearance.colors.colPrimary

                RowLayout {
                    id: taskRow
                    anchors.centerIn: parent
                    width: parent.width - 8
                    spacing: 4

                    IconImage {
                        Layout.alignment: Qt.AlignVCenter
                        source: modelData?.iconPath ?? ""
                        implicitSize: Math.round(16 * BarScale.iconFor(root.widgetBar, root.widgetEntry))
                        visible: String(modelData?.iconPath ?? "") !== ""
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        visible: !root.vertical && root.showTitle
                        text: String(modelData?.title || modelData?.appId || "")
                        color: focused ? Appearance.colors.colPrimary : root.contentColor
                        font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: taskMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.LeftButton && modelData?.id !== undefined)
                            CompositorDriver.focusWindow(modelData.id);
                        else if (mouse.button === Qt.MiddleButton && modelData?.id !== undefined)
                            CompositorDriver.closeWindow(modelData.id);
                    }
                }

                PopupToolTip {
                    text: String(modelData?.title || modelData?.appId || "")
                    extraVisibleCondition: taskMouse.containsMouse && text !== ""
                }
            }
        }
    }
}
