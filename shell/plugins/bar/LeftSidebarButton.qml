import QtQuick
import Quickshell
import qs.services
import qs.commons
import qs.ui
import "BarStyle.js" as BarStyle

RippleButton {
    id: root
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)
    property real buttonPadding: 5

    implicitWidth: 32
    implicitHeight: 32

    buttonRadius: Appearance.rounding.full
    colBackground: isMaterial ? M3Palette.primaryContainer : "transparent"
    colBackgroundHover: isMaterial ? M3Palette.primaryContainerHover : Appearance.colors.colLayer1Hover
    colRipple: isMaterial ? M3Palette.primaryContainerActive : Appearance.colors.colLayer1Active
    colBackgroundToggled: isMaterial ? M3Palette.secondaryContainer : Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: isMaterial ? M3Palette.secondaryContainerHover : Appearance.colors.colSecondaryContainerHover
    colRippleToggled: isMaterial ? M3Palette.secondaryContainerActive : Appearance.colors.colSecondaryContainerActive
    toggled: WidgetState.dashboardSidebarOpen

    onPressed: ActionGateway.requestSidebarToggle("dashboard")

    MaterialSymbol {
        anchors.centerIn: parent
        text: "space_dashboard"
        iconSize: (root.vertical ? 24 : 22) * BarScale.iconFor(root.widgetBar)
        fill: root.toggled ? 1 : 0
        color: !root.isMaterial
            ? Appearance.colors.colPrimary
            : root.toggled
                ? M3Palette.pillInk("sidebarToggle")
                : M3Palette.pillInk("leftSidebarButton")
    }
}
