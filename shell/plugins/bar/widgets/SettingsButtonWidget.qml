import QtQuick
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "settingsButton"
    defaultDisplayMode: "alwaysHide"
    icon: "settings"
    text: I18n.tr("Settings")
    tooltipText: I18n.tr("Open settings")
    onActivated: ActionGateway.executeIntent({
        "target": "settings"
    })
}
