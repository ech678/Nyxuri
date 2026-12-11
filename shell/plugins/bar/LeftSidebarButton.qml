import QtQuick
import Quickshell
import qs.commons
import qs.services
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults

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

    readonly property bool toggled: WidgetState.dashboardSidebarOpen
    readonly property bool circularWhenCompact: true
    readonly property string configuredIcon: String(BarWidgetDefaults.option("leftSidebarButton", root.widgetEntry, "iconName") || "")
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("leftSidebarButton", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    implicitWidth: Math.ceil(iconSymbol.implicitWidth)
    implicitHeight: Math.ceil(iconSymbol.implicitHeight)

    TapHandler {
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (_eventPoint, button) => {
            if (BarWidgetActions.dispatchMouse("leftSidebarButton", root.widgetEntry, button))
                return;
            if (button === Qt.LeftButton) {
                const screenName = root.QsWindow.window?.screen?.name ?? "";
                if (!ActionGateway.requestSidebarToggleOnScreen("dashboard", screenName))
                    ActionGateway.requestSidebarToggle("dashboard");
            }
        }
    }

    MaterialSymbol {
        id: iconSymbol
        anchors.centerIn: parent
        text: root.configuredIcon !== "" ? root.configuredIcon : "space_dashboard"
        iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        fill: root.toggled ? 1 : 0
        color: root.toggled && !root.iconColorOverridden ? Appearance.colors.colPrimary : (root.iconColorOverridden ? root.iconColor : root.contentColor)
    }
}
