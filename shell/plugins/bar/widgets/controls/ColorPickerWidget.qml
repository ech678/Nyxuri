import QtQuick
import qs.commons.i18n
import qs.services
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "colorPicker"
    defaultDisplayMode: "alwaysHide"
    icon: "colorize"
    text: I18n.tr("Color")
    tooltipText: I18n.tr("Pick a color")
    onActivated: GlobalActions.runById("color-picker", "")
}
