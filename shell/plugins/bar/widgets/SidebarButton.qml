import QtQuick
import Quickshell
import qs.commons
import qs.services
import qs.ui
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: false

    readonly property bool rightSide: root.widgetEntry?.widgetId === "rightSidebarButton"
    readonly property string widgetId: root.rightSide ? "rightSidebarButton" : "leftSidebarButton"
    readonly property string defaultIcon: root.rightSide ? "right_panel_open" : "space_dashboard"
    readonly property string sidebarId: root.rightSide ? "quicksettings" : "dashboard"
    readonly property bool toggled: root.rightSide ? WidgetState.quickSettingsOpen : WidgetState.dashboardSidebarOpen
    readonly property bool circularWhenCompact: true
    readonly property string configuredIcon: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "iconName") || "")
    readonly property bool hasRightAction: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    implicitWidth: Math.ceil(iconSymbol.implicitWidth)
    implicitHeight: Math.ceil(iconSymbol.implicitHeight)

    TapHandler {
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (_eventPoint, button) => {
            if (BarWidgetActions.dispatchMouse(root.widgetId, root.widgetEntry, button))
                return;
            if (button === Qt.LeftButton) {
                const screenName = root.QsWindow.window?.screen?.name ?? "";
                if (!ActionGateway.requestSidebarToggleOnScreen(root.sidebarId, screenName))
                    ActionGateway.requestSidebarToggle(root.sidebarId);
            }
        }
    }

    MaterialSymbol {
        id: iconSymbol
        anchors.centerIn: parent
        text: root.configuredIcon !== "" ? root.configuredIcon : root.defaultIcon
        iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        fill: root.toggled ? 1 : 0
        color: root.toggled && !root.iconColorOverridden ? Appearance.colors.colPrimary : (root.iconColorOverridden ? root.iconColor : root.contentColor)
    }
}
