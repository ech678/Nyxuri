// Fork & Trim: end4-pC modules/ii/background/widgets/images/StickerWidget.qml
// Multi-instance rotatable transparent sticker widget.
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: false
    property Item frameItem: null

    readonly property string imagePath: String(widgetConfig.path || "")
    readonly property string imageUrl: imagePath.length === 0
        ? ""
        : (imagePath.indexOf("://") !== -1 ? imagePath : "file://" + imagePath)
    readonly property real imgSize: Math.max(64, Number(widgetConfig.size) || 180)
    readonly property real angle: Number(widgetConfig.rotation) || 0

    implicitWidth: root.imgSize
    implicitHeight: root.imgSize

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface || img.status !== Image.Ready
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    Image {
        id: img

        anchors.fill: parent
        source: root.imageUrl
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        rotation: root.angle
        visible: status === Image.Ready
    }

    Column {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        spacing: NexusStyle.spacing.extraSmall

        MaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "sticker"
            iconSize: NexusStyle.icon.large
            color: Appearance.m3colors.m3primary
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Set sticker image")
            font.pixelSize: NexusStyle.font.labelSmall
            color: Appearance.m3colors.m3onSurfaceVariant
        }
    }
}
