import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services

AtomicBarPillWidget {
    id: root
    widgetId: "notificationHistory"
    icon: NotificationService.silent ? "notifications_paused" : (NotificationService.unread > 0 ? "notifications_active" : "notifications")
    text: NotificationService.silent ? I18n.tr("DND") : (NotificationService.unread > 0 ? String(NotificationService.unread) : "")
    tooltipText: NotificationService.silent ? I18n.tr("Do Not Disturb active") : `${I18n.tr("Notifications")} (${NotificationService.unread})`
    activeTint: NotificationService.silent || NotificationService.unread > 0
    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
    onMiddleActivated: UiPreferences.toggleDnd()
}
