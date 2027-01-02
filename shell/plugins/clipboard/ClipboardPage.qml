pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.input
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("clipboard")
    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    function closeChildWindows() {
        clipboardStylePicker.closeMenu();
        clipboardPastePicker.closeMenu();
        clipboardOrderPicker.closeMenu();
    }

    Component.onCompleted: ClipboardService.loadHistoryConfig()

    readonly property var clipboardLayoutOptions: [
        {
            "label": I18n.tr("Staggered notes"),
            "value": "notes"
        },
        {
            "label": I18n.tr("Split details"),
            "value": "details"
        },
        {
            "label": I18n.tr("Compact list"),
            "value": "default"
        }
    ]

    readonly property var clipboardPasteOptions: [
        {
            "label": I18n.tr("Auto (App-aware)"),
            "value": "auto"
        },
        {
            "label": "Ctrl + V",
            "value": "ctrl_v"
        },
        {
            "label": "Ctrl + Shift + V",
            "value": "ctrl_shift_v"
        },
        {
            "label": "Shift + Insert",
            "value": "shift_insert"
        }
    ]

    readonly property var clipboardOrderOptions: [
        {
            "label": I18n.tr("Keep original order"),
            "value": "keep"
        },
        {
            "label": I18n.tr("Move to top"),
            "value": "promote"
        }
    ]

    readonly property var shortcutItems: [
        {
            "label": I18n.tr("Paste"),
            "keys": "Enter"
        },
        {
            "label": I18n.tr("Paste plain text"),
            "keys": "Ctrl + Shift + V"
        },
        {
            "label": I18n.tr("Copy & keep open"),
            "keys": "Shift + Enter"
        },
        {
            "label": I18n.tr("Quick preview"),
            "keys": "Space"
        },
        {
            "label": I18n.tr("Quick paste"),
            "keys": "Alt + 1–9"
        },
        {
            "label": I18n.tr("Pin / Unpin"),
            "keys": "Ctrl + P"
        },
        {
            "label": I18n.tr("Plain text"),
            "keys": "Ctrl + Shift + C"
        },
        {
            "label": I18n.tr("Switch category"),
            "keys": I18n.tr("Tab (List & Details)")
        },
        {
            "label": I18n.tr("Delete"),
            "keys": "Del"
        },
        {
            "label": I18n.tr("Undo delete"),
            "keys": "Ctrl + Z"
        },
        {
            "label": I18n.tr("Switch layout"),
            "keys": "Ctrl + \\"
        }
    ]

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
            visible: ClipboardService.historyConfigError !== null || !ClipboardService.available
            tone: "error"
            message: ClipboardService.historyConfigError ? ClipboardService.historyConfigError.message : (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable"))
        }

        // 1. Behavior & layout
        PreferenceHeader {
            first: true
            text: I18n.tr("Behavior & layout")
        }

        PreferenceGroup {
            PreferenceSelect {
                id: clipboardStylePicker

                icon: "dashboard"
                label: I18n.tr("Layout")
                model: root.clipboardLayoutOptions
                currentValue: UiPreferences.spotlightClipboardStyle
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setSpotlightClipboardStyle(value)

                SettingsSearchAnchor {
                    target: clipboardStylePicker
                    anchorId: "clipboard.section.behavior"
                }
            }

            PreferenceSelect {
                id: clipboardPastePicker

                icon: "content_paste"
                label: I18n.tr("Paste shortcut")
                model: root.clipboardPasteOptions
                currentValue: UiPreferences.clipboardAutoPasteMode
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setClipboardAutoPasteMode(value)
            }

            PreferenceSelect {
                id: clipboardOrderPicker

                icon: "swap_vert"
                label: I18n.tr("Order after use")
                model: root.clipboardOrderOptions
                currentValue: UiPreferences.clipboardOrderOnUse
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setClipboardOrderOnUse(value)
            }

            PreferenceStepper {
                id: historyLimitStepper

                label: I18n.tr("History limit")
                subtext: I18n.tr("Oldest items are removed when new content is saved.")
                from: 50
                to: 500
                stepSize: 50
                value: ClipboardService.historyLimit
                enabled: ClipboardService.historyConfigLoaded
                busy: ClipboardService.historyConfigBusy
                onMoved: value => ClipboardService.setHistoryLimit(value)
            }
        }

        // 2. Surface appearance
        PreferenceHeader {
            text: I18n.tr("Appearance")
            showReset: PersonalizationConfig.clipboardOpacity >= 0 || (CompositorDriver.supportsBlurRegions && !PersonalizationConfig.clipboardBlurEnabled)
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                PersonalizationConfig.setClipboardOpacity(-1, true);
                if (CompositorDriver.supportsBlurRegions)
                    PersonalizationConfig.setClipboardBlurEnabled(true);
            }
        }

        PreferenceGroup {
            PreferenceToggle {
                id: clipboardOpacityFollow

                icon: "opacity"
                text: I18n.tr("Follow theme opacity")
                checked: PersonalizationConfig.clipboardOpacity < 0
                modified: PersonalizationConfig.clipboardOpacity >= 0
                onToggled: checked => PersonalizationConfig.setClipboardOpacity(checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
                onResetRequested: PersonalizationConfig.setClipboardOpacity(-1, true)

                SettingsSearchAnchor {
                    target: clipboardOpacityFollow
                    anchorId: "clipboard.section.appearance"
                }
            }

            PreferenceSlider {
                visible: PersonalizationConfig.clipboardOpacity >= 0
                icon: "tonality"
                label: I18n.tr("Clipboard opacity")
                valueLabel: Math.round(Math.max(0, PersonalizationConfig.clipboardOpacity) * 100) + " %"
                value: Math.round(Math.max(0, PersonalizationConfig.clipboardOpacity) * 100)
                from: 0
                to: 100
                stepSize: 5
                modified: PersonalizationConfig.clipboardOpacity >= 0
                onMoved: value => PersonalizationConfig.setClipboardOpacity(Math.round(value) / 100, false)
                onCommitted: value => PersonalizationConfig.setClipboardOpacity(Math.round(value) / 100, true)
                onResetRequested: PersonalizationConfig.setClipboardOpacity(-1, true)
            }

            PreferenceToggle {
                visible: CompositorDriver.supportsBlurRegions
                icon: "blur_on"
                text: I18n.tr("Background blur")
                subtext: BlurService.enabled ? "" : I18n.tr("Enable background blur in Theme first")
                enabled: BlurService.enabled
                checked: PersonalizationConfig.clipboardBlurEnabled
                modified: !PersonalizationConfig.clipboardBlurEnabled
                onToggled: PersonalizationConfig.setClipboardBlurEnabled(checked)
                onResetRequested: PersonalizationConfig.setClipboardBlurEnabled(true)
            }
        }

        // 3. Service status
        PreferenceHeader {
            text: I18n.tr("Status")
        }

        PreferenceGroup {
            PreferenceInfo {
                id: watcherRow

                icon: ClipboardService.watcherRunning ? "check_circle" : "warning"
                iconColor: ClipboardService.watcherRunning ? M3Tokens.color.m3primary : M3Tokens.color.m3error
                label: I18n.tr("Clipboard watcher")
                subtext: {
                    const deps = ClipboardService.dependencies || {};
                    const ok = "✓";
                    const no = "✗";
                    return "cliphist " + (deps.cliphist ? ok : no) + " · wl-copy " + (deps.wlCopy ? ok : no) + " · wl-paste " + (deps.wlPaste ? ok : no) + " · " + I18n.tr("paste") + " " + (ClipboardService.canPaste ? ok : no);
                }
                value: ClipboardService.watcherRunning ? I18n.tr("Active") : I18n.tr("Inactive")

                SettingsSearchAnchor {
                    target: watcherRow
                    anchorId: "clipboard.section.status"
                }
            }
        }

        // 3. Compact 2-column keyboard shortcut cheat-sheet
        PreferenceCollapsibleGroup {
            title: I18n.tr("Keyboard shortcuts")
            subtitle: I18n.tr("Right-click any item to view and trigger actions.")
            icon: "keyboard"
            expanded: false

            bodyComponent: Component {
                PreferenceGroup {
                    connectTop: false

                    ConnectedRect {
                        Layout.fillWidth: true
                        implicitHeight: shortcutGrid.implicitHeight + M3Tokens.padding.medium * 2

                        GridLayout {
                            id: shortcutGrid

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.largeIncreased
                            anchors.rightMargin: M3Tokens.padding.largeIncreased
                            columns: width < M3Tokens.dp(460) ? 1 : 2
                            columnSpacing: M3Tokens.spacing.large
                            rowSpacing: M3Tokens.spacing.small

                            Repeater {
                                model: root.shortcutItems

                                delegate: RowLayout {
                                    required property var modelData

                                    Layout.fillWidth: true
                                    spacing: M3Tokens.spacing.small

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: modelData.label
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        text: modelData.keys
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
