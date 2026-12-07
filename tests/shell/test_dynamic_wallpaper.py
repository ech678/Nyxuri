import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class DynamicWallpaperContracts(unittest.TestCase):
    def test_source_kinds_and_extensions(self):
        source = read("commons/WallpaperSource.js")
        self.assertIn('return "video"', source)
        self.assertIn("function isVideo(", source)
        self.assertIn('["image","video","solid","palette"]', source)
        service = read("plugins/wallpaper/WallpaperService.qml")
        for extension in ("mp4", "webm", "mkv", "mov", "avi", "m4v"):
            self.assertIn('"' + extension + '"', service)

    def test_backend_service_detection_and_fallback(self):
        source = read("plugins/wallpaper/DynamicWallpaperService.qml")
        for token in (
            "NYXURI_MPVPAPER_CMD",
            "mpvpaper",
            "which",
            "ffmpeg",
            "-frames:v",
            "nativeSourceForScreen",
            "fallbackPathForScreen",
            "videoActiveForScreen",
            "_resolveBackend",
            "Component.onDestruction",
        ):
            self.assertIn(token, source, "DynamicWallpaperService missing " + token)
        qmldir = read("plugins/wallpaper/qmldir")
        self.assertIn("singleton DynamicWallpaperService 1.0 DynamicWallpaperService.qml", qmldir)

    def test_desktop_surface_consumes_backend(self):
        desktop = read("plugins/wallpaper/DesktopWallpaper.qml")
        for token in (
            "DynamicWallpaperService.stateForScreen",
            "DynamicWallpaperService.fallbackPathForScreen",
            "DynamicWallpaperService.nativeSourceForScreen",
            "visible: !root.dynamicVideo",
            'sourcePath: root.dynamicVideo ? "" :',
        ):
            self.assertIn(token, desktop, "DesktopWallpaper missing " + token)

    def test_overview_surface_guards_video(self):
        overview = read("plugins/wallpaper/OverviewWallpaper.qml")
        self.assertIn("DynamicWallpaperService.videoSourceForScreen", overview)
        self.assertIn('sourcePath: root.dynamicVideo ? "" : root.targetSource', overview)

    def test_config_axes(self):
        config = read("services/PersonalizationConfig.qml")
        for token in (
            "property bool dynamicWallpaperEnabled",
            'property string dynamicWallpaperBackend: "auto"',
            "function setDynamicWallpaperEnabled",
            "function setDynamicWallpaperBackend",
            '"enabled": root.dynamicWallpaperEnabled',
            'root.dynamicWallpaperBackend = root.normalizedDynamicWallpaperBackend',
        ):
            self.assertIn(token, config, "config axes missing " + token)

    def test_ipc_and_settings_surface(self):
        shell = read("shell.qml")
        for function in ("function dynamicStatus(", "function dynamicSetEnabled(", "function dynamicSetBackend(", "function dynamicRefresh("):
            self.assertIn(function, shell)
        page = read("plugins/wallpaper/WallpaperPage.qml")
        self.assertIn('I18n.tr("Dynamic wallpaper")', page)
        self.assertIn("dynamicWallpaperEnabled", page)
        self.assertIn("DynamicWallpaperService.backendLabel", page)


if __name__ == "__main__":
    unittest.main()
