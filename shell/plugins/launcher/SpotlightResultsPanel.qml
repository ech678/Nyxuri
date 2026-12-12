import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Effects
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "./views"

Item {
    id: root

    required property SpotlightStyle style
    required property string mode
    required property var results
    required property var wallpaperModel
    required property int selectedIndex
    property string searchError: ""
    property string query: ""
    property string appsLayout: UiPreferences.spotlightAppStyle
    property bool controlHeld: false
    property string fileState: "idle"
    property var fileError: null
    property bool expanded: mode !== "web"
    property bool loading: false
    property bool providerAvailable: true
    property var providerError: null
    property bool wallpaperHasMore: false
    property real availableHeight: 100000
    property real contentOpacity: 1
    property real targetWidth: width
    property bool animationsEnabled: true
    property bool fileMenuActive: false

    readonly property var searchCapacities: searchResults.capacities
    readonly property bool searchHorizontalSelection: searchResults.horizontalSelection
    readonly property bool commandList: ["commands", "settings", "actions", "slash"].includes(mode)
    readonly property bool fileMode: mode === "files"
    readonly property int fileHeaderHeight: fileMode && results.length > 0 ? 32 : 0
    readonly property bool appGridActive: mode === "apps" && appsLayout === "grid"
    readonly property int wallpaperColumnCount: wallpaperGrid.columnCount
    readonly property int appGridColumns: appGrid.columns
    readonly property real wallpaperPreviewWidth: wallpaperGrid.previewWidth
    readonly property Item blurRegionItem: panelBlurRegion
    readonly property bool modalActive: fileMenuActive

    readonly property int targetHeight: {
        if (!expanded)
            return 0;
        if (mode === "search")
            return Math.min(availableHeight, searchResults.rowsHeight + style.resultPadding * 2);
        if (loading || !providerAvailable || results.length === 0)
            return Math.min(availableHeight, style.emptyHeight + fileHeaderHeight);
        if (root.appGridActive)
            return Math.min(availableHeight, style.appGridMaxHeight, Math.ceil(results.length / appGrid.columns) * style.appGridCellHeight + style.resultPadding * 2);
        if (mode === "wallpapers")
            return Math.min(style.wallpaperGridHeight, Math.max(0, availableHeight));
        return Math.min(availableHeight, style.resultMaxHeight,
                        results.length * (style.resultRowHeight + style.resultRowSpacing)
                        - style.resultRowSpacing + style.resultPadding * 2 + fileHeaderHeight);
    }

    signal searchActivationRequested(string id)
    signal revealRequested(int index)
    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal modalClosed
    signal wallpaperMoreRequested(int minimumCount)

    height: targetHeight
    opacity: expanded ? 1 : 0
    visible: height > 0.5 || opacity > 0.01

    Behavior on width {
        enabled: root.animationsEnabled
        NumberAnimation {
            duration: root.style.panelDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.style.panelCurve
        }
    }

    Behavior on height {
        enabled: root.animationsEnabled
        NumberAnimation {
            duration: root.style.panelDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.style.panelCurve
        }
    }

    Behavior on opacity {
        enabled: root.animationsEnabled
        NumberAnimation {
            duration: Animations.durations.expressiveDefaultEffects
            easing.type: Appearance.animation.expressiveDefaultEffects.type
            easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
        }
    }

    onModeChanged: {
        contentFade.stop();
        root.contentOpacity = root.animationsEnabled ? 0 : 1;
        if (root.animationsEnabled)
            contentFade.restart();
    }

    function gridColumns() {
        return root.wallpaperColumnCount;
    }

    function navigationStep(direction) {
        if (mode === "search")
            return searchResults.navigationIndex(direction < 0 ? "up" : "down") - selectedIndex;
        return mode === "wallpapers" ? direction * gridColumns()
            : (root.appGridActive ? direction * appGrid.columns : direction);
    }

    function searchNavigationIndex(direction) {
        return searchResults.navigationIndex(direction);
    }

    NumberAnimation {
        id: contentFade
        target: root
        property: "contentOpacity"
        from: 0
        to: 1
        duration: Animations.durations.expressiveDefaultEffects
        easing.type: Appearance.animation.expressiveDefaultEffects.type
        easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
    }

    Item {
        id: panelBlurRegion
        anchors.fill: parent
        anchors.margins: root.style.blurEdgeInset
        property real radius: Math.max(0, root.style.resultRadius - root.style.blurEdgeInset)
    }

    Rectangle {
        id: panelSurface
        anchors.fill: parent
        radius: root.style.resultRadius
        color: root.style.panelColor
        border.width: 1
        border.color: root.style.borderColor
        visible: false
    }

    MultiEffect {
        anchors.fill: panelSurface
        source: panelSurface
        autoPaddingEnabled: true
        shadowEnabled: true
        shadowColor: root.style.shadowColor
        shadowBlur: root.style.shadowBlur
        shadowVerticalOffset: root.style.shadowVerticalOffset
        shadowHorizontalOffset: 0
    }

    // Visual surface with crisp 1px border
    Rectangle {
        anchors.fill: parent
        radius: root.style.resultRadius
        color: "transparent"
        border.width: 1
        border.color: root.style.borderColor
        antialiasing: true
        z: 10
    }

    AppGridView {
        id: appGrid
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: root.style.resultPadding
        anchors.bottomMargin: root.style.resultPadding
        opacity: root.contentOpacity
        readonly property real layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
        width: Math.min(layoutWidth, Math.max(1, Math.floor(layoutWidth / root.style.appGridCellWidth)) * root.style.appGridCellWidth)
        visible: root.appGridActive
        style: root.style
        results: root.appGridActive ? root.results : []
        selectedIndex: root.selectedIndex
        searchActive: root.query.trim().length > 0
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
    }

    SearchResultsView {
        id: searchResults
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        visible: root.mode === "search"
        layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
        style: root.style
        results: root.mode === "search" ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        error: root.searchError
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: id => root.searchActivationRequested(id)
    }

    CaelestiaResultList {
        id: listResults
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        anchors.topMargin: root.fileHeaderHeight + root.style.resultPadding
        opacity: root.contentOpacity
        visible: (root.mode === "apps" || root.fileMode || root.commandList) && !root.appGridActive && root.results.length > 0
        results: visible ? root.results : []
        selectedIndex: root.selectedIndex
        query: root.query
        fileMode: root.fileMode
        commandList: root.commandList
        controlHeld: root.controlHeld
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
        onRevealRequested: index => root.revealRequested(index)
        onMenuOpened: root.fileMenuActive = true
        onMenuClosed: {
            root.fileMenuActive = false;
            root.modalClosed();
        }
    }

    WallpaperGridView {
        id: wallpaperGrid
        anchors.fill: parent
        anchors.margins: root.style.wallpaperPanelPadding
        opacity: root.contentOpacity
        visible: root.mode === "wallpapers" && root.results.length > 0
        activeMode: root.mode === "wallpapers"
        style: root.style
        results: root.results
        wallpaperModel: root.wallpaperModel
        selectedIndex: root.selectedIndex
        hasMore: root.wallpaperHasMore
        onSelectionRequested: index => root.selectionRequested(index)
        onActivationRequested: index => root.activationRequested(index)
        onMoreRequested: minCount => root.wallpaperMoreRequested(minCount)
    }

    StyledText {
        visible: root.fileHeaderHeight > 0
        x: NexusStyle.padding.large
        y: NexusStyle.padding.small
        width: parent.width - NexusStyle.padding.large * 2
        text: root.fileError ? root.fileError.message : (root.fileState === "limited"
            ? I18n.tr("Limited results — refine your search")
            : I18n.tr("Enter — Open · Ctrl+Enter — Show in file manager"))
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodySmall
        color: root.fileError ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
    }

    // Empty / Loading state
    Item {
        anchors.fill: parent
        visible: root.mode !== "search" && (root.loading || !root.providerAvailable || root.results.length === 0)
        opacity: root.contentOpacity

        Column {
            anchors.centerIn: parent
            spacing: NexusStyle.spacing.small

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: root.loading
                visible: root.loading
                Material.accent: Appearance.colors.colPrimary
            }

            MaterialSymbol {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.loading
                text: root.fileMode ? "folder_search" : "search_off"
                iconSize: NexusStyle.icon.large
                color: Appearance.colors.colOnSurfaceVariant
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(520, root.width - NexusStyle.padding.extraLarge)
                text: root.fileMode
                    ? (root.fileError ? root.fileError.message
                        : root.loading ? I18n.tr("Searching…")
                        : root.fileState === "idle" ? I18n.tr("Search files and folders")
                        : root.fileState === "limited" ? I18n.tr("Search stopped before completion — refine your search")
                        : I18n.tr("No matching results"))
                    : (root.loading ? I18n.tr("Reading…")
                        : (!root.providerAvailable ? (root.providerError ? root.providerError.message : I18n.tr("Current provider is unavailable"))
                        : I18n.tr("No matching results")))
                color: Appearance.colors.colOnSurfaceVariant
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }
}
