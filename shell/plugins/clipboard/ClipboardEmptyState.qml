import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

// 3. Empty / Loading / Error State
Column {
    id: root

    property bool available: false
    property int resultCount: 0
    property string searchText: ""
    property string activeCategory: "all"
    property real windowWidth: 0

    anchors.centerIn: parent
    spacing: NexusStyle.spacing.small
    visible: !root.available || root.resultCount === 0

    MaterialLoadingIndicator {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: ClipboardService.loading && root.resultCount === 0
        running: visible
    }

    MaterialSymbol {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: !(ClipboardService.loading && root.resultCount === 0)
        text: !root.available ? "content_paste_off" : "search_off"
        iconSize: NexusStyle.icon.large
        color: Appearance.colors.colOnSurfaceVariant
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(360, root.windowWidth - NexusStyle.padding.extraLarge)
        text: ClipboardService.loading && root.resultCount === 0 ? I18n.tr("Reading…") : !root.available ? (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable")) : (root.searchText.trim() !== "" || root.activeCategory !== "all" ? I18n.tr("No matching results") : I18n.tr("Clipboard history is empty"))
        textFormat: Text.PlainText
        font.family: Fonts.ui
        font.pixelSize: NexusStyle.font.bodyMedium
        color: Appearance.colors.colOnSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
}
