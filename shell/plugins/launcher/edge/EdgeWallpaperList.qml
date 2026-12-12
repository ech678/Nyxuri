pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services

// Fork & Trim from references/caelestia/modules/launcher/WallpaperList.qml
// Centered PathView wallpaper carousel driven by SpotlightWallpaperProvider results.
PathView {
    id: root

    required property var results
    required property int selectedIndex
    required property real maxAvailableWidth

    signal selectionRequested(int index)
    signal activationRequested(int index)

    readonly property int itemWidth: 260 + NexusStyle.padding.medium * 2
    readonly property int numItems: {
        if (maxAvailableWidth <= 0 || results.length === 0)
            return 1;
        const maxItems = Math.max(1, Math.floor(maxAvailableWidth / itemWidth));
        const visible = Math.min(maxItems, 5, results.length);
        if (visible === 2)
            return 1;
        if (visible > 1 && visible % 2 === 0)
            return visible - 1;
        return Math.max(1, visible);
    }

    model: root.results
    currentIndex: Math.max(0, Math.min(root.results.length - 1, root.selectedIndex))
    onCurrentIndexChanged: {
        if (currentIndex >= 0 && currentIndex !== root.selectedIndex)
            root.selectionRequested(currentIndex);
    }

    implicitWidth: Math.min(numItems, Math.max(1, count)) * itemWidth
    implicitHeight: Math.round(260 * 9 / 16) + NexusStyle.padding.large + NexusStyle.padding.medium + 28
    pathItemCount: numItems
    cacheItemCount: 4

    snapMode: PathView.SnapToItem
    preferredHighlightBegin: 0.5
    preferredHighlightEnd: 0.5
    highlightRangeMode: PathView.StrictlyEnforceRange

    delegate: EdgeWallpaperItem {
        required property int index
        required property var modelData
        activeCurrentWallpaper: {
            const wp = ActionGateway.wallpaperHost;
            if (!wp)
                return false;
            const cur = wp.currentWallpaper || (wp.wallpaperForScreen ? wp.wallpaperForScreen("") : "");
            if (wp.normalizedPath)
                return wp.normalizedPath(modelData?.path) === wp.normalizedPath(cur);
            return String(modelData?.path || "").trim() === String(cur || "").trim();
        }
        onClicked: idx => {
            root.selectionRequested(idx);
            root.activationRequested(idx);
        }
    }

    path: Path {
        startY: root.height / 2

        PathAttribute {
            name: "z"
            value: 0
        }
        PathLine {
            x: root.width / 2
            relativeY: 0
        }
        PathAttribute {
            name: "z"
            value: 1
        }
        PathLine {
            x: root.width
            relativeY: 0
        }
    }

    WheelHandler {
        onWheel: event => {
            if (event.angleDelta.y > 0)
                root.decrementCurrentIndex();
            else if (event.angleDelta.y < 0)
                root.incrementCurrentIndex();
        }
    }
}
