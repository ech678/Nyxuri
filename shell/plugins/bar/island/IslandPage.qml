pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Island page shell (T3 M4 + B8.4): overview renders as a NexusPageBase over
// the M1 atom suite; the horizontal-clock subpage loads through the routed
// Loader and renders its own subpage title + back arrow. B8.4 retired the
// zero-consumer style/overlay/position/mouse/media/keyhole controls; what is
// left is the component gate, the optional idle satellite, the keyboard OSD
// toggles (now wired to KeyboardIndicators) and the horizontal clock editor.
Item {
    id: root

    readonly property bool rendersPageTitle: true

    // B1 tab merge: the island rides the Bar tab as a subpage, so the
    // scaffold's back arrow (isSubPage) must reach the hosting page through
    // this re-exposed signal — GeneralBarPage connects it to its overview.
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

                readonly property bool lyricsAnyEnabled: PersonalizationConfig.islandShowLyrics || (PersonalizationConfig.islandShowMediaFace && PersonalizationConfig.lyricMediaFaceEnabled)

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: overviewPage.cappedWidth
                spacing: NexusStyle.padding.extraSmall / 2

                // Island visibility & idle satellite
                PreferenceHeader {
                    first: true
                    text: I18n.tr("Island")
                }

                PreferenceToggle {
                    id: enabledToggle

                    first: true
                    text: I18n.tr("Show Island")
                    checked: PersonalizationConfig.islandInLayout
                    onToggled: PersonalizationConfig.setIslandInLayout(checked)

                    SettingsSearchAnchor {
                        id: searchAnchor0
                        target: enabledToggle
                        anchorId: "bar.island.section.island-style"
                    }
                }

                PreferenceToggle {
                    text: I18n.tr("Show avatar")
                    checked: PersonalizationConfig.islandShowAvatar
                    onToggled: PersonalizationConfig.setIslandShowAvatar(checked)
                }

                PreferenceSelect {
                    last: true
                    label: I18n.tr("Satellite")
                    model: PersonalizationConfig.islandSatelliteOptions
                    currentValue: PersonalizationConfig.islandSatellite
                    inputRegionService: PopupInputRegionService
                    onSelected: value => PersonalizationConfig.setIslandSatellite(String(value))
                }

                // B-10: the island media face's end4 control set.
                PreferenceHeader {
                    text: I18n.tr("Media")
                }

                PreferenceToggle {
                    first: true
                    last: !PersonalizationConfig.islandShowMediaFace
                    text: I18n.tr("Show media face")
                    checked: PersonalizationConfig.islandShowMediaFace
                    onToggled: PersonalizationConfig.setIslandShowMediaFace(checked)
                }

                PreferenceToggle {
                    visible: PersonalizationConfig.islandShowMediaFace
                    text: I18n.tr("Show media controls")
                    checked: PersonalizationConfig.islandShowMediaControls
                    onToggled: PersonalizationConfig.setIslandShowMediaControls(checked)
                }

                PreferenceSelect {
                    visible: PersonalizationConfig.islandShowMediaFace
                    last: true
                    label: I18n.tr("Visualizer")
                    model: PersonalizationConfig.islandVisualizerStyleOptions
                    currentValue: PersonalizationConfig.islandVisualizerStyle
                    inputRegionService: PopupInputRegionService
                    onSelected: value => PersonalizationConfig.setIslandVisualizerStyle(String(value))
                }

                // Shared bar/island MPRIS player filter ([bar.media]).
                Loader {
                    Layout.fillWidth: true
                    visible: PersonalizationConfig.islandShowMediaFace
                    source: Qt.resolvedUrl("../options/BarMediaFilterSection.qml")
                }

                PreferenceHeader {
                    text: I18n.tr("Lyrics")
                }

                PreferenceToggle {
                    first: true
                    last: !PersonalizationConfig.islandShowMediaFace && !overviewColumn.lyricsAnyEnabled
                    text: I18n.tr("Show lyrics in island")
                    checked: PersonalizationConfig.islandShowLyrics
                    onToggled: PersonalizationConfig.setIslandShowLyrics(checked)
                }

                PreferenceToggle {
                    visible: PersonalizationConfig.islandShowMediaFace
                    last: !overviewColumn.lyricsAnyEnabled
                    text: I18n.tr("Show lyric line in media face")
                    checked: PersonalizationConfig.lyricMediaFaceEnabled
                    onToggled: PersonalizationConfig.setLyricMediaFaceEnabled(checked)
                }

                PreferenceSelect {
                    visible: overviewColumn.lyricsAnyEnabled
                    label: I18n.tr("Lyrics source")
                    model: PersonalizationConfig.lyricSources
                    currentValue: PersonalizationConfig.lyricSource
                    inputRegionService: PopupInputRegionService
                    onSelected: value => PersonalizationConfig.setLyricSource(String(value))
                }

                PreferenceToggle {
                    visible: overviewColumn.lyricsAnyEnabled
                    text: I18n.tr("Show translation")
                    checked: PersonalizationConfig.lyricShowTranslation
                    onToggled: PersonalizationConfig.setLyricShowTranslation(checked)
                }

                PreferenceToggle {
                    visible: overviewColumn.lyricsAnyEnabled
                    text: I18n.tr("Tint lyrics with album art")
                    checked: PersonalizationConfig.lyricAlbumArtTint
                    onToggled: PersonalizationConfig.setLyricAlbumArtTint(checked)
                }

                PreferenceSlider {
                    visible: overviewColumn.lyricsAnyEnabled
                    label: I18n.tr("Lyrics offset")
                    value: PersonalizationConfig.lyricOffsetMs
                    valueLabel: Math.round(PersonalizationConfig.lyricOffsetMs) + " ms"
                    from: PersonalizationConfig.lyricOffsetMinMs
                    to: PersonalizationConfig.lyricOffsetMaxMs
                    stepSize: 100
                    modified: PersonalizationConfig.lyricOffsetMs !== 0
                    onMoved: value => PersonalizationConfig.setLyricOffsetMs(Math.round(value))
                }

                PreferenceSlider {
                    visible: overviewColumn.lyricsAnyEnabled
                    label: I18n.tr("Lyrics font size")
                    value: PersonalizationConfig.lyricFontSize
                    valueLabel: Math.round(PersonalizationConfig.lyricFontSize) + " px"
                    from: PersonalizationConfig.lyricFontSizeMin
                    to: PersonalizationConfig.lyricFontSizeMax
                    stepSize: 1
                    modified: PersonalizationConfig.lyricFontSize !== 26
                    onMoved: value => PersonalizationConfig.setLyricFontSize(Math.round(value))
                }

                // Keyboard indicators (iNiR panel/popup split)
                PreferenceHeader {
                    visible: KeyboardIndicators.ready
                    text: I18n.tr("Keyboard indicators")
                }

                PreferenceToggle {
                    id: panelMasterToggle

                    visible: KeyboardIndicators.ready
                    first: true
                    text: I18n.tr("Show panel indicators")
                    checked: PersonalizationConfig.keyboardShowPanel
                    onToggled: PersonalizationConfig.setKeyboardShowPanel(checked)

                    SettingsSearchAnchor {
                        id: searchAnchor1
                        target: panelMasterToggle
                        anchorId: "bar.island.section.keyboard-indicators"
                    }
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPanel
                    text: I18n.tr("Show layout")
                    checked: PersonalizationConfig.keyboardPanelLayout
                    onToggled: PersonalizationConfig.setKeyboardPanelLayout(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPanel
                    text: I18n.tr("Show Caps Lock")
                    checked: PersonalizationConfig.keyboardPanelCaps
                    onToggled: PersonalizationConfig.setKeyboardPanelCaps(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPanel
                    text: I18n.tr("Show Num Lock")
                    checked: PersonalizationConfig.keyboardPanelNum
                    onToggled: PersonalizationConfig.setKeyboardPanelNum(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    text: I18n.tr("Show popup notifications")
                    checked: PersonalizationConfig.keyboardShowPopup
                    onToggled: PersonalizationConfig.setKeyboardShowPopup(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPopup
                    text: I18n.tr("Layout changes")
                    checked: PersonalizationConfig.keyboardPopupLayout
                    onToggled: PersonalizationConfig.setKeyboardPopupLayout(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPopup
                    text: I18n.tr("Caps Lock changes")
                    checked: PersonalizationConfig.keyboardPopupCaps
                    onToggled: PersonalizationConfig.setKeyboardPopupCaps(checked)
                }

                PreferenceToggle {
                    visible: KeyboardIndicators.ready
                    enabled: PersonalizationConfig.keyboardShowPopup
                    last: true
                    text: I18n.tr("Num Lock changes")
                    checked: PersonalizationConfig.keyboardPopupNum
                    onToggled: PersonalizationConfig.setKeyboardPopupNum(checked)
                }

                // Horizontal clock
                PreferenceHeader {
                    text: I18n.tr("Horizontal clock")
                }

                ConnectedRect {
                    id: clockPreviewCard

                    first: true
                    Layout.fillWidth: true
                    implicitHeight: clockPreview.implicitHeight + NexusStyle.padding.medium * 2

                    HorizontalClockPreview {
                        id: clockPreview

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: NexusStyle.padding.small
                        anchors.rightMargin: NexusStyle.padding.small
                        implicitHeight: Math.max(42, width * 42 / 220)
                    }

                    SettingsSearchAnchor {
                        id: searchAnchor2
                        target: clockPreviewCard
                        anchorId: "bar.island.section.horizontal-clock"
                    }
                }

                PreferenceToggle {
                    text: I18n.tr("Hide date")
                    checked: PersonalizationConfig.islandHideDate
                    onToggled: PersonalizationConfig.setIslandHideDate(checked)
                }

                PreferenceAction {
                    last: true
                    icon: "tune"
                    text: I18n.tr("Horizontal clock style")
                    subtext: I18n.tr("Font, digit positions, and colors")
                    onClicked: root.openSection("island-clock")
                }

                PreferenceHeader {
                    text: I18n.tr("Recording")
                }

                ConnectedRect {
                    id: recordingCard

                    first: true
                    last: true
                    Layout.fillWidth: true
                    implicitHeight: recordingColumn.implicitHeight + NexusStyle.padding.medium * 2

                    ColumnLayout {
                        id: recordingColumn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: NexusStyle.padding.largeIncreased
                        anchors.rightMargin: NexusStyle.padding.largeIncreased
                        spacing: NexusStyle.padding.medium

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
        spacing: NexusStyle.padding.extraSmall

        StyledText {
            Layout.fillWidth: true
            text: directorySetting.settingTitle
            color: Appearance.m3colors.m3onSurface
            font.pixelSize: NexusStyle.font.bodyMedium
            elide: Text.ElideRight
        }

        MaterialFilledTextField {
            id: directoryField

            Layout.fillWidth: true
            labelText: I18n.tr("Save location")
            text: directorySetting.value
            trailingContentWidth: NexusStyle.icon.medium + NexusStyle.padding.small * 2
            onAccepted: root.saveDirectory(directorySetting.settingKey, text, directoryField)
            onEditingFinished: root.saveDirectory(directorySetting.settingKey, text, directoryField)

            trailingContent: Component {
                IconButton {
                    anchors.centerIn: parent
                    iconName: "folder_open"
                    accessibleName: I18n.tr("Choose folder")
                    tooltipText: I18n.tr("Choose folder")
                    controlSize: NexusStyle.icon.medium + NexusStyle.padding.small * 2
                    iconSize: NexusStyle.icon.medium
                    onClicked: root.openDirectoryPicker(directorySetting.settingKey, directoryField)
                }
            }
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
