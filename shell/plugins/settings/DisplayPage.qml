import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.commons.i18n
import qs.ui

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("display")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    signal navigateRequested(string pageId)

    function closeChildWindows() {}

    onPresentationActiveChanged: {
        if (presentationActive)
            DisplayConfigService.refresh();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: NexusStyle.padding.extraSmall / 2

        DisplaySettingsBody {
            Layout.fillWidth: true
            compact: false
            inputRegionService: PopupInputRegionService
        }
    }
}
