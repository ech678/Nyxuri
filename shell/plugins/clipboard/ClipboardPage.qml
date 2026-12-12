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
    }

    Component.onCompleted: ClipboardService.loadHistoryConfig()

    readonly property var clipboardLayoutOptions: [
        {
            "label": I18n.tr("Default"),
            "value": "default"
        },
        {
            "label": I18n.tr("Details"),
            "value": "details"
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
            icon: "view_sidebar"
            label: I18n.tr("Layout")
            model: root.clipboardLayoutOptions
            currentValue: UiPreferences.spotlightClipboardStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSpotlightClipboardStyle(value)
        }

        PreferenceStepper {
            id: historyLimitStepper

            last: true
            label: I18n.tr("History limit")
            subtext: I18n.tr("Oldest items are removed when new content is saved.")
            from: 50
            to: 750
            stepSize: 50
            value: ClipboardService.historyLimit
            enabled: ClipboardService.historyConfigLoaded
            busy: ClipboardService.historyConfigBusy
            onMoved: value => ClipboardService.setHistoryLimit(value)
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ClipboardService.historyConfigError !== null
            tone: "error"
            message: ClipboardService.historyConfigError ? ClipboardService.historyConfigError.message : ""
        }
    }
}
