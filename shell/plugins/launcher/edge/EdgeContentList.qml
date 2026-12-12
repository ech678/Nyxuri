pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../views"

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
    readonly property int itemHeight: 57
    readonly property int itemSpacing: NexusStyle.spacing.small
    readonly property int maxShown: 8
    readonly property int visibleCount: Math.min(maxShown, results.length)
    readonly property int listHeight: visibleCount > 0 ? (itemHeight + itemSpacing) * visibleCount - itemSpacing : 0
    readonly property int desiredWidth: showWallpapers
        ? Math.min(maxWidth, Math.max(itemWidth * 1.2, wallpaperList.implicitWidth))
        : Math.min(maxWidth, itemWidth)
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
        NumberAnimation {
            duration: Appearance.animation.expressiveDefaultSpatial.duration
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
        }
    }

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Appearance.animation.expressiveDefaultSpatial.duration
            easing.type: Appearance.animation.expressiveDefaultSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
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
        spacing: NexusStyle.spacing.medium
        padding: NexusStyle.padding.large
        visible: root.results.length === 0

        BusyIndicator {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.loading
            running: visible
            Material.accent: Appearance.colors.colPrimary
        }

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.loading
            text: root.mode === "wallpapers" ? "image" : root.mode === "files" ? "folder_search" : "manage_search"
            iconSize: NexusStyle.icon.large
            color: Appearance.m3colors.m3outline
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            StyledText {
                text: root.loading ? I18n.tr("Searching…") : I18n.tr("No results")
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.titleMedium
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.colors.colOnSurface
            }

            StyledText {
                text: root.mode === "wallpapers"
                    ? I18n.tr("No wallpapers match your query")
                    : I18n.tr("Try typing something else, or press Tab to switch mode")
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3outline
            }
        }
    }
}
