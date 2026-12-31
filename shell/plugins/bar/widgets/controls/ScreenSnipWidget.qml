import QtQuick
import qs.commons.i18n
import qs.services
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "screenSnip"
    defaultDisplayMode: "alwaysHide"
    icon: "screenshot_region"
    text: I18n.tr("Screenshot")
    tooltipText: I18n.tr("Take screenshot")
    onActivated: GlobalActions.runById("screenshot", "")
}
