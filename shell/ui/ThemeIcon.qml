pragma ComponentBehavior: Bound
import QtQuick
import qs.commons

Image {
    id: root

    property url iconSource: ""
    readonly property int themeRevision: Resources.iconThemeRevision
    property bool refreshing: false

    function finishRefresh() {
        refreshing = false;
    }

    source: refreshing ? "" : iconSource
    sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
    asynchronous: true
    // Quickshell's image://icon URL is unchanged when QIcon's theme changes.
    // Reload on the next event loop and bypass the old Qt Quick pixmap cache.
    cache: !iconSource.toString().startsWith("image://icon/")
    onThemeRevisionChanged: {
        if (!iconSource.toString().startsWith("image://icon/"))
            return;
        refreshing = true;
        Qt.callLater(root.finishRefresh);
    }
}
