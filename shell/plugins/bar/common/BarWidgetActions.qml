pragma Singleton

import QtQuick
import qs.services

import qs.services.bar
QtObject {
    id: root

    readonly property var ids: BarClickActions.ids

    function label(id) {
        return BarClickActions.label(id);
    }

    function axisForButton(button) {
        return BarClickActions.axisForButton(button);
    }

    function dispatch(action, command, owner) {
        return BarClickActions.dispatch(action, command, owner);
    }

    function dispatchMouse(widgetId, entry, button) {
        return BarClickActions.dispatchMouse(widgetId, entry, button);
    }
}
