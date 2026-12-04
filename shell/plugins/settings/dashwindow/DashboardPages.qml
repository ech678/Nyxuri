pragma Singleton
import QtQuick
import Quickshell
import qs.commons.i18n

QtObject {
    id: root

    readonly property var pages: [
        {
            "id": "home",
            "name": I18n.tr("Home", "DashboardContent"),
            "icon": "home"
        },
        {
            "id": "wallpapers",
            "name": I18n.tr("Wallpapers"),
            "icon": "wallpaper"
        },
        {
            "id": "themes",
            "name": I18n.tr("Themes"),
            "icon": "palette"
        },
        {
            "id": "media",
            "name": I18n.tr("Media"),
            "icon": "play_circle"
        },
        {
            "id": "settings",
            "name": I18n.tr("Settings"),
            "icon": "settings"
        }
    ]

    readonly property var aliases: ({
            "wallpaper": "wallpapers",
            "preset": "themes",
            "account": "settings",
            "general": "settings",
            "theme": "themes",
            "bar.island": "settings",
            "advanced": "settings",
            "shell": "settings"
        })

    function resolve(pageId) {
        const wanted = String(pageId || "");
        return root.aliases[wanted] ?? wanted;
    }

    function indexOf(pageId) {
        const wanted = root.resolve(pageId);
        return root.pages.findIndex(page => page.id === wanted);
    }

    function knowsPage(pageId) {
        if (String(pageId || "") === "")
            return false;
        return root.indexOf(pageId) >= 0;
    }
}
