// Fork & Trim: end4-pC modules/ii/background/widgets/clock/CookieQuote.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui

Rectangle {
    id: root

    property string text: ""

    visible: text.trim().length > 0
    implicitWidth: quoteRow.implicitWidth + NexusStyle.padding.medium * 2
    implicitHeight: quoteRow.implicitHeight + NexusStyle.padding.extraSmall * 2
    radius: NexusStyle.rounding.small
    color: Appearance.m3colors.m3secondaryContainer

    Row {
        id: quoteRow

        anchors.centerIn: parent
        spacing: NexusStyle.spacing.extraSmall

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            iconSize: NexusStyle.icon.small
            text: "format_quote"
            color: Appearance.m3colors.m3onSecondaryContainer
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: Appearance.m3colors.m3onSecondaryContainer
            font.pixelSize: NexusStyle.font.bodyMedium
        }
    }
}
