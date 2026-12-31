import QtQuick
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import "../../host/BarPalette.js" as BarPalette
import ".."

AtomicBarPillWidget {
    id: root
    widgetId: "notificationHistory"
    readonly property string badgeStyle: String(BarWidgetDefaults.option("notificationHistory", root.widgetEntry, "badgeStyle") || "dot")
    readonly property bool hideWhenEmpty: BarWidgetDefaults.option("notificationHistory", root.widgetEntry, "hideWhenEmpty") === true
    readonly property bool hasUnread: NotificationService.unread > 0
    widgetVisible: !root.hideWhenEmpty || root.hasUnread || NotificationService.silent
    icon: NotificationService.silent ? "notifications_paused" : (root.hasUnread ? "notifications_active" : "notifications")
    text: {
        if (root.badgeStyle !== "count")
            return "";
        if (NotificationService.silent)
            return I18n.tr("DND");
        return root.hasUnread ? String(NotificationService.unread) : "";
    }
    tooltipText: NotificationService.silent ? I18n.tr("Do Not Disturb active") : `${I18n.tr("Notifications")} (${NotificationService.unread})`
    activeTint: NotificationService.silent || (root.hasUnread && root.badgeStyle !== "none")

    Rectangle {
        visible: root.badgeStyle === "dot" && root.hasUnread && !NotificationService.silent
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: -1
        anchors.rightMargin: -1
        width: 6
        height: 6
        radius: 3
        color: root.isMaterial ? root.resolvedIconInk : Appearance.colors.colPrimary
        border.width: 1
        border.color: root.isMaterial ? BarPalette.pillContainer("indicators", M3Tokens.color) : Appearance.m3colors.m3surfaceContainer
    }

    onActivated: {
        const screenName = root.QsWindow.window?.screen?.name ?? "";
        if (!ActionGateway.requestSidebarOpenOnScreen("dashboard", "info", screenName))
            ActionGateway.requestSidebarToggle("dashboard");
    }
    onMiddleActivated: UiPreferences.toggleDnd()
}
