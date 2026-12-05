import QtQuick
import qs.commons
import qs.services
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "BarStyle.js" as BarStyle

// Reusable host wrapper for standalone atomic split widgets built on top of
// BarHoverPill (volume, brightness, microphone, network, bluetooth,
// keyboardLayout, notificationHistory, darkMode, keepAwake, nightLight,
// powerProfile, settingsButton).
Item {
    id: root

    required property string widgetId
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool isMaterial: BarStyle.isTinted(root.barAxes)

    property string icon: ""
    property string text: ""
    property string suffix: ""
    property string tooltipText: ""
    property bool activeTint: false
    property bool widgetVisible: true
    property string defaultDisplayMode: "onhover"

    readonly property string configuredDisplayMode: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "displayMode") || root.defaultDisplayMode)
    readonly property string configuredIcon: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "iconName") || "")
    readonly property bool barWidgetVisible: root.widgetVisible

    signal activated
    signal middleActivated
    signal wheeled(int delta)

    visible: root.widgetVisible
    implicitWidth: !root.widgetVisible ? 0 : (root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : Math.max(24, pill.implicitWidth))
    implicitHeight: !root.widgetVisible ? 0 : (root.vertical ? Math.max(24, pill.implicitHeight) : PersonalizationConfig.resolvedBarHeight(root.barAxes))

    BarHoverPill {
        id: pill
        anchors.centerIn: parent
        widgetEntry: root.widgetEntry
        widgetBar: root.widgetBar
        vertical: root.vertical
        displayMode: root.configuredDisplayMode
        icon: root.configuredIcon !== "" ? root.configuredIcon : root.icon
        text: root.text
        suffix: root.suffix
        tooltipText: root.tooltipText
        pillColor: root.isMaterial && root.activeTint ? M3Palette.primaryContainer : "transparent"
        iconColor: root.iconColorOverridden ? root.iconColor : (root.activeTint ? Appearance.colors.colPrimary : root.contentColor)
        textColor: root.contentColor
        onClicked: button => {
            if (BarWidgetActions.dispatchMouse(root.widgetId, root.widgetEntry, button))
                return;
            if (button === Qt.LeftButton)
                root.activated();
            else if (button === Qt.MiddleButton)
                root.middleActivated();
        }
        onWheeled: delta => root.wheeled(delta)
    }
}
