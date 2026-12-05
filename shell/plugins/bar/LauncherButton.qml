// Fork & Trim: end4-pC modules/ii/bar/LauncherButton.qml
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Trimmed for Nyxuri: the upstream press toggled GlobalStates.overviewOpen
// (a Hyprland-era fact this tree never writes). The button now asks the
// ActionGateway to toggle the launcher unit, so a disabled launcher fails
// visibly instead of toggling a stale global.

import QtQuick
import qs.services
import qs.commons
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "BarStyle.js" as BarStyle

RippleButton {
    id: root
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property color contentColor: Appearance.colors.colOnLayer0
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer0
    property bool iconColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)
    readonly property string iconName: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "iconName") || "search")
    readonly property bool usePrimaryColor: BarWidgetDefaults.option("launcherButton", root.widgetEntry, "usePrimaryColor")

    implicitWidth: 22
    implicitHeight: 22

    buttonRadius: root.widgetEntry?.overrides?.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : Appearance.rounding.full
    colBackground: isMaterial ? Appearance.colors.colPrimaryContainer : "transparent"
    colBackgroundHover: isMaterial ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    colBackgroundToggled: "transparent"
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive

    onPressed: mouse => {
        if (!BarWidgetActions.dispatchMouse("launcherButton", root.widgetEntry, mouse.button))
            ActionGateway.executeIntent({
                "target": "launcher"
            });
    }

    MaterialSymbol {
        anchors.centerIn: parent
        iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        text: root.iconName
        color: root.iconColorOverridden ? root.iconColor : (root.contentColorOverridden ? root.contentColor : (root.usePrimaryColor ? Appearance.colors.colPrimary : root.contentColor))
    }
}
