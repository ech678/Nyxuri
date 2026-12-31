import QtQuick
import qs.commons.i18n
import qs.services

import qs.services.theme
import ".."
AtomicBarPillWidget {
    id: root
    widgetId: "nightLight"
    icon: DisplayColor.preferences.nightEnabled ? "bedtime" : "wb_sunny"
    text: DisplayColor.preferences.nightEnabled ? `${Math.round(DisplayColor.preferences.nightTemperature ?? 4000)}K` : ""
    tooltipText: DisplayColor.preferences.nightEnabled ? I18n.tr("Night light enabled") : I18n.tr("Night light disabled")
    activeTint: DisplayColor.preferences.nightEnabled
    onActivated: DisplayColor.setPreference("nightEnabled", !DisplayColor.preferences.nightEnabled)
}
