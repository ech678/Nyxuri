pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Desktop Cards tab: pure M3.ButtonGroup layout & anchor presets (zero legacy
// controls or old style tokens), grid toggles gated on free mode, and
// 2-column system cards toggle grid.
ColumnLayout {
    id: root

    readonly property bool isFreeMode: SystemCardService.globalDesktopLayoutMode === "free"

    readonly property var layoutModeOptions: [
        {
            "value": "free",
            "label": I18n.tr("Free drag")
        },
        {
            "value": "leastBusy",
            "label": I18n.tr("Least busy")
        },
        {
            "value": "mostBusy",
            "label": I18n.tr("Most busy")
        }
    ]

    readonly property var placementOptions: [
        {
            "value": "screenTopLeft",
            "label": I18n.tr("Top left")
        },
        {
            "value": "screenTopRight",
            "label": I18n.tr("Top right")
        },
        {
            "value": "screenBottomLeft",
            "label": I18n.tr("Bottom left")
        },
        {
            "value": "screenBottomRight",
            "label": I18n.tr("Bottom right")
        },
        {
            "value": "screenCenter",
            "label": I18n.tr("Center")
        }
    ]

    function indexIn(list, value) {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Desktop card layout")
    }

    PreferenceGroup {
        ConnectedRect {
            id: layoutBlock

            Layout.fillWidth: true
            implicitHeight: layoutColumn.implicitHeight + M3Tokens.padding.medium * 2

            SettingsSearchAnchor {
                id: searchAnchor1
                target: layoutBlock
                anchorId: "sidebar.section.desktop-card-layout"
            }

            ColumnLayout {
                id: layoutColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                M3.ButtonGroup {
                    Layout.fillWidth: true
                    variant: "connected"
                    size: "s"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: false
                    model: root.layoutModeOptions
                    selectedIndex: root.indexIn(root.layoutModeOptions, SystemCardService.globalDesktopLayoutMode)
                    onItemClicked: idx => SystemCardService.setGlobalDesktopLayoutMode(root.layoutModeOptions[idx].value)
                }

                M3.ButtonGroup {
                    Layout.fillWidth: true
                    variant: "connected"
                    size: "s"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: false
                    model: root.placementOptions
                    selectedIndex: root.indexIn(root.placementOptions, SystemCardService.globalDesktopLayoutMode)
                    onItemClicked: idx => SystemCardService.setGlobalDesktopLayoutMode(root.placementOptions[idx].value)
                }
            }
        }

        PreferenceToggle {
            icon: "grid_on"
            enabled: root.isFreeMode
            text: I18n.tr("Snap desktop cards to grid")
            subtext: root.isFreeMode ? "" : I18n.tr("Only applies in Free drag mode")
            checked: PersonalizationConfig.desktopCardGridSnapEnabled
            modified: !PersonalizationConfig.desktopCardGridSnapEnabled
            onToggled: PersonalizationConfig.setDesktopCardGridSnapEnabled(checked)
            onResetRequested: PersonalizationConfig.setDesktopCardGridSnapEnabled(true)
        }

        PreferenceToggle {
            icon: "grid_4x4"
            enabled: root.isFreeMode
            text: I18n.tr("Show desktop grid while dragging")
            subtext: root.isFreeMode ? "" : I18n.tr("Only applies in Free drag mode")
            checked: PersonalizationConfig.desktopCardGridVisibleWhileDragging
            modified: !PersonalizationConfig.desktopCardGridVisibleWhileDragging
            onToggled: PersonalizationConfig.setDesktopCardGridVisibleWhileDragging(checked)
            onResetRequested: PersonalizationConfig.setDesktopCardGridVisibleWhileDragging(true)
        }
    }

    PreferenceHeader {
        text: I18n.tr("System cards")
    }

    GridLayout {
        id: cardGrid

        Layout.fillWidth: true
        columns: width < M3Tokens.dp(460) ? 1 : 2
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.small

        SettingsSearchAnchor {
            id: searchAnchor3
            target: cardGrid
            anchorId: "sidebar.section.system-cards"
        }

        Repeater {
            model: SystemCardService.cardIds

            delegate: PreferenceToggle {
                id: cardToggle

                required property string modelData

                first: true
                last: true
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: SystemCardService.cardName(cardToggle.modelData)
                subtext: {
                    const cards = SystemCardService.cards;
                    const state = cards ? cards[cardToggle.modelData] : null;
                    return state && state.container === "desktop" ? I18n.tr("Desktop") : I18n.tr("Sidebar");
                }
                checked: {
                    const cards = SystemCardService.cards;
                    const state = cards ? cards[cardToggle.modelData] : null;
                    return state ? state.enabled : true;
                }
                onToggled: SystemCardService.setCardEnabled(cardToggle.modelData, checked)
            }
        }
    }
}
