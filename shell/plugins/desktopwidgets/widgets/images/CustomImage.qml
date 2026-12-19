// Fork & Trim: end4-pC modules/ii/background/widgets/images/CustomImage.qml
// Uses Qt 6 MultiEffect mask + bundled pure-QML MaterialShapeCanvas (zero Qt5Compat / C++ modules).
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Effects
import qs.commons
import qs.ui
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property string imagePath: String(widgetConfig.path || "")
    readonly property string imageUrl: imagePath.length === 0
        ? ""
        : (imagePath.indexOf("://") !== -1 ? imagePath : "file://" + imagePath)
    readonly property real imgSize: Math.max(96, Number(widgetConfig.size) || 200)
    readonly property int shapeEnum: {
        switch (String(widgetConfig.shape || "Cookie4Sided")) {
        case "Circle": return MaterialShapeCanvas.Shape.Circle;
        case "Square": return MaterialShapeCanvas.Shape.Square;
        case "Cookie6Sided": return MaterialShapeCanvas.Shape.Cookie6Sided;
        case "Cookie9Sided": return MaterialShapeCanvas.Shape.Cookie9Sided;
        case "Clover4Leaf": return MaterialShapeCanvas.Shape.Clover4Leaf;
        case "Pill": return MaterialShapeCanvas.Shape.Pill;
        case "Pentagon": return MaterialShapeCanvas.Shape.Pentagon;
        default: return MaterialShapeCanvas.Shape.Cookie4Sided;
        }
    }

    implicitWidth: root.imgSize
    implicitHeight: root.imgSize

    MaterialShapeCanvas {
        id: maskShape

        anchors.fill: parent
        implicitSize: root.imgSize
        shape: root.shapeEnum
        color: Appearance.m3colors.m3surfaceContainerHigh
        layer.enabled: true
        visible: img.status !== Image.Ready
    }

    Image {
        id: img

        anchors.fill: parent
        source: root.imageUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: status === Image.Ready
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: maskShape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0.1
        }
    }

    Column {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        spacing: NexusStyle.spacing.extraSmall

        MaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "image"
            iconSize: NexusStyle.icon.large
            color: Appearance.m3colors.m3primary
        }

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Set image path")
            font.pixelSize: NexusStyle.font.labelSmall
            color: Appearance.m3colors.m3onSurfaceVariant
        }
    }
}
