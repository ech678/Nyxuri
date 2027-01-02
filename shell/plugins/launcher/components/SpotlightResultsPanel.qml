pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../views"
import qs.ui.effects
import qs.ui.m3 as M3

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

    readonly property var searchCapacities: searchResultsLoader.item ? searchResultsLoader.item.capacities : ({ apps: 6, wallpapers: 4 })
    readonly property bool searchHorizontalSelection: searchResultsLoader.item ? searchResultsLoader.item.horizontalSelection : false
    readonly property bool commandList: ["commands", "settings", "actions", "slash"].includes(mode)
    readonly property bool fileMode: mode === "files"
    readonly property int fileHeaderHeight: fileMode && results.length > 0 ? 32 : 0
    readonly property bool appGridActive: mode === "apps" && appsLayout === "grid"
    readonly property int _computedAppGridColumns: {
        const layoutWidth = Math.max(0, root.targetWidth - root.style.resultPadding * 2);
        return Math.max(1, Math.min(PersonalizationConfig.spotlightGridColumns, Math.floor(layoutWidth / root.style.appGridCellWidth)));
    }
    readonly property int wallpaperColumnCount: wallpaperGridLoader.item ? wallpaperGridLoader.item.columnCount : root.style.wallpaperColumnsForWidth(Math.max(0, root.width - root.style.wallpaperPanelPadding * 2))
    readonly property int appGridColumns: appGridLoader.item ? appGridLoader.item.columns : root._computedAppGridColumns
    readonly property real wallpaperPreviewWidth: wallpaperGridLoader.item ? wallpaperGridLoader.item.previewWidth : 0
    readonly property Item blurRegionItem: panelBlurRegion
    readonly property bool modalActive: fileMenuActive
    readonly property real resultMaskRadius: M3Tokens.innerRadius(style.resultRadius, style.resultPadding)
    readonly property real wallpaperMaskRadius: M3Tokens.innerRadius(style.resultRadius, style.wallpaperPanelPadding)
    readonly property real resultBottomSpacer: root.resultMaskRadius + M3Tokens.spacing.small

    readonly property int targetHeight: {
        if (!expanded)
            return 0;
        if (mode === "search")
            return Math.min(availableHeight, (searchResultsLoader.item ? searchResultsLoader.item.rowsHeight : 0) + style.resultPadding * 2 + (results.length > 0 ? root.resultBottomSpacer : 0));
        if (loading || !providerAvailable || results.length === 0)
            return Math.min(availableHeight, style.emptyHeight + fileHeaderHeight);
        if (root.appGridActive)
            return Math.min(availableHeight, style.appGridMaxHeight, Math.ceil(results.length / Math.max(1, root.appGridColumns)) * style.appGridCellHeight + style.resultPadding * 2 + root.resultBottomSpacer);
        if (mode === "wallpapers")
            return Math.min(style.wallpaperGridHeight, Math.max(0, availableHeight));
        return Math.min(availableHeight, style.resultMaxHeight, results.length * (style.resultRowHeight + style.resultRowSpacing) - style.resultRowSpacing + style.resultPadding * 2 + fileHeaderHeight + root.resultBottomSpacer);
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
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Behavior on height {
        enabled: root.animationsEnabled
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Behavior on opacity {
        enabled: root.animationsEnabled
        M3.EffectsAnim {
            speed: M3Motion.normal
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
            return searchResultsLoader.item ? (searchResultsLoader.item.navigationIndex(direction < 0 ? "up" : "down") - selectedIndex) : direction;
        return mode === "wallpapers" ? direction * gridColumns() : (root.appGridActive ? direction * root.appGridColumns : direction);
    }

    function searchNavigationIndex(direction) {
        return searchResultsLoader.item ? searchResultsLoader.item.navigationIndex(direction) : selectedIndex;
    }

    M3.EffectsAnim {
        id: contentFade
        speed: M3Motion.normal
        target: root
        property: "contentOpacity"
        from: 0
        to: 1
    }

    Item {
        id: panelBlurRegion
        anchors.fill: parent
        anchors.margins: root.style.blurEdgeInset
        property real radius: Math.max(0, root.style.resultRadius - root.style.blurEdgeInset)
    }

    OuterShadowEffect {
        anchors.fill: parent
        radius: root.style.resultRadius
        blur: root.style.shadowBlur * 32
        offset: Qt.vector2d(0, root.style.shadowVerticalOffset)
        spread: 0
        color: root.style.shadowColor
    }

    // OuterShadowEffect paints only the hollow drop shadow outside the card;
    // keep the filled card surface on top without stacking dark shadow mud.
    Rectangle {
        id: panelSurface
        anchors.fill: parent
        radius: root.style.resultRadius
        color: root.style.panelColor
    }

    Loader {
        id: appGridLoader
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: root.style.resultPadding
        anchors.bottomMargin: root.style.resultPadding
        readonly property real layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
        width: Math.min(layoutWidth, Math.max(1, Math.floor(layoutWidth / root.style.appGridCellWidth)) * root.style.appGridCellWidth)
        active: root.appGridActive
        visible: active
        opacity: root.contentOpacity
        sourceComponent: AppGridView {
            style: root.style
            results: root.appGridActive ? root.results : []
            selectedIndex: root.selectedIndex
            searchActive: root.query.trim().length > 0
            viewportMaskRadius: root.resultMaskRadius
            bottomSpacer: root.resultBottomSpacer
            onSelectionRequested: index => root.selectionRequested(index)
            onActivationRequested: index => root.activationRequested(index)
        }
    }

    Loader {
        id: searchResultsLoader
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        active: root.mode === "search"
        visible: active
        sourceComponent: SearchResultsView {
            layoutWidth: Math.max(0, root.targetWidth - root.style.resultPadding * 2)
            style: root.style
            results: root.mode === "search" ? root.results : []
            selectedIndex: root.selectedIndex
            query: root.query
            error: root.searchError
            viewportMaskRadius: root.resultMaskRadius
            bottomSpacer: root.resultBottomSpacer
            onSelectionRequested: index => root.selectionRequested(index)
            onActivationRequested: id => root.searchActivationRequested(id)
        }
    }

    Loader {
        id: listResultsLoader
        anchors.fill: parent
        anchors.margins: root.style.resultPadding
        anchors.topMargin: root.fileHeaderHeight + root.style.resultPadding
        active: (root.mode === "apps" || root.fileMode || root.commandList) && !root.appGridActive && root.results.length > 0
        visible: active
        opacity: root.contentOpacity
        sourceComponent: CaelestiaResultList {
            results: listResultsLoader.active ? root.results : []
            selectedIndex: root.selectedIndex
            query: root.query
            fileMode: root.fileMode
            commandList: root.commandList
            controlHeld: root.controlHeld
            viewportMaskRadius: root.resultMaskRadius
            bottomSpacer: root.resultBottomSpacer
            onSelectionRequested: index => root.selectionRequested(index)
            onActivationRequested: index => root.activationRequested(index)
            onRevealRequested: index => root.revealRequested(index)
            onMenuOpened: root.fileMenuActive = true
            onMenuClosed: {
                root.fileMenuActive = false;
                root.modalClosed();
            }
        }
    }

    Loader {
        id: wallpaperGridLoader
        anchors.fill: parent
        anchors.margins: root.style.wallpaperPanelPadding
        active: root.mode === "wallpapers" && root.results.length > 0
        visible: active
        opacity: root.contentOpacity
        sourceComponent: WallpaperGridView {
            activeMode: root.mode === "wallpapers"
            style: root.style
            results: root.results
            wallpaperModel: root.wallpaperModel
            selectedIndex: root.selectedIndex
            hasMore: root.wallpaperHasMore
            viewportMaskRadius: root.wallpaperMaskRadius
            bottomSpacer: root.resultBottomSpacer
            onSelectionRequested: index => root.selectionRequested(index)
            onActivationRequested: index => root.activationRequested(index)
            onMoreRequested: minCount => root.wallpaperMoreRequested(minCount)
        }
    }

    M3.Label {
        visible: root.fileHeaderHeight > 0
        x: M3Tokens.padding.large
        y: M3Tokens.padding.small
        width: parent.width - M3Tokens.padding.large * 2
        text: root.fileError ? root.fileError.message : (root.fileState === "limited" ? I18n.tr("Limited results — refine your search") : I18n.tr("Enter — Open · Ctrl+Enter — Show in file manager"))
        textFormat: Text.PlainText
        elide: Text.ElideRight
        role: "bodySmall"
        color: root.fileError ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
    }

    // Empty / Loading state
    Item {
        anchors.fill: parent
        visible: root.mode !== "search" && (root.loading || !root.providerAvailable || root.results.length === 0)
        opacity: root.contentOpacity

        Column {
            anchors.centerIn: parent
            spacing: M3Tokens.spacing.small

            M3.LoadingIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: root.loading
                visible: root.loading
                size: M3Tokens.dp(36)
                accessibleName: I18n.tr("Loading")
            }

            MaterialSymbol {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.loading
                text: root.fileMode ? "folder_search" : "search_off"
                iconSize: M3Tokens.size.iconL
                color: M3Tokens.color.m3onSurfaceVariant
            }

            M3.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(520, root.width - M3Tokens.padding.extraLarge)
                text: root.fileMode ? (root.fileError ? root.fileError.message : root.loading ? I18n.tr("Searching…") : root.fileState === "idle" ? I18n.tr("Search files and folders") : root.fileState === "limited" ? I18n.tr("Search stopped before completion — refine your search") : I18n.tr("No matching results")) : (root.loading ? I18n.tr("Reading…") : (!root.providerAvailable ? (root.providerError ? root.providerError.message : I18n.tr("Current provider is unavailable")) : I18n.tr("No matching results")))
                color: M3Tokens.color.m3onSurfaceVariant
                role: "bodyMedium"
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }
}
