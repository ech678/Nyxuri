import QtQuick
import qs.services

Item {
    OverviewWallpaper {}
    DesktopWallpaper {}
    WallpaperColorPicker {
        id: bannerColorPicker
        requiresParentWindow: false
    }

    Component.onCompleted: {
        ActionGateway.wallpaperHost = WallpaperService;
        ActionGateway.sceneHost = WallpaperSceneService;
        ActionGateway.registerIntentHandler("wallpaper", action => WallpaperService.runCatalogAction(String(action.method || "")));
        WallpaperService.registerColorPicker(bannerColorPicker);
    }
    Component.onDestruction: {
        ActionGateway.unregisterIntentHandler("wallpaper");
        if (ActionGateway.wallpaperHost === WallpaperService)
            ActionGateway.wallpaperHost = null;
        if (ActionGateway.sceneHost === WallpaperSceneService)
            ActionGateway.sceneHost = null;
        WallpaperService.unregisterColorPicker(bannerColorPicker);
    }
}
