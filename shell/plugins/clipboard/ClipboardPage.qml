import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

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

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: NexusStyle.padding.extraSmall / 2

        PreferenceHeader {
            first: true
            text: I18n.tr("Clipboard")
        }

        PreferenceSelect {
            id: clipboardStylePicker

            first: true
            icon: "dashboard"
            label: I18n.tr("Layout")
            model: root.clipboardLayoutOptions
            currentValue: UiPreferences.spotlightClipboardStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSpotlightClipboardStyle(value)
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

        PreferenceInfo {
            last: true
            icon: ClipboardService.watcherRunning ? "check_circle" : "warning"
            iconColor: ClipboardService.watcherRunning ? Appearance.colors.colPrimary : Appearance.colors.colError
            label: I18n.tr("Clipboard watcher")
            subtext: {
                const deps = ClipboardService.dependencies || {};
                const ok = "✓";
                const no = "✗";
                return "cliphist " + (deps.cliphist ? ok : no)
                    + " · wl-copy " + (deps.wlCopy ? ok : no)
                    + " · wl-paste " + (deps.wlPaste ? ok : no)
                    + " · " + I18n.tr("paste") + " " + (ClipboardService.canPaste ? ok : no);
            }
            value: ClipboardService.watcherRunning ? I18n.tr("Active") : I18n.tr("Inactive")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ClipboardService.historyConfigError !== null || !ClipboardService.available
            tone: "error"
            message: ClipboardService.historyConfigError
                ? ClipboardService.historyConfigError.message
                : (ClipboardService.error ? ClipboardService.error.message : I18n.tr("Clipboard history is unavailable"))
        }

        PreferenceCollapsibleGroup {
            title: I18n.tr("Keyboard shortcuts")
            subtitle: I18n.tr("Right-click any item to view and trigger actions.")
            icon: "keyboard"
            expanded: false

            PreferenceInfo {
                label: I18n.tr("Paste")
                value: "Enter"
            }

            PreferenceInfo {
                label: I18n.tr("Paste plain text")
                value: "Ctrl + Shift + V"
            }

            PreferenceInfo {
                label: I18n.tr("Copy & keep open")
                value: "Shift + Enter"
            }

            PreferenceInfo {
                label: I18n.tr("Quick preview")
                value: "Space"
            }

            PreferenceInfo {
                label: I18n.tr("Quick paste")
                value: "Alt + 1–9"
            }

            PreferenceInfo {
                label: I18n.tr("Pin / Unpin")
                value: "Ctrl + P"
            }

            PreferenceInfo {
                label: I18n.tr("Plain text")
                value: "Ctrl + Shift + C"
            }

            PreferenceInfo {
                label: I18n.tr("Switch category")
                value: I18n.tr("Tab (List & Details)")
            }

            PreferenceInfo {
                label: I18n.tr("Delete")
                value: "Del"
            }

            PreferenceInfo {
                label: I18n.tr("Undo delete")
                value: "Ctrl + Z"
            }

            PreferenceInfo {
                last: true
                label: I18n.tr("Switch layout")
                value: "Ctrl + \\"
            }
        }
    }
}
