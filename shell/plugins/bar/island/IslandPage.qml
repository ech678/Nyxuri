pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.input
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "../options"

// Island page shell (pure M3 Expressive): overview renders as a NexusPageBase
// over shared preference atoms; horizontal-clock subpage loads through the
// routed Loader with its own back arrow.
Item {
    id: root

    readonly property bool rendersPageTitle: true

    signal backRequested

    property int searchRequestSerial: -1
    readonly property var searchLeaf: currentSection === "overview" ? overviewPage.flickable : pageLoader.item ? (pageLoader.item.searchLeaf || pageLoader.item) : root

    function openSearchPath(path, serial) {
        const section = path.length ? path[0] : "overview";
        if (searchRequestSerial !== serial) {
            searchRequestSerial = serial;
            root.currentSection = section;
        }
        if (root.currentSection !== section)
            return "cancelled";
        if (section === "overview")
            return "ready";
        if (!(pageLoader.status === Loader.Ready) || !pageLoader.item)
            return "loading";
        return typeof pageLoader.item.openSearchPath === "function" ? pageLoader.item.openSearchPath(path.slice(1), serial) : "ready";
    }

    property var parentModal: null
    property string editingDirectoryKey: ""
    property var editingDirectoryField: null

    function directoryValue(key) {
        return String(UiPreferences[key] || "");
    }

    function saveDirectory(key, value, field) {
        UiPreferences.setRecordingDirectory(key, value);
        if (field)
            field.text = root.directoryValue(key);
    }

    function openDirectoryPicker(key, field) {
        root.saveDirectory(key, field.text, field);
        root.editingDirectoryKey = key;
        root.editingDirectoryField = field;
        directoryPicker.openAt(root.directoryValue(key));
    }

    onCurrentSectionChanged: {
        if (SettingsSearch.searchTarget && !SettingsSearch.applyingSearch && searchRequestSerial === SettingsSearch.searchSerial)
            SettingsSearch.cancelSearch();
        SettingsSearch.retrySearch();
    }

    property string currentSection: "overview"

    function openSection(section) {
        root.currentSection = String(section || "overview");
    }

    function showOverview() {
        root.currentSection = "overview";
    }

    function closeChildWindows() {
        root.showOverview();
        directoryPicker.dismiss();
    }

    NexusPageBase {
        id: overviewPage

        anchors.fill: parent
        visible: root.currentSection === "overview"
        isSubPage: true
        title: SpotlightCatalog.title("bar.island")
        onBackRequested: root.backRequested()

        Item {
            id: overviewContent

            width: parent.width
            implicitHeight: overviewColumn.implicitHeight

            ColumnLayout {
                id: overviewColumn

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: overviewPage.cappedWidth
                spacing: M3Tokens.dp(2)

                IslandCoreSection {
                    Layout.fillWidth: true
                    standaloneMode: true
                }

                PreferenceHeader {
                    visible: KeyboardIndicators.ready
                    text: I18n.tr("Keyboard indicators")
                }

                PreferenceGroup {
                    visible: KeyboardIndicators.ready

                    PreferenceToggle {
                        id: popupMasterToggle

                        icon: "notifications"
                        text: I18n.tr("Show popup notifications")
                        checked: PersonalizationConfig.keyboardShowPopup
                        onToggled: PersonalizationConfig.setKeyboardShowPopup(checked)

                        SettingsSearchAnchor {
                            id: searchAnchor1
                            target: popupMasterToggle
                            anchorId: "bar.island.section.keyboard-indicators"
                        }
                    }

                    PreferenceToggle {
                        icon: "keyboard"
                        enabled: PersonalizationConfig.keyboardShowPopup
                        text: I18n.tr("Layout changes")
                        checked: PersonalizationConfig.keyboardPopupLayout
                        onToggled: PersonalizationConfig.setKeyboardPopupLayout(checked)
                    }

                    PreferenceToggle {
                        icon: "keyboard_capslock"
                        enabled: PersonalizationConfig.keyboardShowPopup
                        text: I18n.tr("Caps Lock changes")
                        checked: PersonalizationConfig.keyboardPopupCaps
                        onToggled: PersonalizationConfig.setKeyboardPopupCaps(checked)
                    }

                    PreferenceToggle {
                        icon: "pin"
                        enabled: PersonalizationConfig.keyboardShowPopup
                        text: I18n.tr("Num Lock changes")
                        checked: PersonalizationConfig.keyboardPopupNum
                        onToggled: PersonalizationConfig.setKeyboardPopupNum(checked)
                    }
                }

                // Horizontal clock (preview preserved)
                PreferenceHeader {
                    text: I18n.tr("Horizontal clock")
                }

                PreferenceGroup {
                    ConnectedRect {
                        id: clockPreviewCard

                        Layout.fillWidth: true
                        implicitHeight: clockPreview.implicitHeight + M3Tokens.padding.medium * 2

                        HorizontalClockPreview {
                            id: clockPreview

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.small
                            anchors.rightMargin: M3Tokens.padding.small
                            implicitHeight: Math.max(M3Tokens.dp(42), width * 42 / 220)
                        }

                        SettingsSearchAnchor {
                            id: searchAnchor2
                            target: clockPreviewCard
                            anchorId: "bar.island.section.horizontal-clock"
                        }
                    }

                    PreferenceToggle {
                        icon: "event_busy"
                        text: I18n.tr("Hide date")
                        checked: PersonalizationConfig.islandHideDate
                        onToggled: PersonalizationConfig.setIslandHideDate(checked)
                    }

                    PreferenceAction {
                        icon: "tune"
                        text: I18n.tr("Horizontal clock style")
                        subtext: I18n.tr("Font, digit positions, and colors")
                        onClicked: root.openSection("island-clock")
                    }
                }

                PreferenceHeader {
                    text: I18n.tr("Recording")
                }

                PreferenceGroup {
                    ConnectedRect {
                        id: recordingCard

                        Layout.fillWidth: true
                        implicitHeight: recordingColumn.implicitHeight + M3Tokens.padding.medium * 2

                        ColumnLayout {
                            id: recordingColumn

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.largeIncreased
                            anchors.rightMargin: M3Tokens.padding.largeIncreased
                            spacing: M3Tokens.spacing.medium

                            RecordingDirectoryField {
                                settingTitle: I18n.tr("Video recording")
                                settingKey: "recordingVideoDirectory"
                                value: UiPreferences.recordingVideoDirectory
                            }

                            RecordingDirectoryField {
                                settingTitle: I18n.tr("GIF recording")
                                settingKey: "recordingGifDirectory"
                                value: UiPreferences.recordingGifDirectory
                            }

                            RecordingDirectoryField {
                                settingTitle: I18n.tr("Microphone recording")
                                settingKey: "recordingMicrophoneDirectory"
                                value: UiPreferences.recordingMicrophoneDirectory
                            }

                            RecordingDirectoryField {
                                settingTitle: I18n.tr("System audio recording")
                                settingKey: "recordingSystemAudioDirectory"
                                value: UiPreferences.recordingSystemAudioDirectory
                            }
                        }

                        SettingsSearchAnchor {
                            id: recordingSearchAnchor
                            target: recordingCard
                            anchorId: "bar.island.section.recording"
                        }
                    }
                }
            }
        }
    }

    FilePickerWindow {
        id: directoryPicker

        parentModal: root.parentModal
        requiresParentWindow: true
        selectionMode: FilePickerWindow.Folders
        allowCurrentFolderSelection: true
        dialogTitle: I18n.tr("Save location")
        description: root.editingDirectoryField ? root.editingDirectoryField.settingTitle : ""
        nameFilters: []
        windowIconName: "folder_open"
        emptyStateText: I18n.tr("This folder is empty")
        selectionPrompt: I18n.tr("Choose folder")
        acceptLabel: I18n.tr("Choose")
        formatSummary: I18n.tr("Choose the current folder or a selected subfolder")
        onAccepted: function (path, isDirectory) {
            if (isDirectory && root.editingDirectoryKey !== "")
                root.saveDirectory(root.editingDirectoryKey, path, root.editingDirectoryField);
            root.editingDirectoryKey = "";
            root.editingDirectoryField = null;
        }
        onRejected: {
            root.editingDirectoryKey = "";
            root.editingDirectoryField = null;
        }
    }

    component RecordingDirectoryField: ColumnLayout {
        id: directorySetting

        property string settingTitle: ""
        property string settingKey: ""
        property string value: ""

        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        M3.Label {
            Layout.fillWidth: true
            role: "bodyMedium"
            color: M3Tokens.color.m3onSurface
            text: directorySetting.settingTitle
            elide: Text.ElideRight
        }

        M3.TextField {
            id: directoryField

            Layout.fillWidth: true
            variant: "filled"
            label: I18n.tr("Save location")
            text: directorySetting.value
            trailingIcon: "folder_open"
            trailingClickable: true
            onTrailingClicked: root.openDirectoryPicker(directorySetting.settingKey, directoryField)
            onAccepted: root.saveDirectory(directorySetting.settingKey, text, directoryField)
            onEditingFinished: root.saveDirectory(directorySetting.settingKey, text, directoryField)
        }
    }

    Loader {
        id: pageLoader

        onLoaded: {
            SettingsSearch.retrySearch();
            if (item && "parentModal" in item)
                item.parentModal = Qt.binding(() => root.parentModal);
            if (item && item.backRequested !== undefined)
                item.backRequested.connect(root.showOverview);
        }

        anchors.fill: parent
        visible: root.currentSection !== "overview"
        source: {
            const route = SpotlightCatalog.route("bar." + root.currentSection);
            return route && route.sourceUrl ? route.sourceUrl : "";
        }
    }
}
