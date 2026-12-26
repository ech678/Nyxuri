import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.legacy

// Header: Expressive search pill + layout cycler + clear confirm + close
RowLayout {
    id: root

    property string searchText: ""
    property int resultCount: 0
    property bool notesMode: false
    property bool detailsMode: false
    property bool showClearConfirm: false

    signal searchEdited(string value)
    signal cycleLayoutRequested
    signal clearConfirmRequested
    signal clearCancelRequested
    signal closeRequested
    signal keyPressed(var event)
    signal altReleased

    function focusSearch(): void {
        searchInput.forceActiveFocus();
    }

    onSearchTextChanged: {
        if (searchInput.text !== searchText)
            searchInput.text = searchText;
    }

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
            M3.ColorAnim {
                speed: M3Motion.fast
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
                    Keys.onPressed: event => root.keyPressed(event)
                    Keys.onReleased: event => {
                        if (event.key === Qt.Key_Alt)
                            root.altReleased();
                    }
                    onTextChanged: {
                        if (root.searchText !== text)
                            root.searchEdited(text);
                    }
                }
            }

            Rectangle {
                visible: root.resultCount > 0
                implicitWidth: countText.implicitWidth + NexusStyle.padding.medium
                implicitHeight: 24
                radius: NexusStyle.rounding.full
                color: Appearance.colors.colPrimaryContainer

                StyledText {
                    id: countText
                    anchors.centerIn: parent
                    text: String(root.resultCount)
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
                onClicked: root.searchEdited("")
            }
        }
    }

    IconButton {
        iconName: root.notesMode ? "dashboard" : (root.detailsMode ? "view_sidebar" : "view_agenda")
        selected: root.notesMode || root.detailsMode
        tooltipText: root.notesMode ? I18n.tr("Staggered notes (Ctrl+\\)") : (root.detailsMode ? I18n.tr("Split details (Ctrl+\\)") : I18n.tr("Compact list (Ctrl+\\)"))
        onClicked: root.cycleLayoutRequested()
    }

    IconButton {
        visible: !root.showClearConfirm && ClipboardService.entries.length > 0
        iconName: "delete_sweep"
        tooltipText: I18n.tr("Clear history (Shift+Del)")
        onClicked: root.clearConfirmRequested()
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
            onClicked: root.clearCancelRequested()
        }
    }

    IconButton {
        visible: !root.showClearConfirm
        iconName: "close"
        tooltipText: I18n.tr("Close")
        onClicked: root.closeRequested()
    }
}
