pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Saved networks page (M3 Expressive): segmented list of remembered Wi-Fi profiles.
Item {
    id: root

    signal detailRequested(var target)

    component SavedNetworkRow: ConnectedRect {
        id: savedRow

        required property var modelData
        required property int index

        readonly property string profileName: String(savedRow.modelData.name || "")
        readonly property string networkName: String(savedRow.modelData.ssid || savedRow.profileName)
        readonly property string secondaryText: {
            const details = [];
            if (savedRow.profileName.length > 0 && savedRow.profileName !== savedRow.networkName)
                details.push(savedRow.profileName);

            if (savedRow.modelData.autoconnect)
                details.push(I18n.tr("Connect automatically"));

            return details.join(" · ");
        }

        width: ListView.view.width
        height: savedRowLayout.implicitHeight + M3Tokens.padding.medium * 2
        first: savedRow.index === 0
        last: savedRow.index === savedList.count - 1

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            color: M3Tokens.color.m3onSurface
            hovered: rowPress.containsMouse
            pressed: rowPress.pressed
        }

        MouseArea {
            id: rowPress

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
            onReleased: stateLayer.finishRipple()
            onCanceled: stateLayer.finishRipple()
            onClicked: root.detailRequested(savedRow.modelData)
        }

        RowLayout {
            id: savedRowLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: "bookmark"
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: savedRow.networkName
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: savedRow.secondaryText
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    elide: Text.ElideRight
                }
            }

            MaterialSymbol {
                text: "chevron_right"
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3onSurfaceVariant
            }
        }
    }

    InlineStatusBanner {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: M3Tokens.padding.small
        visible: NetworkService.savedWifiProfiles.length === 0
        message: I18n.tr("No saved networks")
    }

    StyledListView {
        id: savedList

        anchors.fill: parent
        anchors.margins: M3Tokens.padding.small
        visible: NetworkService.savedWifiProfiles.length > 0
        model: NetworkService.savedWifiProfiles
        spacing: M3Tokens.dp(2)
        boundsBehavior: Flickable.StopAtBounds
        fasterTouchpadScroll: true
        showVerticalScrollBar: true
        animateMovement: true

        delegate: SavedNetworkRow {}
    }
}
