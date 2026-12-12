pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n

// Fork & Trim from references/caelestia/modules/launcher/Content.qml
// Exact Caelestia layout: ContentList above EdgeSearchBar at bottom.
Item {
    id: root

    required property string mode
    required property string query
    required property var results
    required property int selectedIndex
    required property real maxHeight
    required property real maxWidth
    property bool loading: false

    signal queryEdited(string text)
    signal selectionMoved(int delta)
    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)
    signal accepted
    signal modeCycleRequested(int delta)
    signal modeSelected(string targetMode)
    signal closeRequested

    function focusInput(): void {
        search.forceInputFocus();
    }

    function clearInput(): void {
        search.clear();
    }

    readonly property int padding: NexusStyle.padding.large

    implicitWidth: contentList.implicitWidth + padding * 2
    implicitHeight: search.height + contentList.implicitHeight + padding * 3

    EdgeContentList {
        id: contentList
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: search.top
        anchors.bottomMargin: root.padding
        mode: root.mode
        query: root.query
        results: root.results
        selectedIndex: root.selectedIndex
        maxHeight: Math.max(120, root.maxHeight - search.height - root.padding * 3)
        maxWidth: Math.max(360, root.maxWidth - root.padding * 2)
        loading: root.loading
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
        onRevealRequested: idx => root.revealRequested(idx)
    }

    EdgeSearchBar {
        id: search
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.padding
        modeBadge: root.mode === "wallpapers" ? I18n.tr("Wallpapers")
            : root.mode === "files" ? I18n.tr("Files")
            : root.mode === "commands" ? I18n.tr("Commands") : ""
        placeholderText: root.mode === "wallpapers" ? I18n.tr("Search wallpapers")
            : root.mode === "files" ? I18n.tr("Search files and folders")
            : root.mode === "commands" ? I18n.tr("Run a command")
            : I18n.tr("Search apps, or type \"/\" for commands")

        onEdited: text => {
            if (text !== root.query)
                root.queryEdited(text);
        }
        onAccepted: root.accepted()
        onClearModeRequested: root.modeSelected("apps")
        onKeyRouted: event => {
            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
            if (event.key === Qt.Key_Escape) {
                if (search.text.length > 0)
                    search.clear();
                else if (root.mode !== "apps")
                    root.modeSelected("apps");
                else
                    root.closeRequested();
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                root.selectionMoved(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                root.selectionMoved(1);
                event.accepted = true;
            } else if (root.mode === "wallpapers" && event.key === Qt.Key_Left && !ctrl) {
                root.selectionMoved(-1);
                event.accepted = true;
            } else if (root.mode === "wallpapers" && event.key === Qt.Key_Right && !ctrl) {
                root.selectionMoved(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                root.modeCycleRequested(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && shift)) {
                root.modeCycleRequested(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backspace && search.text.length === 0 && root.mode !== "apps") {
                root.modeSelected("apps");
                event.accepted = true;
            }
        }
    }

    Connections {
        target: root
        function onQueryChanged() {
            if (search.text !== root.query)
                search.text = root.query;
        }
    }
}
