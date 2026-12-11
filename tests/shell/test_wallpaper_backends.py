import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class AwwwBackendContracts(unittest.TestCase):
    def test_backend_service(self):
        source = read("plugins/wallpaper/AwwwBackendService.qml")
        for token in (
            "NYXURI_AWWW_CMD", "NYXURI_AWWW_DAEMON_CMD", "awww-daemon", "\"img\"",
            "\"--outputs\"", "reportRenderer", "rendererState", "Component.onDestruction",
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


class DynamicAnimationContracts(unittest.TestCase):
    def test_animation_tick_probe(self):
        service = read("plugins/wallpaper/DynamicWallpaperService.qml")
        self.assertIn("function reportAnimationFrame(", service)
        self.assertIn("animationTicks: root._animationTicks", service)
        desktop = read("plugins/wallpaper/DesktopWallpaper.qml")
        self.assertIn("reportAnimationFrame(root.screenKey, currentFrame)", desktop)


if __name__ == "__main__":
    unittest.main()
