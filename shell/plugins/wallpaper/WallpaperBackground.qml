pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import "components"

Item {
    OverviewWallpaper {}
    DesktopWallpaper {}
    WallpaperColorPicker {
        id: bannerColorPicker
        requiresParentWindow: false
    }

    Component.onCompleted: {
        ActionGateway.registerHost("wallpaperHost", WallpaperService, "shell.wallpaper");
        ActionGateway.registerHost("sceneHost", WallpaperSceneService, "shell.wallpaper");
        ActionGateway.registerIntentHandler("wallpaper", action => WallpaperService.runCatalogAction(String(action.method || "")), "shell.wallpaper");
        WallpaperService.registerColorPicker(bannerColorPicker);
    }
    Component.onDestruction: {
        ActionGateway.unregisterIntentHandler("wallpaper", "shell.wallpaper");
        ActionGateway.unregisterHost("wallpaperHost", WallpaperService, "shell.wallpaper");
        ActionGateway.unregisterHost("sceneHost", WallpaperSceneService, "shell.wallpaper");
        WallpaperService.unregisterColorPicker(bannerColorPicker);
    }
}
