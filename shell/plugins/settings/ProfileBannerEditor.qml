import QtQuick
import Quickshell
import qs.commons
import qs.services
import "../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons.i18n

Item {
    id: root
    property var parentModal: null
    property bool _filePickerRequested: false
    property string _pendingFilePath: ""
    readonly property string previewSource: ""
    readonly property string source: PersonalizationConfig.bannerSource || (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "")

    function chooseFile() {
        const parentFolder = root.source.substring(0, root.source.lastIndexOf("/"));
        root._pendingFilePath = WallpaperSource.isImage(root.source) ? parentFolder : PersonalizationConfig.wallpaperFolder;
        root._filePickerRequested = true;
        if (filePickerLoader.item) {
            const target = root._pendingFilePath;
            root._pendingFilePath = "";
            filePickerLoader.item.openAt(target);
        }
    }
    function chooseColor() {
        if (ActionGateway.wallpaperHost)
            ActionGateway.wallpaperHost.openColorPicker("banner", "", root.parentModal);
    }
    function clear() {
        PersonalizationConfig.setBannerSource("");
    }
    function close() {
        root._pendingFilePath = "";
        if (filePickerLoader.item)
            filePickerLoader.item.dismiss();
        root._filePickerRequested = false;
        if (ActionGateway.wallpaperHost)
            ActionGateway.wallpaperHost.closeColorPicker();
    }
    LazyLoader {
        id: filePickerLoader
        active: root._filePickerRequested
        onItemChanged: {
            if (item && root._filePickerRequested) {
                const target = root._pendingFilePath;
                root._pendingFilePath = "";
                item.openAt(target);
            }
        }
        FilePickerWindow {
            parentModal: root.parentModal
            parentWindow: root.parentModal
            requiresParentWindow: true
            selectionMode: FilePickerWindow.Files
            dialogTitle: I18n.tr("Choose banner image", "AccountProfileHeader")
            description: ""
            selectionPrompt: dialogTitle
            onAccepted: (path, isDirectory) => {
                if (!isDirectory)
                    PersonalizationConfig.setBannerSource(path);
                Qt.callLater(() => {
                    root._filePickerRequested = false;
                });
            }
            onRejected: Qt.callLater(() => {
                root._filePickerRequested = false;
            })
            onVisibleChanged: {
                if (!visible)
                    Qt.callLater(() => {
                        root._filePickerRequested = false;
                    });
            }
        }
    }
}
