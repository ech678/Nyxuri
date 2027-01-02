pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.commons.i18n
import "../../services/input/ClipboardParser.js" as ClipboardParser
import "ClipboardView.js" as ClipboardView
import "ClipboardKeys.js" as ClipboardKeys
import qs.ui.m3 as M3
import "components"
import qs.ui.effects

// M3 Expressive independent clipboard overlay with staggered masonry notes,
// master-detail split, and compact list layouts.
PanelWindow {
    id: root

    visible: false
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "nyxuri-shell-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.windowPhase === "hidden" || root.windowPhase === "closing") ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    signal closedAndHidden

    property string windowPhase: "hidden"
    readonly property real revealProgress: panelReveal.spatialProgress
    property string searchText: ""
    property string activeCategory: "all"
    property bool showClearConfirm: false
    property bool quickPreviewOpen: false
    property int _menuEntryIndex: -1
    property string _menuEntryId: ""
    property bool keyboardNavActive: false
    property bool altHeld: false
    readonly property var _keyConstants: ({
            Key_1: Qt.Key_1,
            Key_9: Qt.Key_9,
            Menu: Qt.Key_Menu,
            Escape: Qt.Key_Escape,
            Backtab: Qt.Key_Backtab,
            Tab: Qt.Key_Tab,
            Down: Qt.Key_Down,
            Up: Qt.Key_Up,
            J: Qt.Key_J,
            N: Qt.Key_N,
            K: Qt.Key_K,
            P: Qt.Key_P,
            Left: Qt.Key_Left,
            Right: Qt.Key_Right,
            Space: Qt.Key_Space,
            Return: Qt.Key_Return,
            Enter: Qt.Key_Enter,
            V: Qt.Key_V,
            C: Qt.Key_C,
            Z: Qt.Key_Z,
            Backslash: Qt.Key_Backslash,
            Delete: Qt.Key_Delete,
            D: Qt.Key_D
        })
    property string actionState: "idle"
    property string actionEntryId: ""
    property bool actionKeepOpen: false
    property bool actionPaste: false
    property string actionError: ""
    property string _pendingPasteAfterCloseId: ""
    property string _pendingPasteShortcut: ""
    property int currentIndex: -1
    property var filteredEntries: []
    property var availableCategories: []
    property bool _pendingViewReset: false

    readonly property string layoutMode: UiPreferences.spotlightClipboardStyle
    readonly property bool notesMode: layoutMode === "notes"
    readonly property bool detailsMode: layoutMode === "details"
    readonly property bool _actionBusy: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied" || root.actionState === "pasting" || root.actionState === "pasted"

    onNotesModeChanged: {
        if (notesMode && activeCategory !== "all") {
            activeCategory = "all";
            _pendingViewReset = true;
            rebuildFiltered();
        }
    }
    readonly property int panelWidth: notesMode ? 880 : (detailsMode ? 880 : 540)
    readonly property int panelMaxHeight: notesMode ? 610 : 590
    readonly property bool available: ClipboardService.canList
    readonly property string selectedEntryId: {
        const idx = root.currentIndex;
        if (idx >= 0 && idx < filteredEntries.length)
            return String(filteredEntries[idx].id || "");
        return "";
    }

    function setSearchText(value: string): void {
        const next = String(value || "");
        if (root.searchText !== next)
            root.searchText = next;
    }

    function indexOfEntryId(id: string): int {
        return ClipboardView.indexOfEntryId(root.filteredEntries, id);
    }

    function menuIndex(): int {
        return ClipboardView.menuIndex(root.filteredEntries, root._menuEntryId);
    }

    function copyTextFromPreview(value): void {
        const text = String(value || "");
        if (!text || ClipboardService.actionRunning)
            return;
        feedbackTimer.stop();
        root.actionState = "copying";
        root.actionEntryId = "text";
        root.actionKeepOpen = true;
        root.actionPaste = false;
        root.actionError = "";
        if (!ClipboardService.restoreText(text)) {
            root.actionState = "error";
            root.actionKeepOpen = false;
            root.actionError = I18n.tr("Copy failed");
            actionErrorTimer.restart();
        }
    }

    function cycleLayout(): void {
        const next = ClipboardView.nextLayout(root.layoutMode);
        root.quickPreviewOpen = false;
        UiPreferences.setSpotlightClipboardStyle(next);
    }

    function openWindow(): void {
        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            focusInput();
            return;
        }
        root.setSearchText("");
        root.activeCategory = "all";
        root.showClearConfirm = false;
        root.quickPreviewOpen = false;
        root._menuEntryIndex = -1;
        root._menuEntryId = "";
        if (entryContextMenu.opened)
            entryContextMenu.close();
        root.altHeld = false;
        root.keyboardNavActive = false;
        root._pendingViewReset = true;
        root._pendingPasteAfterCloseId = "";
        root._pendingPasteShortcut = "";
        root.resetActionState();
        ClipboardService.refresh(ClipboardService.historyLimit);
        rebuildFiltered();
        root.visible = true;
        root.windowPhase = "opening";
        focusInput();
    }

    function requestClose(): void {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return;
        root.windowPhase = "closing";
        root.showClearConfirm = false;
        root.quickPreviewOpen = false;
        root._menuEntryIndex = -1;
        root._menuEntryId = "";
        if (entryContextMenu.opened)
            entryContextMenu.close();
        root.altHeld = false;
        ClipboardService.cancelPendingInspections();
    }

    function toggleWindow(): void {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            openWindow();
        else
            requestClose();
    }

    function focusInput(): void {
        Qt.callLater(() => {
            if (root.visible && root.windowPhase !== "closing")
                headerBar.focusSearch();
        });
    }

    function resetActionState(): void {
        feedbackTimer.stop();
        actionErrorTimer.stop();
        root.actionState = "idle";
        root.actionEntryId = "";
        root.actionKeepOpen = false;
        root.actionPaste = false;
        root.actionError = "";
    }

    function entryCategory(entry): string {
        return ClipboardParser.entryCategory(entry);
    }

    function _allMergedSource(): var {
        const merged = [];
        const pins = ClipboardService.pins || [];
        for (let i = 0; i < pins.length; i++)
            merged.push(ClipboardService._buildPinEntry(pins[i]));

        const history = ClipboardService.entries || [];
        for (let i = 0; i < history.length; i++) {
            const entry = history[i];
            if (entry.pinned === true)
                continue;
            const detail = ClipboardService.detail(String(entry.id || ""));
            merged.push(detail ? Object.assign({}, entry, detail) : entry);
        }
        return merged;
    }

    function rebuildFiltered(): void {
        const needle = root.searchText.trim().toLocaleLowerCase();
        const source = root._allMergedSource();
        const previousId = root.selectedEntryId;

        const counts = ClipboardView.categoryCounts(source, root.entryCategory);
        const effectiveCategory = ClipboardView.resolveEffectiveCategory(root.activeCategory, counts);
        if (effectiveCategory !== root.activeCategory)
            root.activeCategory = effectiveCategory;

        root.availableCategories = ClipboardView.visibleCategories(categoryBar.categoryDefinitions(), counts, effectiveCategory);
        const next = ClipboardView.filterEntries(source, effectiveCategory, needle, root.entryCategory);

        root.filteredEntries = next;
        if (root._menuEntryId !== "" && root.indexOfEntryId(root._menuEntryId) < 0) {
            root._menuEntryId = "";
            root._menuEntryIndex = -1;
            if (entryContextMenu.opened)
                entryContextMenu.close();
        }
        if (next.length === 0) {
            root.setCurrentIndex(-1);
        } else if (root._pendingViewReset) {
            root._pendingViewReset = false;
            if (root.notesMode && masonryLoader.item)
                masonryLoader.item.resetView();
            root.setCurrentIndex(0);
            Qt.callLater(() => {
                if (root.notesMode) {
                    if (masonryLoader.item)
                        masonryLoader.item.resetScroll();
                } else if (entryListLoader.item) {
                    entryListLoader.item.positionViewAtBeginning();
                }
            });
        } else {
            const restored = ClipboardView.findRestoredIndex(next, previousId);
            if (root.notesMode && restored >= 0 && masonryLoader.item)
                masonryLoader.item.ensureIndexAvailable(restored);
            root.setCurrentIndex(restored >= 0 ? restored : 0);
        }
    }

    function setCurrentIndex(idx: int): void {
        const clamped = ClipboardView.clampIndex(root.filteredEntries.length, idx);
        if (root.notesMode && clamped >= 0 && masonryLoader.item)
            masonryLoader.item.ensureIndexAvailable(clamped);
        root.currentIndex = clamped;
        if (!root.notesMode && entryListLoader.item)
            entryListLoader.item.setCurrentIndex(clamped);
    }

    function cycleCategory(delta: int): void {
        const cats = root.availableCategories;
        if (!cats || cats.length <= 1)
            return;
        root.activeCategory = ClipboardView.cycleCategoryValue(cats, root.activeCategory, delta);
        root._pendingViewReset = true;
        rebuildFiltered();
    }

    function activateAt(idx: int, keepOpen: bool, plainText: bool, autoPaste: bool): void {
        if (idx < 0 || idx >= root.filteredEntries.length)
            return;
        const entry = root.filteredEntries[idx];
        const id = String(entry?.id || "");
        if (!id || ClipboardService.actionRunning)
            return;
        if (!ClipboardService.canRestore) {
            root.actionState = "error";
            root.actionEntryId = id;
            root.actionError = I18n.tr("Clipboard restore is unavailable");
            actionErrorTimer.restart();
            return;
        }
        const shouldPaste = (autoPaste === true) && !keepOpen && ClipboardService.canPaste;
        if (shouldPaste)
            root._pendingPasteShortcut = ClipboardService.resolvePasteShortcut();
        else
            root._pendingPasteShortcut = "";
        feedbackTimer.stop();
        root.actionState = shouldPaste ? "pasting" : "copying";
        root.actionEntryId = id;
        root.actionKeepOpen = keepOpen;
        root.actionPaste = shouldPaste;
        root.actionError = "";
        if (!ClipboardService.restore(id, plainText === true)) {
            root.actionState = "error";
            root.actionPaste = false;
            root._pendingPasteShortcut = "";
            root.actionError = I18n.tr("Copy failed");
            actionErrorTimer.restart();
        }
    }

    function pinAt(idx: int): void {
        if (idx < 0 || idx >= root.filteredEntries.length)
            return;
        const entry = root.filteredEntries[idx];
        const id = String(entry?.id || "");
        if (!id)
            return;
        ClipboardService.togglePin(id);
    }

    function deleteAt(idx: int): void {
        if (idx < 0 || idx >= root.filteredEntries.length)
            return;
        const entry = root.filteredEntries[idx];
        const id = String(entry?.id || "");
        if (!id || ClipboardService.actionRunning)
            return;
        ClipboardService.deleteEntry(id);
    }

    function openContextMenu(idx: int, sceneX: real, sceneY: real): void {
        if (idx < 0 || idx >= root.filteredEntries.length)
            return;
        root.setCurrentIndex(idx);
        root._menuEntryIndex = idx;
        root._menuEntryId = String(root.filteredEntries[idx]?.id || "");
        let lx = panelSurface.width / 2 - entryContextMenu.width / 2;
        let ly = panelSurface.height / 2 - 120;
        if (sceneX >= 0 && sceneY >= 0) {
            const pt = panelSurface.mapFromItem(null, sceneX, sceneY);
            lx = pt.x;
            ly = pt.y;
        }
        const maxX = Math.max(8, panelSurface.width - entryContextMenu.width - 8);
        const maxY = Math.max(8, panelSurface.height - entryContextMenu.implicitHeight - 8);
        entryContextMenu.popup(panelSurface, Math.max(8, Math.min(maxX, lx)), Math.max(8, Math.min(maxY, ly)));
    }

    function moveVertical(delta: int): void {
        const count = root.filteredEntries.length;
        if (count === 0)
            return;
        root.keyboardNavActive = true;
        if (root.notesMode) {
            const next = masonryLoader.item ? masonryLoader.item.moveVertical(delta) : -1;
            if (next >= 0)
                root.setCurrentIndex(next);
        } else {
            const cur = root.currentIndex < 0 ? 0 : root.currentIndex;
            root.setCurrentIndex(Math.max(0, Math.min(count - 1, cur + delta)));
        }
    }

    function moveHorizontal(delta: int): void {
        if (!root.notesMode || root.filteredEntries.length === 0)
            return;
        root.keyboardNavActive = true;
        const next = masonryLoader.item ? masonryLoader.item.moveHorizontal(delta) : -1;
        if (next >= 0)
            root.setCurrentIndex(next);
    }

    function handleOverlayKey(event): void {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        const alt = (event.modifiers & Qt.AltModifier) !== 0;
        root.altHeld = alt;
        const action = ClipboardKeys.resolveKeyAction({
            key: event.key,
            ctrl: ctrl,
            shift: shift,
            alt: alt
        }, root._keyConstants, {
            notesMode: root.notesMode,
            menuOpened: entryContextMenu.opened,
            quickPreviewOpen: root.quickPreviewOpen,
            showClearConfirm: root.showClearConfirm,
            searchText: root.searchText,
            activeCategory: root.activeCategory,
            currentIndex: root.currentIndex,
            count: root.filteredEntries.length,
            selectedEntryId: root.selectedEntryId
        });
        if (!action.accepted && action.action === "")
            return;
        event.accepted = true;
        switch (action.action) {
        case "activate":
            if (action.select === true)
                root.setCurrentIndex(action.index);
            root.activateAt(action.index, action.keepOpen, action.plainText, action.autoPaste);
            break;
        case "contextMenu":
            root.openContextMenu(action.index, -1, -1);
            break;
        case "closeMenu":
            entryContextMenu.close();
            break;
        case "closePreview":
            root.quickPreviewOpen = false;
            break;
        case "cancelClear":
            root.showClearConfirm = false;
            break;
        case "clearSearch":
            root.setSearchText("");
            break;
        case "resetCategory":
            root.activeCategory = "all";
            root.rebuildFiltered();
            break;
        case "requestClose":
            root.requestClose();
            break;
        case "cycleCategory":
            root.cycleCategory(action.delta);
            break;
        case "moveVertical":
            root.moveVertical(action.delta);
            break;
        case "pinAt":
            root.pinAt(action.index);
            break;
        case "moveHorizontal":
            root.moveHorizontal(action.delta);
            break;
        case "toggleQuickPreview":
            root.quickPreviewOpen = !root.quickPreviewOpen;
            break;
        case "undoDelete":
            ClipboardService.undoDelete();
            break;
        case "cycleLayout":
            root.cycleLayout();
            break;
        case "clearAll":
            ClipboardService.clear(true);
            break;
        case "askClear":
            root.showClearConfirm = true;
            break;
        case "deleteAt":
            root.deleteAt(action.index);
            break;
        }
    }

    Timer {
        id: searchDebounceTimer
        interval: 100
        repeat: false
        onTriggered: {
            root.rebuildFiltered();
            if (root.searchText.trim() !== "") {
                const source = ClipboardService.entries || [];
                for (let i = 0; i < Math.min(source.length, 8); i++) {
                    if (source[i].payloadKind !== "image")
                        ClipboardService.inspect(String(source[i].id || ""));
                }
            }
        }
    }

    onSearchTextChanged: {
        if (searchText.trim() === "") {
            searchDebounceTimer.stop();
            rebuildFiltered();
        } else {
            searchDebounceTimer.restart();
        }
    }

    Connections {
        target: ClipboardService
        function onRevisionChanged() {
            root.rebuildFiltered();
        }
        function onDetailsRevisionChanged() {
            if (root.searchText.trim() !== "")
                root.rebuildFiltered();
        }
        function onPinnedChanged() {
            root.rebuildFiltered();
        }
        function onRestored(id) {
            if ((root.actionState !== "copying" && root.actionState !== "pasting") || String(id) !== root.actionEntryId)
                return;
            if (root.actionPaste) {
                root.actionState = "pasted";
                root._pendingPasteAfterCloseId = String(id);
                root.requestClose();
                return;
            }
            root.actionState = "copied";
            feedbackTimer.interval = root.actionKeepOpen ? 800 : 180;
            feedbackTimer.restart();
        }
        function onDeleted(id) {
            root.rebuildFiltered();
        }
        function onCleared() {
            root.showClearConfirm = false;
            root.quickPreviewOpen = false;
            root.rebuildFiltered();
        }
        function onActionFailed(action, id, code, message) {
            root.actionState = "error";
            root.actionEntryId = String(id || "");
            root.actionKeepOpen = false;
            root.actionPaste = false;
            root.actionError = String(message || I18n.tr("Clipboard operation failed"));
            actionErrorTimer.restart();
        }
    }

    Timer {
        id: actionErrorTimer
        interval: 4500
        repeat: false
        onTriggered: {
            if (root.actionState === "error")
                root.resetActionState();
        }
    }

    Timer {
        id: feedbackTimer
        repeat: false
        onTriggered: {
            if (root.actionKeepOpen)
                root.resetActionState();
            else
                root.requestClose();
        }
    }

    M3.RevealContainer {
        id: panelReveal
        controllerOnly: true
        open: root.windowPhase === "opening" || root.windowPhase === "open"
        originEdge: "top"
        revealMode: "grow"
        speed: M3Motion.normal
        onOpened: {
            if (root.windowPhase === "opening") {
                root.windowPhase = "open";
                root.focusInput();
            }
        }
        onClosed: {
            if (root.windowPhase === "closing") {
                const pendingPasteId = root._pendingPasteAfterCloseId;
                const pendingPasteShortcut = root._pendingPasteShortcut;
                root._pendingPasteAfterCloseId = "";
                root._pendingPasteShortcut = "";
                root.windowPhase = "hidden";
                root.visible = false;
                root.resetActionState();
                root.closedAndHidden();
                if (pendingPasteId !== "")
                    ClipboardService.triggerPasteKeystroke(pendingPasteId, pendingPasteShortcut);
            }
        }
    }

    CompositorBlurRegion {
        id: blurRegion
        targetWindow: root
        backgroundItem: panelBlurAnchor
        blurEnabled: root.visible && panelReveal.settled && M3Tokens.material.shouldBlur(PersonalizationConfig.clipboardOpacity, PersonalizationConfig.clipboardBlurEnabled)
    }

    // Soft scrim + click outside to close
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(M3Tokens.color.m3scrim, Math.max(0, Math.min(1, panelReveal.effectsProgress)) * 0.24)

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: root.requestClose()
        }
    }

    FocusScope {
        id: panelContainer
        focus: true
        width: Math.min(root.panelWidth, Math.max(360, root.width - M3Tokens.padding.extraLarge))
        height: Math.min(root.panelMaxHeight, Math.max(340, root.height - M3Tokens.padding.extraLarge * 2))
        anchors.centerIn: parent

        Behavior on width {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        Behavior on height {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        opacity: Math.max(0, Math.min(1, panelReveal.effectsProgress))
        scale: M3Motion.reducedMotion ? 1 : (0.95 + 0.05 * panelReveal.spatialProgress)
        transform: Translate {
            y: M3Motion.reducedMotion ? 0 : ((1 - panelReveal.spatialProgress) * -16)
        }

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => root.handleOverlayKey(event)
        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt)
                root.altHeld = false;
        }

        // Block clicks inside panel from reaching backdrop scrim
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: panelBlurAnchor
            anchors.fill: parent
            readonly property real radius: M3Tokens.shape.extraLarge
        }

        StyledRectangularShadow {
            target: panelSurface
            opacity: panelSurface.opacity
        }

        Rectangle {
            id: panelSurface
            anchors.fill: parent
            radius: M3Tokens.shape.extraLarge
            antialiasing: true
            color: M3Tokens.material.surfaceColor(M3Tokens.color.m3surface, PersonalizationConfig.clipboardOpacity, PersonalizationConfig.clipboardBlurEnabled)
            border.width: 1
            border.color: M3Tokens.color.m3outlineVariant
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: M3Tokens.padding.large
                spacing: M3Tokens.spacing.medium

                ClipboardHeaderBar {
                    id: headerBar
                    searchText: root.searchText
                    resultCount: root.filteredEntries.length
                    notesMode: root.notesMode
                    detailsMode: root.detailsMode
                    showClearConfirm: root.showClearConfirm
                    onSearchEdited: value => root.setSearchText(value)
                    onCycleLayoutRequested: root.cycleLayout()
                    onClearConfirmRequested: root.showClearConfirm = true
                    onClearCancelRequested: root.showClearConfirm = false
                    onCloseRequested: root.requestClose()
                    onKeyPressed: event => root.handleOverlayKey(event)
                    onAltReleased: root.altHeld = false
                }

                ClipboardCategoryBar {
                    id: categoryBar
                    visible: !root.notesMode && root.available && root.availableCategories.length > 1
                    categories: root.availableCategories
                    activeCategory: root.activeCategory
                    onCategorySelected: value => {
                        root.activeCategory = value;
                        root._pendingViewReset = true;
                        root.rebuildFiltered();
                    }
                }

                // Main Content Body
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // 1. Staggered Masonry Notes View (lazy-loaded only in notes mode)
                    Loader {
                        id: masonryLoader
                        anchors.fill: parent
                        active: root.notesMode && root.available && root.filteredEntries.length > 0
                        visible: active
                        asynchronous: true
                        onLoaded: {
                            if (item && root.currentIndex >= 0)
                                item.ensureIndexAvailable(root.currentIndex);
                        }
                        sourceComponent: ClipboardMasonryView {
                            id: masonryView
                            entries: root.filteredEntries
                            currentIndex: root.currentIndex
                            hoverEnabled: !root.keyboardNavActive
                            altHeld: root.altHeld
                            actionRunning: root._actionBusy
                            actionEntryId: root.actionEntryId
                            actionState: root.actionState
                            canPaste: ClipboardService.canPaste
                            onCurrentIndexChangedRequested: idx => root.setCurrentIndex(idx)
                            onPasteRequested: idx => root.activateAt(idx, false, false, true)
                            onCopyRequested: idx => root.activateAt(idx, false, false, false)
                            onPinRequested: idx => root.pinAt(idx)
                            onDeleteRequested: idx => root.deleteAt(idx)
                            onPreviewRequested: idx => {
                                root.setCurrentIndex(idx);
                                root.quickPreviewOpen = true;
                            }
                            onContextMenuRequested: (idx, sx, sy) => root.openContextMenu(idx, sx, sy)
                            onPointerMoved: root.keyboardNavActive = false
                        }
                    }

                    // 2. Entry list view (lazy-loaded only outside notes mode)
                    Loader {
                        id: entryListLoader
                        anchors.fill: parent
                        active: !root.notesMode
                        visible: active
                        onLoaded: {
                            if (item && root.currentIndex >= 0)
                                item.setCurrentIndex(root.currentIndex);
                        }
                        sourceComponent: ClipboardEntryList {
                            id: entryList
                            entries: root.filteredEntries
                            currentIndex: root.currentIndex
                            notesMode: root.notesMode
                            detailsMode: root.detailsMode
                            available: root.available
                            selectedEntryId: root.selectedEntryId
                            keyboardNavActive: root.keyboardNavActive
                            altHeld: root.altHeld
                            actionRunning: root._actionBusy
                            actionEntryId: root.actionEntryId
                            actionState: root.actionState
                            canPaste: ClipboardService.canPaste
                            canRestore: ClipboardService.canRestore
                            actionError: root.actionError
                            onSelectRequested: idx => root.setCurrentIndex(idx)
                            onActivateRequested: (idx, keepOpen, plainText, autoPaste) => root.activateAt(idx, keepOpen, plainText, autoPaste)
                            onPinRequested: idx => root.pinAt(idx)
                            onDeleteRequested: idx => root.deleteAt(idx)
                            onContextMenuRequested: (idx, sx, sy) => root.openContextMenu(idx, sx, sy)
                            onHoverIndexRequested: idx => {
                                root.keyboardNavActive = false;
                                root.setCurrentIndex(idx);
                            }
                            onPointerMoved: root.keyboardNavActive = false
                            onCopyTextRequested: value => root.copyTextFromPreview(value)
                            onRoutedKey: event => root.handleOverlayKey(event)
                        }
                    }

                    ClipboardEmptyState {
                        available: root.available
                        resultCount: root.filteredEntries.length
                        searchText: root.searchText
                        activeCategory: root.activeCategory
                        windowWidth: root.width
                    }

                    Loader {
                        anchors.fill: parent
                        active: root.notesMode && root.quickPreviewOpen
                        visible: active
                        sourceComponent: ClipboardQuickPreview {
                            open: root.notesMode && root.quickPreviewOpen
                            entryId: root.selectedEntryId
                            currentIndex: root.currentIndex
                            canRestore: ClipboardService.canRestore
                            canPaste: ClipboardService.canPaste
                            actionRunning: root._actionBusy
                            actionError: root.actionError
                            onCloseRequested: root.quickPreviewOpen = false
                            onActivateRequested: (idx, keepOpen, plainText, autoPaste) => root.activateAt(idx, keepOpen, plainText, autoPaste)
                            onPinRequested: idx => root.pinAt(idx)
                            onCopyTextRequested: value => root.copyTextFromPreview(value)
                            onRoutedKey: event => root.handleOverlayKey(event)
                        }
                    }
                }
            }

            ClipboardActionMenu {
                id: entryContextMenu
                parent: panelSurface
                menuEntry: root._menuEntryId !== "" && root.menuIndex() >= 0 ? root.filteredEntries[root.menuIndex()] : null
                notesMode: root.notesMode
                onClosed: root.focusInput()
                onActivateRequested: (keepOpen, plainText, autoPaste) => root.activateAt(root.menuIndex(), keepOpen, plainText, autoPaste)
                onPreviewRequested: {
                    root.setCurrentIndex(root.menuIndex());
                    root.quickPreviewOpen = true;
                }
                onPinRequested: root.pinAt(root.menuIndex())
                onDeleteRequested: root.deleteAt(root.menuIndex())
            }

            ClipboardActionToast {
                id: actionErrorToast
                actionError: root.actionError
            }

            ClipboardUndoSnackbar {}
        }
    }
}
