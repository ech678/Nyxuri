pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

// 3. Empty / Loading / Error State
Column {
    id: root

    property bool available: false
    property int resultCount: 0
    property string searchText: ""
    property string activeCategory: "all"
    property real windowWidth: 0

    anchors.centerIn: parent
    spacing: M3Tokens.spacing.small
    visible: !root.available || root.resultCount === 0

    M3.LoadingIndicator {
        anchors.horizontalCenter: parent.horizontalCenter
        size: M3Tokens.size.iconXL
        contained: false
        visible: ClipboardService.loading && root.resultCount === 0
        running: visible
    }

    MaterialSymbol {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !(ClipboardService.loading && root.resultCount === 0)
        text: !root.available ? "content_paste_off" : "search_off"
        iconSize: M3Tokens.size.iconL
        color: M3Tokens.color.m3onSurfaceVariant
    }

    M3.Label {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(360, root.windowWidth - M3Tokens.padding.extraLarge)
        text: ClipboardService.loading && root.resultCount === 0 ? I18n.tr("Reading…") : !root.available ? (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable")) : (root.searchText.trim() !== "" || root.activeCategory !== "all" ? I18n.tr("No matching results") : I18n.tr("Clipboard history is empty"))
        textFormat: Text.PlainText
        role: "bodyMedium"
        color: M3Tokens.color.m3onSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
}
