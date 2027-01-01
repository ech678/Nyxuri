pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import "../components"
import "NexusNavMath.js" as NexusNavMath

// Master navigation pane (Caelestia Nexus NavPane on M3Tokens):
// - Pure borderless pill search bar on top with live SpotlightCatalog filtering
//   and keyboard navigation (Up/Down/Enter/Escape)
// - Purely geometric grouped clusters driven directly by manifest `group` keys
//   (extra gap + connected 28dp outer rounding; zero category header noise)
// Presentation-only: never imports backend singletons or services.
ColumnLayout {
    id: root

    property int currentIndex: 0
    property bool showActiveIndicator: true
    property var routes: []
    property var searchEntries: []

    property int _searchSelectedIndex: 0
    property int _keyboardNavIndex: -1
    property int _hoverPrewarmIndex: -1
    property string _debouncedQuery: ""
    property bool _searchPending: false

    readonly property bool searchActive: searchBar.text.trim().length > 0
    readonly property string searchQuery: root._debouncedQuery

    signal routeActivated(int index)
    signal routePrewarmRequested(int index)
    signal searchEntryActivated(var entry)

    Timer {
        id: searchDebounceTimer
        interval: 80
        repeat: false
        onTriggered: {
            root._searchPending = false;
            root._debouncedQuery = searchBar.text.trim().toLowerCase();
        }
    }

    Timer {
        id: hoverPrewarmTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (root._hoverPrewarmIndex >= 0 && root._hoverPrewarmIndex < root.routes.length)
                root.routePrewarmRequested(root._hoverPrewarmIndex);
        }
    }

    Component.onDestruction: {
        searchDebounceTimer.stop();
        hoverPrewarmTimer.stop();
    }

    Connections {
        target: searchBar
        function onTextChanged() {
            const raw = searchBar.text.trim().toLowerCase();
            if (raw.length === 0) {
                searchDebounceTimer.stop();
                root._searchPending = false;
                root._debouncedQuery = "";
            } else {
                root._searchPending = true;
                searchDebounceTimer.restart();
            }
        }
    }

    readonly property var navModel: NexusNavMath.buildNavModel(root.routes, root.showActiveIndicator ? root.currentIndex : -1)

    readonly property var filteredSearchResults: {
        const q = root.searchQuery;
        if (q.length === 0)
            return [];
        const source = Array.isArray(root.searchEntries) ? root.searchEntries : [];
        const scored = [];
        for (let i = 0; i < source.length; ++i) {
            const entry = source[i];
            if (!entry)
                continue;
            const title = String(entry.title || "").toLowerCase();
            const sourceTitle = String(entry.sourceTitle || "").toLowerCase();
            const desc = String(entry.description || "").toLowerCase();
            const crumb = String(entry.breadcrumb || "").toLowerCase();
            const aliases = Array.isArray(entry.aliases) ? entry.aliases.map(a => String(a || "").toLowerCase()) : [];

            let score = 0;
            if (title === q || sourceTitle === q)
                score = 100;
            else if (title.indexOf(q) === 0 || sourceTitle.indexOf(q) === 0)
                score = 80;
            else if (title.indexOf(q) >= 0 || sourceTitle.indexOf(q) >= 0)
                score = 60;
            else if (aliases.some(a => a === q))
                score = 55;
            else if (aliases.some(a => a.indexOf(q) >= 0))
                score = 40;
            else if (desc.indexOf(q) >= 0)
                score = 30;
            else if (crumb.indexOf(q) >= 0)
                score = 20;

            if (score > 0) {
                if (!entry.anchor)
                    score += 5;
                scored.push({
                    entry: entry,
                    score: score
                });
            }
        }
        scored.sort((a, b) => {
            if (b.score !== a.score)
                return b.score - a.score;
            return String(a.entry.title || "").localeCompare(String(b.entry.title || ""));
        });
        return scored.slice(0, 30).map(item => item.entry);
    }

    onSearchQueryChanged: {
        root._searchSelectedIndex = 0;
        navList.contentY = navList.originY - navList.topMargin;
    }

    function focusSearch(): void {
        searchBar.focusInput();
    }

    function clearSearch(): void {
        searchBar.clear();
        root._searchSelectedIndex = 0;
    }

    function handleMoveHighlight(delta): void {
        if (root.searchActive) {
            const count = root.filteredSearchResults.length;
            if (count === 0)
                return;
            root._searchSelectedIndex = (root._searchSelectedIndex + delta + count) % count;
            Qt.callLater(() => root.ensureSearchRowVisible(root._searchSelectedIndex));
            return;
        }
        const count = root.routes.length;
        if (count === 0)
            return;
        const base = root._keyboardNavIndex >= 0 ? root._keyboardNavIndex : root.currentIndex;
        root._keyboardNavIndex = (base + delta + count) % count;
        const row = navRepeater.itemAt(root._keyboardNavIndex);
        if (row)
            root.ensureRowVisible(row);
    }

    function handleAcceptResult(): void {
        if (root.searchActive) {
            const item = root.filteredSearchResults[root._searchSelectedIndex];
            if (item)
                root.searchEntryActivated(item);
            return;
        }
        if (root._keyboardNavIndex >= 0 && root._keyboardNavIndex < root.routes.length) {
            root.routeActivated(root._keyboardNavIndex);
            root._keyboardNavIndex = -1;
        }
    }

    function _isDescendantOf(item, ancestor): bool {
        let curr = item ? item.parent : null;
        while (curr) {
            if (curr === ancestor)
                return true;
            curr = curr.parent;
        }
        return false;
    }

    function ensureRowVisible(row): void {
        if (!row || !navList.contentItem || row.height <= 0 || navList.height <= 0)
            return;
        if (!root._isDescendantOf(row, navList.contentItem))
            return;
        const top = row.mapToItem(navList.contentItem, 0, 0).y;
        const bottom = top + row.height;
        const minY = navList.originY - navList.topMargin;
        const maxY = Math.max(minY, navList.originY + navList.contentHeight - navList.height + navList.bottomMargin);
        if (top < navList.contentY + navList.topMargin)
            navList.contentY = Math.max(minY, Math.min(maxY, top - navList.topMargin));
        else if (bottom > navList.contentY + navList.height - navList.bottomMargin)
            navList.contentY = Math.max(minY, Math.min(maxY, bottom - navList.height + navList.bottomMargin));
    }

    function ensureSearchRowVisible(index): void {
        const row = searchRepeater.itemAt(index);
        if (row)
            root.ensureRowVisible(row);
    }

    spacing: 0

    NexusSearchBar {
        id: searchBar

        Layout.fillWidth: true
        placeholderText: I18n.tr("Search settings")
        onMoveHighlight: delta => root.handleMoveHighlight(delta)
        onAcceptResult: root.handleAcceptResult()
        onEscapePressed: {
            if (root.searchActive)
                root.clearSearch();
            else
                root._keyboardNavIndex = -1;
        }
    }

    VerticalFadeFlickable {
        id: navList

        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: root.searchActive ? searchColumn.implicitHeight : navColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        topMargin: M3Tokens.padding.large
        bottomMargin: M3Tokens.padding.large

        ColumnLayout {
            id: navColumn

            visible: !root.searchActive
            width: navList.width
            spacing: M3Tokens.dp(2)

            Repeater {
                id: navRepeater

                model: root.routes

                NexusNavRow {
                    id: navRow

                    required property int index
                    required property var modelData

                    readonly property var rowMeta: navRow.index >= 0 && navRow.index < root.navModel.length ? root.navModel[navRow.index] : null
                    readonly property int routeIndex: navRow.rowMeta ? navRow.rowMeta.routeIndex : navRow.index

                    Layout.fillWidth: true
                    Layout.topMargin: navRow.index !== 0 && navRow.rowMeta && navRow.rowMeta.groupStart === true ? M3Tokens.spacing.medium : 0
                    active: root.showActiveIndicator && root.currentIndex === navRow.routeIndex
                    highlighted: root._keyboardNavIndex === navRow.routeIndex
                    title: navRow.modelData.title
                    description: navRow.modelData.description
                    icon: navRow.modelData.icon
                    first: navRow.rowMeta ? navRow.rowMeta.first === true : navRow.index === 0
                    last: navRow.rowMeta ? navRow.rowMeta.last === true : navRow.index === root.routes.length - 1
                    onHoverEntered: {
                        root._hoverPrewarmIndex = navRow.routeIndex;
                        hoverPrewarmTimer.restart();
                    }
                    onActivated: {
                        hoverPrewarmTimer.stop();
                        root._keyboardNavIndex = -1;
                        root.routeActivated(navRow.routeIndex);
                    }
                    onActiveChanged: {
                        if (active)
                            root.ensureRowVisible(navRow);
                    }
                }
            }
        }

        ColumnLayout {
            id: searchColumn

            visible: root.searchActive
            width: navList.width
            spacing: M3Tokens.dp(2)

            Repeater {
                id: searchRepeater

                model: root.searchActive ? root.filteredSearchResults : []

                NexusNavRow {
                    required property int index
                    required property var modelData

                    Layout.fillWidth: true
                    active: false
                    highlighted: root._searchSelectedIndex === index
                    title: modelData.title || ""
                    description: modelData.anchor ? (modelData.breadcrumb || "") : (modelData.description || modelData.breadcrumb || "")
                    icon: modelData.icon || "settings"
                    first: index === 0
                    last: index === root.filteredSearchResults.length - 1
                    onActivated: {
                        root._searchSelectedIndex = index;
                        root.searchEntryActivated(modelData);
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.extraLargeIncreased
                spacing: M3Tokens.spacing.small
                visible: root.searchActive && !root._searchPending && root.filteredSearchResults.length === 0

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "search_off"
                    iconSize: M3Tokens.size.iconL
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("No matching settings")
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    elide: Text.ElideRight
                }
            }
        }
    }
}
