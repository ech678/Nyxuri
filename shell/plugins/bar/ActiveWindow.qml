// Fork & Trim: end4-pC modules/ii/bar/ActiveWindow.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri (B8.5):
//   - Hyprland ToplevelManager / WM.* / SystemAppearance / AppSearch replaced
//     by the single compositor projection: CompositorDriver.focusedWindow,
//     activeWorkspaceForOutput and windowsForWorkspace.
//   - Upstream debug console.log block dropped.
//   - Upstream "biggest window" ranking has no Niri equivalent (window geometry
//     is not in the IPC payload), so the fallback is the first window of the
//     focused output's active workspace in scroll order.
//   - contentColor / contentColorOverridden kept so BarGroup's per-widget style
//     override can tint the text.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.commons
import qs.services
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer0
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer0
    property bool iconColorOverridden: false
    property bool vertical: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    readonly property real maxWidth: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "maxWidth")
    readonly property bool showIcon: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "showIcon")
    readonly property bool colorizeIcons: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "colorizeIcons")
    readonly property bool compactMode: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "compactMode")
    readonly property bool hideWhenEmpty: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "hideWhenEmpty")
    readonly property bool useFixedWidth: BarWidgetDefaults.option("activeWindow", root.widgetEntry, "useFixedWidth")
    readonly property bool barWidgetVisible: !root.hideWhenEmpty || root.activeTitle !== ""

    readonly property string outputName: root.QsWindow.window?.screen?.name ?? ""
    readonly property var workspace: CompositorDriver.activeWorkspaceForOutput(root.outputName)
    readonly property var focusedWindow: CompositorDriver.focusedWindow
    readonly property bool focusingThisMonitor: root.focusedWindow !== null && Number(root.focusedWindow.workspaceId) === Number(root.workspace?.id)
    readonly property var primaryWindow: root.focusingThisMonitor ? root.focusedWindow : (CompositorDriver.windowsForWorkspace(root.workspace?.id ?? -1)[0] ?? null)

    readonly property string activeAppClass: root.primaryWindow?.appId ?? ""
    readonly property string activeTitle: root.primaryWindow?.title ?? ""
    readonly property string activeIcon: root.primaryWindow?.iconPath ?? ""
    readonly property string workspaceFallbackTitle: `${Translation.tr("Workspace")} ${root.workspace?.idx ?? 1}`

    readonly property color subtextColor: root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.7) : Appearance.colors.colSubtext

    readonly property bool hasRightAction: String(BarWidgetDefaults.option("activeWindow", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    visible: root.barWidgetVisible
    implicitWidth: !root.barWidgetVisible ? 0 : root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : (root.useFixedWidth ? root.maxWidth : Math.min(rowWrap.implicitWidth + 12, root.maxWidth))
    implicitHeight: !root.barWidgetVisible ? 0 : root.vertical ? 22 : PersonalizationConfig.resolvedBarHeight(root.barAxes)

    MouseArea {
        anchors.fill: parent
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        enabled: BarWidgetDefaults.option("activeWindow", root.widgetEntry, BarWidgetActions.axisForButton(Qt.LeftButton)) !== "none" || BarWidgetDefaults.option("activeWindow", root.widgetEntry, BarWidgetActions.axisForButton(Qt.MiddleButton)) !== "none" || root.hasRightAction
        onClicked: mouse => {
            mouse.accepted = BarWidgetActions.dispatchMouse("activeWindow", root.widgetEntry, mouse.button);
        }
    }

    // Vertical
    Item {
        id: iconItem

        visible: root.vertical
        anchors.centerIn: parent
        implicitWidth: 22
        implicitHeight: 22

        IconImage {
            id: vertAppIcon
            anchors.centerIn: parent
            source: root.activeIcon
            implicitSize: 18
            visible: root.activeIcon !== "" && !root.colorizeIcons
        }

        Colorizer {
            anchors.centerIn: parent
            implicitWidth: 18
            implicitHeight: 18
            source: vertAppIcon
            sourceVisible: false
            colorization: 1.0
            colorizationColor: root.iconColorOverridden ? root.iconColor : root.contentColor
            visible: root.activeIcon !== "" && root.colorizeIcons
        }

        HoverHandler {
            id: vertHover
        }

        PopupToolTip {
            text: root.activeTitle !== "" ? root.activeTitle : root.workspaceFallbackTitle
            extraVisibleCondition: root.vertical && vertHover.hovered
        }
    }

    // Horizontal (end4: app class on top, window title below, with optional icon & compact single-line mode)
    RowLayout {
        id: rowWrap

        visible: !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 6
        anchors.rightMargin: 4
        spacing: 6

        Item {
            Layout.alignment: Qt.AlignVCenter
            visible: root.showIcon && root.activeIcon !== ""
            implicitWidth: Math.round(16 * BarScale.iconFor(root.widgetBar, root.widgetEntry))
            implicitHeight: implicitWidth

            IconImage {
                id: horizAppIcon
                anchors.fill: parent
                source: root.activeIcon
                implicitSize: parent.implicitWidth
                visible: !root.colorizeIcons
            }

            Colorizer {
                anchors.fill: parent
                source: horizAppIcon
                sourceVisible: false
                colorization: 1.0
                colorizationColor: root.iconColorOverridden ? root.iconColor : root.contentColor
                visible: root.colorizeIcons
            }
        }

        ColumnLayout {
            id: colLayout

            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: -4

            StyledText {
                visible: !root.compactMode
                Layout.fillWidth: true
                font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                color: root.subtextColor
                elide: Text.ElideRight
                text: root.activeAppClass !== "" ? root.activeAppClass : Translation.tr("Desktop")
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                color: root.contentColor
                elide: Text.ElideRight
                text: root.activeTitle !== "" ? root.activeTitle : root.workspaceFallbackTitle
            }
        }
    }
}
