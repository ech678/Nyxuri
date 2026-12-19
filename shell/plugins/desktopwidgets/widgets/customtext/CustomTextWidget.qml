// Fork & Trim: end4-pC modules/ii/background/widgets/customtext/CustomTextWidget.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import qs.commons
import qs.ui
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: false
    property Item frameItem: null

    readonly property string content: String(widgetConfig.text !== undefined ? widgetConfig.text : "Nyxuri")
    readonly property int fontSize: {
        switch (String(widgetConfig.sizeToken || "displaySmall")) {
        case "titleLarge": return NexusStyle.font.titleLarge;
        case "headlineMedium": return NexusStyle.font.headlineMedium;
        case "displayMedium": return NexusStyle.font.displayMedium;
        case "displayLarge": return NexusStyle.font.displayLarge;
        default: return NexusStyle.font.displaySmall;
        }
    }
    readonly property color textColor: {
        switch (String(widgetConfig.colorRole || "onSurface")) {
        case "primary": return Appearance.m3colors.m3primary;
        case "secondary": return Appearance.m3colors.m3secondary;
        case "tertiary": return Appearance.m3colors.m3tertiary;
        default: return Appearance.m3colors.m3onSurface;
        }
    }
    readonly property int hAlign: {
        switch (String(widgetConfig.align || "center")) {
        case "left": return Text.AlignLeft;
        case "right": return Text.AlignRight;
        default: return Text.AlignHCenter;
        }
    }

    implicitWidth: Math.max(120, label.implicitWidth + NexusStyle.padding.large * 2)
    implicitHeight: Math.max(64, label.implicitHeight + NexusStyle.padding.medium * 2)

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface || root.widgetConfig.useCard === true
    }

    StyledText {
        id: label

        anchors.centerIn: parent
        width: Math.max(80, parent.width - NexusStyle.padding.large * 2)
        horizontalAlignment: root.hAlign
        wrapMode: Text.Wrap
        text: root.content
        color: root.textColor
        font.pixelSize: root.fontSize
        font.bold: root.widgetConfig.bold === true
        font.italic: root.widgetConfig.italic === true
    }
}
