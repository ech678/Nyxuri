pragma Singleton

import QtQuick
import qs.services
import qs.commons.i18n
import "BarWidgetDefaults.js" as BarWidgetDefaults

QtObject {
    id: root

    readonly property var ids: ["default", "none", "dashboard", "quicksettings", "launcher", "settings", "overview", "power-menu", "lock", "command"]

    function label(id) {
        switch (id) {
        case "default":
            return I18n.tr("Default action");
        case "none":
            return I18n.tr("None");
        case "dashboard":
            return I18n.tr("Dashboard");
        case "quicksettings":
        case "controlCenter":
            return I18n.tr("Quick settings");
        case "launcher":
            return I18n.tr("Launcher");
        case "settings":
            return I18n.tr("Settings");
        case "overview":
            return I18n.tr("Overview");
        case "power-menu":
            return I18n.tr("Power menu");
        case "lock":
            return I18n.tr("Lock");
        case "command":
            return I18n.tr("Custom command");
        }
        return String(id);
    }

    function axisForButton(button) {
        if (button === Qt.LeftButton)
            return "clickAction";
        if (button === Qt.MiddleButton)
            return "middleClickAction";
        if (button === Qt.RightButton)
            return "rightClickAction";
        return "";
    }

    function option(widgetId, entry, key) {
        if (BarWidgetRegistry.isPluginWidget(widgetId))
            return BarWidgetRegistry.option(widgetId, entry, key);
        return BarWidgetDefaults.option(widgetId, entry, key);
    }

    function dispatch(action, command, owner) {
        switch (action) {
        case undefined:
        case null:
        case "":
        case "default":
            return false;
        case "none":
            return true;
        case "dashboard":
            return ActionGateway.requestSidebarToggle("dashboard");
        case "quicksettings":
        case "controlCenter":
            return ActionGateway.requestSidebarToggle("quicksettings");
        case "launcher":
            ActionGateway.executeIntent({
                "target": "launcher"
            });
            return true;
        case "settings":
            ActionGateway.executeIntent({
                "target": "settings"
            });
            return true;
        case "overview":
            WidgetState.closeAllPopups();
            CompositorDriver.toggleOverview();
            return true;
        case "power-menu":
            ActionGateway.executeIntent({
                "target": "power-menu"
            });
            return true;
        case "lock":
            ActionGateway.executeIntent({
                "target": "lock"
            });
            return true;
        case "command":
            if (Array.isArray(command) && command.length > 0 && command.every(part => typeof part === "string" && part !== ""))
                return ActionGateway.execute(command, owner);
            return false;
        default:
            console.warn("[BarClickActions] unknown click action:", action);
            return false;
        }
    }

    function dispatchMouse(widgetId, entry, button) {
        const axis = root.axisForButton(button);
        if (axis === "")
            return false;
        return root.dispatch(root.option(widgetId, entry, axis), root.option(widgetId, entry, "clickCommand"), "bar-widget:" + widgetId);
    }
}
