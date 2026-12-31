import QtQuick
import qs.commons.i18n
import qs.services

import qs.services.system
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "keepAwake"
    icon: IdleInhibitorService.isInhibited ? "coffee" : "coffee_maker"
    text: IdleInhibitorService.isInhibited ? I18n.tr("On") : ""
    tooltipText: IdleInhibitorService.isInhibited ? I18n.tr("Keep awake active") : I18n.tr("Keep awake off")
    activeTint: IdleInhibitorService.isInhibited
    onActivated: IdleInhibitorService.toggle()
}
