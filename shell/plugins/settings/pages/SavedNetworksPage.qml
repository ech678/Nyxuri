pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.net
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Saved networks subpage (in-window NexusPageBase matching Bluetooth subpages).
NexusPageBase {
    id: root

    title: I18n.tr("Saved networks")
    isSubPage: true

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null

    signal returnRequested
    signal detailRequested(var target)

    onBackRequested: root.returnRequested()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        PreferenceHeader {
            first: true
            text: I18n.tr("Saved Wi-Fi profiles")
        }

        PreferenceGroup {
            PreferenceInfo {
                visible: NetworkService.savedWifiProfiles.length === 0
                icon: "bookmark_border"
                label: I18n.tr("No saved networks")
            }

            Repeater {
                model: NetworkService.savedWifiProfiles

                delegate: PreferenceAction {
                    id: savedRow

                    required property var modelData
                    readonly property string profileName: String(modelData.name || "")
                    readonly property string networkName: String(modelData.ssid || profileName)
                    readonly property string secondaryText: {
                        const details = [];
                        if (profileName.length > 0 && profileName !== networkName)
                            details.push(profileName);
                        if (modelData.autoconnect)
                            details.push(I18n.tr("Connect automatically"));
                        return details.join(" · ");
                    }

                    icon: "bookmark"
                    text: savedRow.networkName
                    subtext: savedRow.secondaryText
                    onClicked: root.detailRequested(savedRow.modelData)
                }
            }
        }
    }
}
