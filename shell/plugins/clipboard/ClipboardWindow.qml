pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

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
    property real revealProgress: 0
    property real _animTarget: 0
    property string searchText: ""
    property string activeCategory: "all"
    property bool showClearConfirm: false
    property bool quickPreviewOpen: false
    property int _menuEntryIndex: -1
    property string _menuEntryId: ""
    property bool keyboardNavActive: false
    property bool altHeld: false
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
    property real _lastListPointerX: -1
    property real _lastListPointerY: -1

    readonly property string layoutMode: UiPreferences.spotlightClipboardStyle
    readonly property bool notesMode: layoutMode === "notes"
    readonly property bool detailsMode: layoutMode === "details"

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
        if (searchInput.text !== next)
            searchInput.text = next;
    }

    function indexOfEntryId(id: string): int {
        const target = String(id || "");
        if (target === "")
            return -1;
        for (let i = 0; i < root.filteredEntries.length; i++) {
            if (String(root.filteredEntries[i]?.id || "") === target)
                return i;
        }
        return -1;
    }

    function menuIndex(): int {
        return root.indexOfEntryId(root._menuEntryId);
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
        const order = ["notes", "details", "default"];
        const idx = order.indexOf(root.layoutMode);
        const next = order[(idx + 1) % order.length];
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
        animateReveal(1);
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
        animateReveal(0);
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
                searchInput.forceActiveFocus();
        });
    }

    function animateReveal(target: real): void {
        root._animTarget = target;
        revealAnim.stop();
        revealAnim.from = root.revealProgress;
        revealAnim.to = target;
        revealAnim.restart();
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
        if (!entry)
            return "text";
        if (entry.payloadKind === "image")
            return "image";
        if (entry.colorHex && String(entry.colorHex) !== "")
            return "color";
        if (entry.textSubtype === "link")
            return "link";
        if (entry.textSubtype === "code")
            return "code";
        if (entry.payloadKind === "file" || entry.payloadKind === "file-list")
            return "file";
        return "text";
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

        const counts = {
            pinned: 0,
            image: 0,
            link: 0,
            code: 0,
            color: 0,
            file: 0
        };
        for (let i = 0; i < source.length; i++) {
            const item = source[i];
            if (item.isPin || item.pinned)
                counts.pinned += 1;
            const cat = root.entryCategory(item);
            if (counts[cat] !== undefined)
                counts[cat] += 1;
        }
        const effectiveCategory = root.activeCategory !== "all" && (counts[root.activeCategory] || 0) === 0 ? "all" : root.activeCategory;
        if (effectiveCategory !== root.activeCategory)
            root.activeCategory = effectiveCategory;

        const catDefs = [
            {
                value: "all",
                label: I18n.tr("All"),
                icon: "apps",
                tooltip: ""
            },
            {
                value: "pinned",
                label: I18n.tr("Pinned"),
                icon: "keep",
                tooltip: ""
            },
            {
                value: "image",
                label: I18n.tr("Images"),
                icon: "image",
                tooltip: ""
            },
            {
                value: "link",
                label: I18n.tr("Links"),
                icon: "link",
                tooltip: ""
            },
            {
                value: "code",
                label: I18n.tr("Code"),
                icon: "code",
                tooltip: ""
            },
            {
                value: "color",
                label: I18n.tr("Colors"),
                icon: "palette",
                tooltip: ""
            },
            {
                value: "file",
                label: I18n.tr("Files"),
                icon: "description",
                tooltip: ""
            }
        ];
        const visibleCats = [];
        for (let i = 0; i < catDefs.length; i++) {
            const c = catDefs[i];
            if (c.value === "all" || c.value === effectiveCategory || (counts[c.value] || 0) > 0)
                visibleCats.push(c);
        }
        root.availableCategories = visibleCats;

        const next = [];
        for (let i = 0; i < source.length; i++) {
            const item = source[i];
            if (effectiveCategory === "pinned") {
                if (!item.isPin && !item.pinned)
                    continue;
            } else if (effectiveCategory !== "all") {
                if (root.entryCategory(item) !== effectiveCategory)
                    continue;
            }

            if (needle === "") {
                next.push(item);
            } else {
                const fileNames = Array.isArray(item.files) ? item.files.map(f => String(f.name || "")).join(" ") : "";
                const searchable = [String(item.preview || ""), String(item.searchText || ""), fileNames, String(item.mimeType || "")].join("\n").toLocaleLowerCase();
                if (searchable.indexOf(needle) >= 0)
                    next.push(item);
            }
        }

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
            if (root.notesMode)
                masonryView.resetView();
            root.setCurrentIndex(0);
            Qt.callLater(() => {
                if (root.notesMode)
                    masonryView.resetScroll();
                else
                    listView.positionViewAtBeginning();
            });
        } else {
            const restored = previousId !== "" ? next.findIndex(e => String(e.id || "") === previousId) : -1;
            if (root.notesMode && restored >= 0)
                masonryView.ensureIndexAvailable(restored);
            root.setCurrentIndex(restored >= 0 ? restored : 0);
        }
    }

    function setCurrentIndex(idx: int): void {
        const count = root.filteredEntries.length;
        const clamped = count === 0 ? -1 : Math.max(0, Math.min(count - 1, idx));
        if (root.notesMode && clamped >= 0)
            masonryView.ensureIndexAvailable(clamped);
        root.currentIndex = clamped;
        if (!root.notesMode && listView.currentIndex !== clamped)
            listView.currentIndex = clamped;
    }

    function cycleCategory(delta: int): void {
        const cats = root.availableCategories;
        if (!cats || cats.length <= 1)
            return;
        let idx = cats.findIndex(c => c.value === root.activeCategory);
        if (idx < 0)
            idx = 0;
        const nextIdx = (idx + delta + cats.length) % cats.length;
        root.activeCategory = cats[nextIdx].value;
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
            const next = masonryView.moveVertical(delta);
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
        const next = masonryView.moveHorizontal(delta);
        if (next >= 0)
            root.setCurrentIndex(next);
    }

    function handleOverlayKey(event): void {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
        const alt = (event.modifiers & Qt.AltModifier) !== 0;
        root.altHeld = alt;

        if (alt && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            const targetIdx = event.key - Qt.Key_1;
            if (targetIdx < root.filteredEntries.length) {
                root.setCurrentIndex(targetIdx);
                root.activateAt(targetIdx, shift, false, !shift);
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Menu) {
            if (root.currentIndex >= 0 && root.currentIndex < root.filteredEntries.length)
                root.openContextMenu(root.currentIndex, -1, -1);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Escape) {
            if (entryContextMenu.opened)
                entryContextMenu.close();
            else if (root.quickPreviewOpen)
                root.quickPreviewOpen = false;
            else if (root.showClearConfirm)
                root.showClearConfirm = false;
            else if (root.searchText !== "")
                root.setSearchText("");
            else if (root.activeCategory !== "all") {
                root.activeCategory = "all";
                root.rebuildFiltered();
            } else
                root.requestClose();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backtab || (shift && event.key === Qt.Key_Tab)) {
            if (!root.notesMode)
                root.cycleCategory(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            if (!root.notesMode)
                root.cycleCategory(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
            root.moveVertical(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
            if (ctrl && event.key === Qt.Key_P)
                root.pinAt(root.currentIndex);
            else
                root.moveVertical(-1);
            event.accepted = true;
        } else if (root.notesMode && (event.key === Qt.Key_Left || event.key === Qt.Key_Right) && (ctrl || alt || root.searchText === "")) {
            root.moveHorizontal(event.key === Qt.Key_Right ? 1 : -1);
            event.accepted = true;
        } else if (root.notesMode && event.key === Qt.Key_Space && (ctrl || root.searchText === "")) {
            if (root.selectedEntryId !== "")
                root.quickPreviewOpen = !root.quickPreviewOpen;
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activateAt(root.currentIndex, shift, false, !shift);
            event.accepted = true;
        } else if (ctrl && shift && event.key === Qt.Key_V) {
            root.activateAt(root.currentIndex, false, true, true);
            event.accepted = true;
        } else if (ctrl && shift && event.key === Qt.Key_C) {
            root.activateAt(root.currentIndex, false, true, false);
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_Z) {
            ClipboardService.undoDelete();
            event.accepted = true;
        } else if (ctrl && event.key === Qt.Key_Backslash) {
            root.cycleLayout();
            event.accepted = true;
        } else if (event.key === Qt.Key_Delete && shift) {
            if (root.showClearConfirm)
                ClipboardService.clear(true);
            else if (root.filteredEntries.length > 0)
                root.showClearConfirm = true;
            event.accepted = true;
        } else if (event.key === Qt.Key_Delete || (ctrl && event.key === Qt.Key_D)) {
            root.deleteAt(root.currentIndex);
            event.accepted = true;
        }
    }

    onSearchTextChanged: {
        rebuildFiltered();
        if (searchText.trim() !== "") {
            const source = ClipboardService.entries || [];
            for (let i = 0; i < Math.min(source.length, 30); i++) {
                if (source[i].payloadKind !== "image")
                    ClipboardService.inspect(String(source[i].id || ""));
            }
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

    NumberAnimation {
        id: revealAnim
        target: root
        property: "revealProgress"
        duration: root._animTarget >= 1 ? Appearance.animation.expressiveDefaultSpatial.duration : Animations.durations.small
        easing.type: root._animTarget >= 1 ? Appearance.animation.expressiveDefaultSpatial.type : Appearance.animation.emphasizedAccel.type
        easing.bezierCurve: root._animTarget >= 1 ? Appearance.animation.expressiveDefaultSpatial.bezierCurve : Appearance.animation.emphasizedAccel.bezierCurve
        onFinished: {
            if (root._animTarget >= 1) {
                root.revealProgress = 1;
                root.windowPhase = "open";
                root.focusInput();
            } else {
                const pendingPasteId = root._pendingPasteAfterCloseId;
                const pendingPasteShortcut = root._pendingPasteShortcut;
                root._pendingPasteAfterCloseId = "";
                root._pendingPasteShortcut = "";
                root.revealProgress = 0;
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
        blurEnabled: root.visible && root.revealProgress >= 0.99 && PersonalizationConfig.spotlightBlurEnabled
    }

    // Soft scrim + click outside to close
    Rectangle {
        anchors.fill: parent
        color: Appearance.applyAlpha(Appearance.m3colors.m3scrim, Math.max(0, Math.min(1, root.revealProgress)) * 0.24)

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: root.requestClose()
        }
    }

    FocusScope {
        id: panelContainer
        focus: true
        width: Math.min(root.panelWidth, Math.max(360, root.width - NexusStyle.padding.extraLarge))
        height: Math.min(root.panelMaxHeight, Math.max(340, root.height - NexusStyle.padding.extraLarge * 2))
        anchors.centerIn: parent

        Behavior on width {
            NumberAnimation {
                duration: Appearance.animation.expressiveDefaultSpatial.duration
                easing.type: Appearance.animation.expressiveDefaultSpatial.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: Appearance.animation.expressiveDefaultSpatial.duration
                easing.type: Appearance.animation.expressiveDefaultSpatial.type
                easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
            }
        }

        opacity: Math.max(0, Math.min(1, root.revealProgress))
        scale: 0.95 + 0.05 * opacity
        transform: Translate {
            y: (1 - panelContainer.opacity) * 22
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
            readonly property real radius: NexusStyle.rounding.extraLarge
        }

        StyledRectangularShadow {
            target: panelSurface
            opacity: panelSurface.opacity
        }

        Rectangle {
            id: panelSurface
            anchors.fill: parent
            radius: NexusStyle.rounding.extraLarge
            antialiasing: true
            color: Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.spotlightOpacity >= 0 ? PersonalizationConfig.spotlightOpacity : PersonalizationConfig.shellBackgroundOpacity)
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: NexusStyle.padding.large
                spacing: NexusStyle.spacing.medium

                // Header: Expressive search pill + layout cycler + clear confirm + close
                RowLayout {
                    Layout.fillWidth: true
                    spacing: NexusStyle.spacing.small

                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: NexusStyle.rounding.full
                        color: Appearance.m3colors.m3surfaceContainerHigh
                        border.width: searchInput.activeFocus ? 1.5 : 1
                        border.color: searchInput.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant

                        Behavior on border.color {
                            ColorAnimation {
                                duration: Appearance.animation.expressiveFastEffects.duration
                                easing.type: Appearance.animation.expressiveFastEffects.type
                                easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: NexusStyle.padding.large
                            anchors.rightMargin: NexusStyle.padding.small
                            spacing: NexusStyle.spacing.small

                            MaterialSymbol {
                                text: "content_paste"
                                iconSize: NexusStyle.icon.small
                                color: Appearance.colors.colPrimary
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                StyledText {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    visible: searchInput.text.length === 0
                                    text: I18n.tr("Search clipboard history")
                                    textFormat: Text.PlainText
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.bodyMedium
                                    color: Appearance.colors.colOnSurfaceVariant
                                    opacity: 0.75
                                    elide: Text.ElideRight
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Appearance.colors.colOnSurface
                                    selectionColor: Appearance.colors.colPrimary
                                    selectedTextColor: Appearance.colors.colOnPrimary
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.bodyMedium
                                    renderType: Fonts.renderType
                                    clip: true
                                    focus: true
                                    Keys.priority: Keys.BeforeItem
                                    Keys.onPressed: event => root.handleOverlayKey(event)
                                    Keys.onReleased: event => {
                                        if (event.key === Qt.Key_Alt)
                                            root.altHeld = false;
                                    }
                                    onTextChanged: {
                                        if (root.searchText !== text)
                                            root.searchText = text;
                                    }
                                }
                            }

                            Rectangle {
                                visible: root.filteredEntries.length > 0
                                implicitWidth: countText.implicitWidth + NexusStyle.padding.medium
                                implicitHeight: 24
                                radius: NexusStyle.rounding.full
                                color: Appearance.colors.colPrimaryContainer

                                StyledText {
                                    id: countText
                                    anchors.centerIn: parent
                                    text: String(root.filteredEntries.length)
                                    textFormat: Text.PlainText
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.labelMedium
                                    font.weight: NexusStyle.font.labelMediumWeight
                                    color: Appearance.colors.colOnPrimaryContainer
                                }
                            }

                            IconButton {
                                visible: root.searchText.length > 0
                                controlSize: 28
                                iconSize: NexusStyle.icon.small
                                iconName: "close"
                                tooltipText: I18n.tr("Clear search")
                                onClicked: root.setSearchText("")
                            }
                        }
                    }

                    IconButton {
                        iconName: root.notesMode ? "dashboard" : (root.detailsMode ? "view_sidebar" : "view_agenda")
                        selected: root.notesMode || root.detailsMode
                        tooltipText: root.notesMode ? I18n.tr("Staggered notes (Ctrl+\\)") : (root.detailsMode ? I18n.tr("Split details (Ctrl+\\)") : I18n.tr("Compact list (Ctrl+\\)"))
                        onClicked: root.cycleLayout()
                    }

                    IconButton {
                        visible: !root.showClearConfirm && ClipboardService.entries.length > 0
                        iconName: "delete_sweep"
                        tooltipText: I18n.tr("Clear history (Shift+Del)")
                        onClicked: root.showClearConfirm = true
                    }

                    RowLayout {
                        visible: root.showClearConfirm
                        spacing: NexusStyle.spacing.extraSmall

                        ActionButton {
                            filled: true
                            iconName: "delete_forever"
                            text: (ClipboardService.pins || []).length > 0 ? I18n.tr("Clear unpinned") : I18n.tr("Clear all")
                            onClicked: ClipboardService.clear(true)
                        }

                        IconButton {
                            iconName: "close"
                            tooltipText: I18n.tr("Cancel")
                            onClicked: root.showClearConfirm = false
                        }
                    }

                    IconButton {
                        visible: !root.showClearConfirm
                        iconName: "close"
                        tooltipText: I18n.tr("Close")
                        onClicked: root.requestClose()
                    }
                }

                // Connected category filter chips (StyledButtonGroup; hidden in staggered notes mode)
                Flickable {
                    Layout.fillWidth: true
                    implicitHeight: categoryGroup.implicitHeight
                    visible: !root.notesMode && root.available && root.availableCategories.length > 1
                    contentWidth: categoryGroup.implicitWidth
                    contentHeight: categoryGroup.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    StyledButtonGroup {
                        id: categoryGroup
                        model: root.availableCategories
                        currentValue: root.activeCategory
                        buttonHeight: 32
                        horizontalPadding: 14
                        iconSize: NexusStyle.icon.small
                        textPixelSize: NexusStyle.font.labelMedium
                        contentSpacing: 6
                        onValueSelected: value => {
                            root.activeCategory = String(value || "all");
                            root._pendingViewReset = true;
                            root.rebuildFiltered();
                        }
                    }
                }

                // Main Content Body
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // 1. Staggered Masonry Notes View
                    ClipboardMasonryView {
                        id: masonryView
                        anchors.fill: parent
                        visible: root.notesMode && root.available && root.filteredEntries.length > 0
                        entries: root.filteredEntries
                        currentIndex: root.currentIndex
                        hoverEnabled: !root.keyboardNavActive
                        altHeld: root.altHeld
                        actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied" || root.actionState === "pasting" || root.actionState === "pasted"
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

                    // 2. List / Split Details View
                    RowLayout {
                        anchors.fill: parent
                        visible: !root.notesMode && root.available && root.filteredEntries.length > 0
                        spacing: NexusStyle.spacing.medium

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: root.detailsMode ? 1 : 2

                            ListView {
                                id: listView
                                anchors.fill: parent
                                clip: true
                                spacing: NexusStyle.spacing.extraSmall
                                model: root.filteredEntries
                                boundsBehavior: Flickable.StopAtBounds
                                keyNavigationEnabled: false
                                highlightFollowsCurrentItem: false
                                highlightRangeMode: ListView.ApplyRange
                                preferredHighlightBegin: 0
                                preferredHighlightEnd: height

                                ScrollBar.vertical: StyledScrollBar {}
                                WheelScrollController {
                                    flickable: listView
                                }

                                highlight: Rectangle {
                                    radius: NexusStyle.rounding.large
                                    color: Appearance.colors.colSecondaryContainer
                                    y: listView.currentItem ? listView.currentItem.y : 0
                                    width: listView.width
                                    height: listView.currentItem ? listView.currentItem.height : 0
                                    visible: listView.currentItem !== null

                                    Behavior on y {
                                        NumberAnimation {
                                            duration: Appearance.animation.expressiveDefaultSpatial.duration
                                            easing.type: Appearance.animation.expressiveDefaultSpatial.type
                                            easing.bezierCurve: Appearance.animation.expressiveDefaultSpatial.bezierCurve
                                        }
                                    }

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: Appearance.animation.expressiveFastSpatial.duration
                                            easing.type: Appearance.animation.expressiveFastSpatial.type
                                            easing.bezierCurve: Appearance.animation.expressiveFastSpatial.bezierCurve
                                        }
                                    }
                                }

                                delegate: ClipboardItemCard {
                                    required property var modelData
                                    width: listView.width
                                    entry: modelData
                                    selected: ListView.isCurrentItem
                                    quickIndex: index + 1
                                    altHeld: root.altHeld
                                    compactMode: !root.detailsMode
                                    hoverEnabled: !root.keyboardNavActive
                                    actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied" || root.actionState === "pasting" || root.actionState === "pasted"
                                    actionForThis: root.actionEntryId !== "" && root.actionEntryId === String(modelData?.id || "")
                                    actionState: root.actionState
                                    canPaste: ClipboardService.canPaste
                                    onHoveredIndex: idx => {
                                        root.keyboardNavActive = false;
                                        root.setCurrentIndex(idx);
                                    }
                                    onClicked: keepOpen => {
                                        root.setCurrentIndex(index);
                                        if (!root.detailsMode)
                                            root.activateAt(index, keepOpen, false, !keepOpen);
                                    }
                                    onDoubleClicked: keepOpen => {
                                        root.setCurrentIndex(index);
                                        root.activateAt(index, keepOpen, false, !keepOpen);
                                    }
                                    onPinClicked: root.pinAt(index)
                                    onPasteClicked: {
                                        root.setCurrentIndex(index);
                                        root.activateAt(index, false, false, true);
                                    }
                                    onCopyClicked: {
                                        root.setCurrentIndex(index);
                                        root.activateAt(index, false, false, false);
                                    }
                                    onDeleteClicked: root.deleteAt(index)
                                    onContextMenuRequested: (sx, sy) => root.openContextMenu(index, sx, sy)
                                }
                            }

                            HoverHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onPointChanged: {
                                    const p = point.position;
                                    if (Math.abs(p.x - root._lastListPointerX) > 1.5 || Math.abs(p.y - root._lastListPointerY) > 1.5) {
                                        root._lastListPointerX = p.x;
                                        root._lastListPointerY = p.y;
                                        root.keyboardNavActive = false;
                                    }
                                }
                            }
                        }

                        Loader {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1.25
                            visible: root.detailsMode && root.available && root.filteredEntries.length > 0
                            active: visible

                            sourceComponent: ClipboardPreviewPane {
                                entryId: root.selectedEntryId
                                canRestore: ClipboardService.canRestore
                                canPaste: ClipboardService.canPaste
                                actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied" || root.actionState === "pasting" || root.actionState === "pasted"
                                actionError: root.actionError || (ClipboardService.lastActionError ? ClipboardService.lastActionError.message : "")
                                onPasteRequested: plainText => root.activateAt(root.currentIndex, false, plainText, true)
                                onRestoreRequested: plainText => root.activateAt(root.currentIndex, false, plainText, false)
                                onPinRequested: root.pinAt(root.currentIndex)
                                onCopyTextRequested: value => root.copyTextFromPreview(value)
                                onRoutedKey: event => root.handleOverlayKey(event)
                            }
                        }
                    }

                    // 3. Empty / Loading / Error State
                    Column {
                        anchors.centerIn: parent
                        spacing: NexusStyle.spacing.small
                        visible: !root.available || root.filteredEntries.length === 0

                        MaterialLoadingIndicator {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: ClipboardService.loading && root.filteredEntries.length === 0
                            running: visible
                        }

                        MaterialSymbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !(ClipboardService.loading && root.filteredEntries.length === 0)
                            text: !root.available ? "content_paste_off" : "search_off"
                            iconSize: NexusStyle.icon.large
                            color: Appearance.colors.colOnSurfaceVariant
                        }

                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(360, root.width - NexusStyle.padding.extraLarge)
                            text: ClipboardService.loading && root.filteredEntries.length === 0 ? I18n.tr("Reading…") : !root.available ? (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable")) : (root.searchText.trim() !== "" || root.activeCategory !== "all" ? I18n.tr("No matching results") : I18n.tr("Clipboard history is empty"))
                            textFormat: Text.PlainText
                            font.family: Fonts.ui
                            font.pixelSize: NexusStyle.font.bodyMedium
                            color: Appearance.colors.colOnSurfaceVariant
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                        }
                    }

                    // 4. Space-triggered Quick Preview Modal Sheet (for Masonry Notes mode)
                    Rectangle {
                        anchors.fill: parent
                        visible: root.notesMode && root.quickPreviewOpen && root.selectedEntryId !== ""
                        color: Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.42)
                        radius: NexusStyle.rounding.large
                        z: 20

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.quickPreviewOpen = false
                        }

                        Loader {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - NexusStyle.padding.extraLarge, 640)
                            height: Math.min(parent.height - NexusStyle.padding.large, 440)
                            active: root.notesMode && root.quickPreviewOpen && root.selectedEntryId !== ""

                            sourceComponent: ClipboardPreviewPane {
                                entryId: root.selectedEntryId
                                modalSheet: true
                                canRestore: ClipboardService.canRestore
                                canPaste: ClipboardService.canPaste
                                actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied" || root.actionState === "pasting" || root.actionState === "pasted"
                                actionError: root.actionError || (ClipboardService.lastActionError ? ClipboardService.lastActionError.message : "")
                                onPasteRequested: plainText => root.activateAt(root.currentIndex, false, plainText, true)
                                onRestoreRequested: plainText => root.activateAt(root.currentIndex, false, plainText, false)
                                onPinRequested: root.pinAt(root.currentIndex)
                                onCopyTextRequested: value => root.copyTextFromPreview(value)
                                onCloseRequested: root.quickPreviewOpen = false
                                onRoutedKey: event => root.handleOverlayKey(event)
                            }
                        }
                    }
                }
            }

            // Right-click progressive-disclosure context menu with shortcut labels
            StyledMenu {
                id: entryContextMenu
                parent: panelSurface
                width: 268
                onClosed: root.focusInput()

                readonly property var menuEntry: root.indexOfEntryId(root._menuEntryId) >= 0 ? root.filteredEntries[root.indexOfEntryId(root._menuEntryId)] : null
                readonly property bool isImageOrBinary: menuEntry ? (menuEntry.payloadKind === "image" || menuEntry.payloadKind === "binary") : false
                readonly property bool isPinned: menuEntry ? (!!menuEntry.isPin || !!menuEntry.pinned) : false

                StyledMenuItem {
                    visible: ClipboardService.canPaste
                    iconName: "content_paste"
                    text: I18n.tr("Paste")
                    shortcutText: "Enter"
                    onTriggered: root.activateAt(root.menuIndex(), false, false, true)
                }

                StyledMenuItem {
                    visible: ClipboardService.canPaste && !entryContextMenu.isImageOrBinary
                    iconName: "notes"
                    text: I18n.tr("Paste plain text")
                    shortcutText: "Ctrl+Shift+V"
                    onTriggered: root.activateAt(root.menuIndex(), false, true, true)
                }

                StyledMenuItem {
                    iconName: "content_copy"
                    text: I18n.tr("Copy")
                    onTriggered: root.activateAt(root.menuIndex(), false, false, false)
                }

                StyledMenuItem {
                    iconName: "library_add_check"
                    text: I18n.tr("Copy & keep open")
                    shortcutText: "Shift+Enter"
                    onTriggered: root.activateAt(root.menuIndex(), true, false, false)
                }

                StyledMenuItem {
                    visible: root.notesMode
                    iconName: "visibility"
                    text: I18n.tr("Quick preview")
                    shortcutText: "Space"
                    onTriggered: {
                        root.setCurrentIndex(root.menuIndex());
                        root.quickPreviewOpen = true;
                    }
                }

                StyledMenuItem {
                    visible: !entryContextMenu.isImageOrBinary
                    iconName: "keep"
                    text: entryContextMenu.isPinned ? I18n.tr("Unpin") : I18n.tr("Pin")
                    shortcutText: "Ctrl+P"
                    onTriggered: root.pinAt(root.menuIndex())
                }

                StyledMenuItem {
                    visible: !entryContextMenu.isImageOrBinary
                    iconName: "notes"
                    text: I18n.tr("Plain text")
                    shortcutText: "Ctrl+Shift+C"
                    onTriggered: root.activateAt(root.menuIndex(), false, true, false)
                }

                StyledMenuItem {
                    iconName: "delete"
                    destructive: true
                    text: entryContextMenu.isPinned && entryContextMenu.menuEntry?.isPin ? I18n.tr("Unpin") : I18n.tr("Delete")
                    shortcutText: "Del"
                    onTriggered: root.deleteAt(root.menuIndex())
                }
            }

            Rectangle {
                id: actionErrorToast
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: NexusStyle.padding.large + (ClipboardService.lastUndoToken !== "" ? 44 : 0)
                visible: root.actionError !== ""
                implicitWidth: actionErrorRow.implicitWidth + NexusStyle.padding.large
                implicitHeight: 34
                radius: NexusStyle.rounding.full
                color: Appearance.colors.colErrorContainer
                z: 26

                Row {
                    id: actionErrorRow
                    anchors.centerIn: parent
                    spacing: NexusStyle.spacing.small

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "error"
                        iconSize: NexusStyle.icon.small
                        color: Appearance.colors.colOnErrorContainer
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.actionError
                        textFormat: Text.PlainText
                        font.family: Fonts.ui
                        font.pixelSize: NexusStyle.font.labelMedium
                        font.weight: NexusStyle.font.labelMediumWeight
                        color: Appearance.colors.colOnErrorContainer
                    }
                }
            }

            // Floating bottom-center Undo Snackbar (zero footer chrome when idle)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: NexusStyle.padding.large
                visible: ClipboardService.lastUndoToken !== ""
                implicitWidth: undoRow.implicitWidth + NexusStyle.padding.large
                implicitHeight: 34
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3inverseSurface
                z: 25

                StateLayer {
                    anchors.fill: parent
                    layerRadius: parent.radius
                    hovered: undoMouse.containsMouse
                    pressed: undoMouse.pressed
                    color: Appearance.m3colors.m3inverseOnSurface
                }

                MouseArea {
                    id: undoMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ClipboardService.undoDelete()
                }

                Row {
                    id: undoRow
                    anchors.centerIn: parent
                    spacing: NexusStyle.spacing.small

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "undo"
                        iconSize: NexusStyle.icon.small
                        color: Appearance.m3colors.m3inversePrimary
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("Deleted · Undo (Ctrl+Z)")
                        textFormat: Text.PlainText
                        font.family: Fonts.ui
                        font.pixelSize: NexusStyle.font.labelMedium
                        font.weight: NexusStyle.font.labelMediumWeight
                        color: Appearance.m3colors.m3inverseOnSurface
                    }
                }
            }
        }
    }
}
