pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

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
    spacing: M3Tokens.spacing.small

    Rectangle {
        Layout.fillWidth: true
        height: M3Tokens.dp(44)
        radius: M3Tokens.shape.full
        color: M3Tokens.color.m3surfaceContainerHigh
        border.width: searchInput.activeFocus ? 1.5 : 1
        border.color: searchInput.activeFocus ? M3Tokens.color.m3primary : M3Tokens.color.m3outlineVariant

        Behavior on border.color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.large
            anchors.rightMargin: M3Tokens.padding.small
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: "content_paste"
                iconSize: M3Tokens.size.iconS
                color: M3Tokens.color.m3primary
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                M3.Label {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInput.text.length === 0
                    text: I18n.tr("Search clipboard history")
                    textFormat: Text.PlainText
                    role: "bodyMedium"
                    color: M3Tokens.color.m3onSurfaceVariant
                    opacity: 0.75
                    elide: Text.ElideRight
                }

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    color: M3Tokens.color.m3onSurface
                    selectionColor: M3Tokens.color.m3primary
                    selectedTextColor: M3Tokens.color.m3onPrimary
                    font.family: M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    renderType: M3Tokens.font.renderType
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
                implicitWidth: countText.implicitWidth + M3Tokens.padding.medium
                implicitHeight: M3Tokens.dp(24)
                radius: M3Tokens.shape.full
                color: M3Tokens.color.m3primaryContainer

                M3.Label {
                    id: countText
                    anchors.centerIn: parent
                    text: String(root.resultCount)
                    textFormat: Text.PlainText
                    role: "labelMedium"
                    color: M3Tokens.color.m3onPrimaryContainer
                }
            }

            M3.IconButton {
                id: clearSearchBtn
                visible: root.searchText.length > 0
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                expandTouchTarget: false
                icon: "close"
                accessibleName: I18n.tr("Clear search")
                onClicked: root.searchEdited("")

                PopupToolTip {
                    extraVisibleCondition: clearSearchBtn.hovered
                    text: I18n.tr("Clear search")
                }
            }
        }
    }

    M3.IconButton {
        id: layoutBtn
        size: "s"
        variant: "tonal"
        toggleable: true
        autoToggle: false
        checked: root.notesMode || root.detailsMode
        icon: root.notesMode ? "dashboard" : (root.detailsMode ? "view_sidebar" : "view_agenda")
        accessibleName: root.notesMode ? I18n.tr("Staggered notes (Ctrl+\\)") : (root.detailsMode ? I18n.tr("Split details (Ctrl+\\)") : I18n.tr("Compact list (Ctrl+\\)"))
        onClicked: root.cycleLayoutRequested()

        PopupToolTip {
            extraVisibleCondition: layoutBtn.hovered
            text: layoutBtn.accessibleName
        }
    }

    M3.IconButton {
        id: clearBtn
        visible: !root.showClearConfirm && ClipboardService.entries.length > 0
        size: "s"
        variant: "standard"
        icon: "delete_sweep"
        accessibleName: I18n.tr("Clear history (Shift+Del)")
        onClicked: root.clearConfirmRequested()

        PopupToolTip {
            extraVisibleCondition: clearBtn.hovered
            text: I18n.tr("Clear history (Shift+Del)")
        }
    }

    RowLayout {
        visible: root.showClearConfirm
        spacing: M3Tokens.spacing.extraSmall

        M3.Button {
            size: "s"
            variant: "filled"
            tone: "error"
            icon: "delete_forever"
            text: (ClipboardService.pins || []).length > 0 ? I18n.tr("Clear unpinned") : I18n.tr("Clear all")
            onClicked: ClipboardService.clear(true)
        }

        M3.IconButton {
            id: cancelClearBtn
            size: "s"
            variant: "standard"
            icon: "close"
            accessibleName: I18n.tr("Cancel")
            onClicked: root.clearCancelRequested()

            PopupToolTip {
                extraVisibleCondition: cancelClearBtn.hovered
                text: I18n.tr("Cancel")
            }
        }
    }

    M3.IconButton {
        id: closeBtn
        visible: !root.showClearConfirm
        size: "s"
        variant: "standard"
        icon: "close"
        accessibleName: I18n.tr("Close")
        onClicked: root.closeRequested()

        PopupToolTip {
            extraVisibleCondition: closeBtn.hovered
            text: I18n.tr("Close")
        }
    }
}
