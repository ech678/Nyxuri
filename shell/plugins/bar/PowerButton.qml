import QtQuick
import qs.commons
import qs.services
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure power button widget. Standard "icon" style sets circularWhenCompact
// so BarCapsule paints a strict 1:1 circular pill; "cookie" style preserves
// end4's scalloped primary MaterialShapeCanvas badge.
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

    readonly property string powerStyle: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "style") || "icon")
    readonly property string configuredIcon: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "iconName") || "power_settings_new")
    readonly property bool isCookie: root.powerStyle === "cookie"
    readonly property bool circularWhenCompact: !root.isCookie
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    implicitWidth: root.isCookie ? Math.max(24, Math.round(Appearance.sizes.barPowerButtonSize * BarScale.iconFor(root.widgetBar, root.widgetEntry))) : Math.ceil(plainSymbol.implicitWidth)
    implicitHeight: root.isCookie ? implicitWidth : Math.ceil(plainSymbol.implicitHeight)

    TapHandler {
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (_eventPoint, button) => {
            if (!BarWidgetActions.dispatchMouse("powerButton", root.widgetEntry, button) && button === Qt.LeftButton)
                ActionGateway.requestSessionToggle();
        }
    }

    MaterialSymbol {
        id: plainSymbol
        visible: !root.isCookie
        anchors.centerIn: parent
        text: root.configuredIcon
        iconSize: 17 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        color: root.iconColorOverridden ? root.iconColor : root.contentColor
    }

    Item {
        visible: root.isCookie
        anchors.fill: parent

        MaterialShapeCanvas {
            anchors.fill: parent
            shape: MaterialShapeCanvas.Shape.Cookie12Sided
            color: Appearance.colors.colPrimary
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.configuredIcon
            iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
            color: Appearance.colors.colOnPrimary
        }
    }
}
