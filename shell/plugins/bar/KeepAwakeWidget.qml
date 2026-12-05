import QtQuick
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "keepAwake"
    icon: IdleService.inhibited ? "coffee" : "coffee_maker"
    text: IdleService.inhibited ? I18n.tr("On") : ""
    tooltipText: IdleService.inhibited ? I18n.tr("Keep awake active") : I18n.tr("Keep awake off")
    activeTint: IdleService.inhibited
    onActivated: IdleService.toggle()
}
