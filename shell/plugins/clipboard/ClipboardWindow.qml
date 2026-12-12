pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Fork & Trim from references/iNiR/modules/shared/clipboard/ClipboardPanel.qml
// Stripped of iNiR theme dialects & GlobalStates; wired to ClipboardService with Caelestia fluid list + M3E card shell.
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
    WlrLayershell.keyboardFocus: root.windowPhase === "hidden" ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: Appearance.colors.colPrimary

    signal closedAndHidden

    property string windowPhase: "hidden"
    property real revealProgress: 0
    property real _animTarget: 0
    property string searchText: ""
    property bool showClearConfirm: false
    property bool keyboardNavActive: false
    property string actionState: "idle"
    property string actionEntryId: ""
    property bool actionKeepOpen: false
    property string actionError: ""
    property var filteredEntries: []

    readonly property bool detailsMode: UiPreferences.spotlightClipboardStyle === "details"
    readonly property int panelWidth: detailsMode ? 960 : 580
    readonly property int panelMaxHeight: detailsMode ? 620 : 560
    readonly property bool available: ClipboardService.canList && (ClipboardService.watcherRunning || ClipboardService.entries.length > 0)
    readonly property string selectedEntryId: {
        const idx = listView.currentIndex;
        if (idx >= 0 && idx < filteredEntries.length)
            return String(filteredEntries[idx].id || "");
        return "";
    }

    function openWindow(): void {
        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            focusInput();
            return;
        }
        root.searchText = "";
        root.showClearConfirm = false;
        root.resetActionState();
        ClipboardService.refresh(750);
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
        root.actionState = "idle";
        root.actionEntryId = "";
        root.actionKeepOpen = false;
        root.actionError = "";
    }

    function rebuildFiltered(): void {
        const needle = root.searchText.trim().toLocaleLowerCase();
        const source = ClipboardService.entries || [];
        const previousId = root.selectedEntryId;
        const next = [];
        for (let i = 0; i < source.length; i++) {
            const entry = source[i];
            const detail = ClipboardService.detail(String(entry.id || ""));
            const merged = detail ? Object.assign({}, entry, detail) : entry;
            if (needle === "") {
                next.push(merged);
            } else {
                const fileNames = Array.isArray(merged.files) ? merged.files.map(f => String(f.name || "")).join(" ") : "";
                const searchable = [
                    String(merged.preview || ""),
                    String(merged.searchText || ""),
                    fileNames,
                    String(merged.mimeType || "")
                ].join("\n").toLocaleLowerCase();
                if (searchable.indexOf(needle) >= 0)
                    next.push(merged);
            }
        }
        root.filteredEntries = next;
        if (next.length === 0) {
            listView.currentIndex = -1;
        } else {
            const restored = previousId !== "" ? next.findIndex(e => String(e.id || "") === previousId) : -1;
            listView.currentIndex = restored >= 0 ? restored : 0;
        }
    }

    function activateAt(idx: int, keepOpen: bool): void {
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
            return;
        }
        feedbackTimer.stop();
        root.actionState = "copying";
        root.actionEntryId = id;
        root.actionKeepOpen = keepOpen;
        root.actionError = "";
        if (!ClipboardService.restore(id)) {
            root.actionState = "error";
            root.actionError = I18n.tr("Copy failed");
        }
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

    function moveSelection(delta: int): void {
        const count = root.filteredEntries.length;
        if (count === 0)
            return;
        root.keyboardNavActive = true;
        const current = listView.currentIndex < 0 ? 0 : listView.currentIndex;
        listView.currentIndex = Math.max(0, Math.min(count - 1, current + delta));
    }

    onSearchTextChanged: {
        rebuildFiltered();
        if (searchText.trim() !== "") {
            const source = ClipboardService.entries || [];
            for (let i = 0; i < Math.min(source.length, 40); i++)
                ClipboardService.inspect(String(source[i].id || ""));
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
        function onRestored(id) {
            if (root.actionState !== "copying" || String(id) !== root.actionEntryId)
                return;
            root.actionState = "copied";
            feedbackTimer.interval = root.actionKeepOpen ? 800 : 200;
            feedbackTimer.restart();
        }
        function onDeleted(id) {
            root.rebuildFiltered();
        }
        function onCleared() {
            root.showClearConfirm = false;
            root.rebuildFiltered();
        }
        function onActionFailed(action, id, code, message) {
            if (action === "restore") {
                root.actionState = "error";
                root.actionEntryId = String(id);
                root.actionError = String(message || I18n.tr("Copy failed"));
            }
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
        duration: root._animTarget >= 1
            ? Appearance.animation.expressiveDefaultSpatial.duration
            : Animations.durations.small
        easing.type: root._animTarget >= 1
            ? Appearance.animation.expressiveDefaultSpatial.type
            : Appearance.animation.emphasizedAccel.type
        easing.bezierCurve: root._animTarget >= 1
            ? Appearance.animation.expressiveDefaultSpatial.bezierCurve
            : Appearance.animation.emphasizedAccel.bezierCurve
        onFinished: {
            if (root._animTarget >= 1) {
                root.revealProgress = 1;
                root.windowPhase = "open";
                root.focusInput();
            } else {
                root.revealProgress = 0;
                root.windowPhase = "hidden";
                root.visible = false;
                root.resetActionState();
                root.closedAndHidden();
            }
        }
    }

    CompositorBlurRegion {
        id: blurRegion
        targetWindow: root
        backgroundItem: panelBlurAnchor
        blurEnabled: root.visible && root.revealProgress >= 0.99 && PersonalizationConfig.spotlightBlurEnabled
    }

    // Backdrop click to close
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: root.requestClose()
    }

    FocusScope {
        id: panelContainer
        focus: true
        width: Math.min(root.panelWidth, Math.max(320, root.width - NexusStyle.padding.extraLarge))
        height: Math.min(root.panelMaxHeight, Math.max(320, root.height - NexusStyle.padding.extraLarge * 2))
        anchors.centerIn: parent

        opacity: Math.max(0, Math.min(1, root.revealProgress))
        scale: 0.96 + 0.04 * opacity
        transform: Translate {
            y: (1 - panelContainer.opacity) * 14
        }

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
            if (event.key === Qt.Key_Escape) {
                if (root.showClearConfirm)
                    root.showClearConfirm = false;
                else if (root.searchText !== "")
                    root.searchText = "";
                else
                    root.requestClose();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                root.moveSelection(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                root.moveSelection(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.activateAt(listView.currentIndex, shift);
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete && shift) {
                if (root.showClearConfirm)
                    ClipboardService.clear();
                else if (root.filteredEntries.length > 0)
                    root.showClearConfirm = true;
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete) {
                root.deleteAt(listView.currentIndex);
                event.accepted = true;
            }
        }

        // Prevent clicks inside panel from bubbling to backdrop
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
            color: Appearance.applyAlpha(
                Appearance.colors.colLayer0Base,
                PersonalizationConfig.spotlightOpacity >= 0
                    ? PersonalizationConfig.spotlightOpacity
                    : PersonalizationConfig.shellBackgroundOpacity
            )
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: NexusStyle.padding.large
                spacing: NexusStyle.spacing.medium

                // Header bar: icon + title + pill search + mode toggle + clear + close
                RowLayout {
                    Layout.fillWidth: true
                    spacing: NexusStyle.spacing.small

                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: NexusStyle.rounding.full
                        color: Appearance.m3colors.m3surfaceContainerHigh

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: NexusStyle.padding.large
                            anchors.rightMargin: NexusStyle.padding.medium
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
                                    onTextChanged: root.searchText = text
                                }
                            }

                            Rectangle {
                                visible: root.filteredEntries.length > 0
                                implicitWidth: countText.implicitWidth + NexusStyle.padding.medium
                                implicitHeight: 24
                                radius: NexusStyle.rounding.full
                                color: Appearance.colors.colSecondaryContainer

                                StyledText {
                                    id: countText
                                    anchors.centerIn: parent
                                    text: String(root.filteredEntries.length)
                                    font.family: Fonts.ui
                                    font.pixelSize: NexusStyle.font.labelMedium
                                    font.weight: NexusStyle.font.labelMediumWeight
                                    color: Appearance.colors.colOnSecondaryContainer
                                }
                            }

                            IconButton {
                                visible: root.searchText.length > 0
                                controlSize: 28
                                iconSize: NexusStyle.icon.small
                                iconName: "close"
                                tooltipText: I18n.tr("Clear search")
                                onClicked: searchInput.text = ""
                            }
                        }
                    }

                    IconButton {
                        iconName: root.detailsMode ? "view_agenda" : "view_sidebar"
                        selected: root.detailsMode
                        tooltipText: root.detailsMode ? I18n.tr("Compact layout") : I18n.tr("Details layout")
                        onClicked: UiPreferences.setSpotlightClipboardStyle(root.detailsMode ? "default" : "details")
                    }

                    IconButton {
                        visible: !root.showClearConfirm && root.filteredEntries.length > 0
                        iconName: "delete_sweep"
                        tooltipText: I18n.tr("Clear history")
                        onClicked: root.showClearConfirm = true
                    }

                    RowLayout {
                        visible: root.showClearConfirm
                        spacing: NexusStyle.spacing.extraSmall

                        ActionButton {
                            filled: true
                            iconName: "delete_forever"
                            text: I18n.tr("Clear all")
                            onClicked: ClipboardService.clear()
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

                // Body: List + Optional Details Preview Pane
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: NexusStyle.spacing.medium

                    // Left: Caelestia fluid tracking list
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: root.detailsMode ? 1 : 2

                        ListView {
                            id: listView
                            anchors.fill: parent
                            visible: root.available && root.filteredEntries.length > 0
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
                                compactMode: !root.detailsMode
                                hoverEnabled: !root.keyboardNavActive
                                actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied"
                                actionForThis: root.actionEntryId !== "" && root.actionEntryId === String(modelData?.id || "")
                                actionState: root.actionState
                                onHoveredIndex: idx => {
                                    root.keyboardNavActive = false;
                                    listView.currentIndex = idx;
                                }
                                onClicked: keepOpen => {
                                    listView.currentIndex = index;
                                    if (!root.detailsMode)
                                        root.activateAt(index, keepOpen);
                                }
                                onCopyClicked: {
                                    listView.currentIndex = index;
                                    root.activateAt(index, false);
                                }
                                onDeleteClicked: root.deleteAt(index)
                            }
                        }

                        // Unlock mouse hover once pointer actually moves
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            hoverEnabled: root.keyboardNavActive
                            onPositionChanged: root.keyboardNavActive = false
                        }

                        // Empty / Loading / Error state
                        Column {
                            anchors.centerIn: parent
                            spacing: NexusStyle.spacing.small
                            visible: !root.available || root.filteredEntries.length === 0

                            BusyIndicator {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: ClipboardService.loading && root.filteredEntries.length === 0
                                running: visible
                                Material.accent: Appearance.colors.colPrimary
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
                                width: Math.min(340, parent.width - NexusStyle.padding.extraLarge)
                                text: ClipboardService.loading && root.filteredEntries.length === 0
                                    ? I18n.tr("Reading…")
                                    : !root.available
                                      ? (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable"))
                                      : (root.searchText.trim() !== "" ? I18n.tr("No matching results") : I18n.tr("Clipboard history is empty"))
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.bodyMedium
                                color: Appearance.colors.colOnSurfaceVariant
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    // Right: Details preview pane
                    Loader {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1.35
                        visible: root.detailsMode && root.available && root.filteredEntries.length > 0
                        active: visible

                        sourceComponent: ClipboardPreviewPane {
                            entryId: root.selectedEntryId
                            canRestore: ClipboardService.canRestore
                            actionRunning: ClipboardService.actionRunning || root.actionState === "copying" || root.actionState === "copied"
                            actionError: root.actionError || (ClipboardService.lastActionError ? ClipboardService.lastActionError.message : "")
                            onRestoreRequested: root.activateAt(listView.currentIndex, false)
                            onRoutedKey: event => {
                                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                                const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                                if (event.key === Qt.Key_Escape) {
                                    root.requestClose();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.activateAt(listView.currentIndex, shift);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                                    root.moveSelection(1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                                    root.moveSelection(-1);
                                    event.accepted = true;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
