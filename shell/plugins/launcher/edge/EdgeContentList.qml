pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../views"
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/modules/launcher/ContentList.qml
// Exact Caelestia proportions: itemWidth 600, itemHeight 57, spacing 8.
Item {
    id: root

    required property string mode
    required property string query
    required property var results
    required property int selectedIndex
    required property real maxHeight
    required property real maxWidth
    property bool loading: false

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)

    readonly property bool showWallpapers: mode === "wallpapers"
    readonly property int itemWidth: 600
    readonly property int itemHeight: M3Tokens.size.controlM
    readonly property int itemSpacing: M3Tokens.spacing.small
    readonly property int maxShown: 8
    readonly property int visibleCount: Math.min(maxShown, results.length)
    readonly property int listHeight: visibleCount > 0 ? (itemHeight + itemSpacing) * visibleCount - itemSpacing : 0
    readonly property int desiredWidth: showWallpapers ? Math.min(maxWidth, Math.max(itemWidth * 1.2, wallpaperList.implicitWidth)) : Math.min(maxWidth, itemWidth)
    readonly property int desiredHeight: {
        if (showWallpapers)
            return Math.min(maxHeight, results.length > 0 ? wallpaperList.implicitHeight : emptyState.implicitHeight);
        if (results.length === 0)
            return Math.min(maxHeight, emptyState.implicitHeight);
        return Math.min(maxHeight, listHeight);
    }

    implicitWidth: desiredWidth
    implicitHeight: desiredHeight
    clip: true

    Behavior on implicitWidth {
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on implicitHeight {
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    CaelestiaResultList {
        id: resultList
        anchors.fill: parent
        visible: !root.showWallpapers && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        fileMode: root.mode === "files"
        commandList: root.mode === "commands"
        viewportMaskRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLarge, M3Tokens.padding.large)
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
        onRevealRequested: idx => root.revealRequested(idx)
    }

    EdgeWallpaperList {
        id: wallpaperList
        anchors.centerIn: parent
        width: root.width
        visible: root.showWallpapers && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        maxAvailableWidth: root.maxWidth
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
    }

    Row {
        id: emptyState
        anchors.centerIn: parent
        spacing: M3Tokens.spacing.medium
        padding: M3Tokens.padding.large
        visible: root.results.length === 0

        M3.LoadingIndicator {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.loading
            running: visible
            size: M3Tokens.dp(32)
            accessibleName: I18n.tr("Loading")
        }

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.loading
            text: root.mode === "wallpapers" ? "image" : root.mode === "files" ? "folder_search" : "manage_search"
            iconSize: M3Tokens.size.iconL
            color: M3Tokens.color.m3onSurfaceVariant
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            M3.Label {
                text: root.loading ? I18n.tr("Searching…") : I18n.tr("No results")
                role: "titleMedium"
                color: M3Tokens.color.m3onSurface
            }

            M3.Label {
                text: root.mode === "wallpapers" ? I18n.tr("No wallpapers match your query") : I18n.tr("Try typing something else, or press Tab to switch mode")
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
            }
        }
    }
}
