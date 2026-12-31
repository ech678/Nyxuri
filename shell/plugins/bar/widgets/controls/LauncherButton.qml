import QtQuick
import qs.commons
import qs.services
import qs.ui
import "../../common"
import "../../host"
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure launcher trigger button. BarCapsule owns circular 1:1 chrome & hover.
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

    readonly property string iconName: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "iconName") || "search")
    readonly property bool usePrimaryColor: BarWidgetDefaults.option("launcherButton", root.widgetEntry, "usePrimaryColor") === true
    readonly property bool circularWhenCompact: true
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    implicitWidth: Math.ceil(iconSymbol.implicitWidth)
    implicitHeight: Math.ceil(iconSymbol.implicitHeight)

    TapHandler {
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (_eventPoint, button) => {
            if (!BarWidgetActions.dispatchMouse("launcherButton", root.widgetEntry, button) && button === Qt.LeftButton)
                ActionGateway.requestLauncherToggle();
        }
    }

    MaterialSymbol {
        id: iconSymbol
        anchors.centerIn: parent
        text: root.iconName
        iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        color: root.iconColorOverridden ? root.iconColor : (root.usePrimaryColor && !root.contentColorOverridden ? Appearance.colors.colPrimary : root.contentColor)
    }
}
