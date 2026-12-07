import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class NotificationGrowthContracts(unittest.TestCase):
    def test_notification_growth_wiring(self):
        notifs = read("plugins/bar/DiNotifs.qml")
        for token in (
            "RailGrowthPopup",
            "NotificationGrowthPopup",
            "notificationGrowthRequested",
            "notificationGrowthShowTimer",
            "notificationGrowthHideTimer",
        ):
            self.assertIn(token, notifs, "DiNotifs missing " + token)
        island = read("plugins/bar/DynamicIsland.qml")
        self.assertIn("property bool notificationGrowthRequested", island)
        self.assertIn('method === "notificationGrowth"', island)
        bar = read("plugins/bar/Bar.qml")
        self.assertIn("function notificationGrowth(", bar)
        content = read("plugins/bar/NotificationGrowthPopup.qml")
        for token in ("NotificationService.dismissPopup", "NotificationService.invokeDefaultAction", "summary", "body"):
            self.assertIn(token, content, "NotificationGrowthPopup missing " + token)


class AwwwBackendContracts(unittest.TestCase):
    def test_backend_service(self):
        source = read("plugins/wallpaper/AwwwBackendService.qml")
        for token in (
            "NYXURI_AWWW_CMD",
            "NYXURI_AWWW_DAEMON_CMD",
            "awww-daemon",
            "\"img\"",
            "\"--outputs\"",
            "reportRenderer",
            "rendererState",
            "Component.onDestruction",
            "Quickshell renderer",
        ):
            self.assertIn(token, source, "AwwwBackendService missing " + token)
        qmldir = read("plugins/wallpaper/qmldir")
        self.assertIn("singleton AwwwBackendService 1.0 AwwwBackendService.qml", qmldir)

    def test_surfaces_and_config(self):
        desktop = read("plugins/wallpaper/DesktopWallpaper.qml")
        self.assertIn("AwwwBackendService.active", desktop)
        self.assertIn("reportRenderer(root.screenKey, externalBackend)", desktop)
        service = read("plugins/wallpaper/WallpaperService.qml")
        self.assertIn("function setExternalBackend(", service)
        self.assertIn("function externalBackendStatus(", service)
        shell = read("shell.qml")
        self.assertIn("function backendStatus(", shell)
        self.assertIn("function setBackend(", shell)
        config = read("services/PersonalizationConfig.qml")
        self.assertIn("function normalizedDesktopWallpaperBackend(", config)
        self.assertIn('candidate === "awww" ? "awww" : "quickshell"', config)
        page = read("plugins/wallpaper/WallpaperPage.qml")
        self.assertIn("desktopBackendOptions", page)
        self.assertIn("AwwwBackendService.stateLabel", page)


class PairingSubpageContracts(unittest.TestCase):
    def test_pairing_page_load_blockers_fixed(self):
        page = read("plugins/settings/BluetoothPairingPage.qml")
        self.assertNotIn("disabled: !rowPress.enabled", page)
        self.assertIn("enabled: rowPress.enabled", page)
        self.assertEqual(page.count("Connections {"), 1)
        self.assertLess(page.find("Item {\n        anchors.fill: parent"), page.find("Connections {"),
                        "Connections must stay wrapped out of the NexusPageBase default property")
        self.assertEqual(page.count("target: BluetoothService"), 1)
        devices = read("plugins/settings/ConnectedDevicesPage.qml")
        self.assertIn("function openSection(section)", devices)
        self.assertIn("root.currentView = \"pairing\"", devices)
        self.assertIn("SettingsPageHost {", devices)
        self.assertIn("subpageLoaded", devices)
        settings = read("plugins/settings/SettingsHost.qml")
        self.assertIn("subpage: item && item.subpageLoaded", settings)


class DynamicAnimationContracts(unittest.TestCase):
    def test_animation_tick_probe(self):
        service = read("plugins/wallpaper/DynamicWallpaperService.qml")
        self.assertIn("function reportAnimationFrame(", service)
        self.assertIn("animationTicks: root._animationTicks", service)
        desktop = read("plugins/wallpaper/DesktopWallpaper.qml")
        self.assertIn("reportAnimationFrame(root.screenKey, currentFrame)", desktop)


class TechnicalLimitGuards(unittest.TestCase):
    def test_noctalia_foreground_limitation_substituted(self):
        for name in ("gtk-3.0.css", "gtk-4.0.css"):
            with open(os.path.join(REPO_ROOT, "plugins", "theme", name), "r", encoding="utf-8") as handle:
                css = handle.read()
            self.assertNotIn("colors.foreground", css, name + " must use on_background (Noctalia engine limitation)")
            self.assertIn("colors.on_background", css)
        with open(os.path.join(REPO_ROOT, "plugins", "noctalia", "README.md"), "r", encoding="utf-8") as handle:
            readme = handle.read()
        self.assertIn("`foreground` token 不可用", readme)
        self.assertIn("on_background", readme)

    def test_quickshell_qs_import_limitation_solved_by_file_urls(self):
        shell = read("shell.qml")
        self.assertIn("source: modelData.entryUrl", shell)
        registry = read("services/PluginRegistry.qml")
        self.assertIn("absolute file://", registry)
        self.assertIn("loader-form.md", registry)

    def test_deferred_technical_decisions_are_documented(self):
        with open(os.path.join(REPO_ROOT, "llms-wiki", "delayed-decisions.md"), "r", encoding="utf-8") as handle:
            delayed = handle.read()
        self.assertIn("多合成器 (Multi-WM) 驱动抽象", delayed)
        self.assertIn("插件服务声明字段", delayed)
        self.assertIn("只声明事实", delayed)


if __name__ == "__main__":
    unittest.main()
