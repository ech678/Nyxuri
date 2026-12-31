import QtQuick
import qs.commons
import qs.commons.i18n
import qs.services
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "darkMode"
    defaultDisplayMode: "alwaysHide"
    icon: Appearance.m3colors.darkmode ? "light_mode" : "dark_mode"
    text: Appearance.m3colors.darkmode ? I18n.tr("Dark") : I18n.tr("Light")
    tooltipText: Appearance.m3colors.darkmode ? I18n.tr("Use light mode") : I18n.tr("Use dark mode")
    activeTint: Appearance.m3colors.darkmode
    onActivated: ThemeService.toggleThemeMode()
}
