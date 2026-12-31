import qs.commons
import qs.services
import qs.ui
import QtQuick
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: false

    readonly property string style: String(BarWidgetDefaults.option("separator", root.widgetEntry, "style") || "rect")
    readonly property int separatorSpacing: Number(BarWidgetDefaults.option("separator", root.widgetEntry, "spacing") || 4)
    readonly property real barCross: root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : PersonalizationConfig.resolvedBarHeight(root.barAxes)

    implicitWidth: root.vertical ? Math.max(12, root.barCross - 12) : (root.style === "space" ? root.separatorSpacing : (root.style === "dot" ? dotText.implicitWidth + 6 : 7))
    implicitHeight: root.vertical ? (root.style === "space" ? root.separatorSpacing : (root.style === "dot" ? dotText.implicitHeight : 7)) : Math.max(12, root.barCross - 12)

    Rectangle {
        visible: root.style === "rect"
        anchors.centerIn: parent
        radius: Appearance.rounding.full
        width: root.vertical ? Math.min(18, root.width) : 1
        height: root.vertical ? 1 : Math.min(18, root.height)
        color: root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.45) : Appearance.colors.colOutlineVariant
    }

    StyledText {
        id: dotText
        visible: root.style === "dot"
        anchors.centerIn: parent
        text: "•"
        color: root.contentColorOverridden ? root.contentColor : Appearance.colors.colOutlineVariant
    }
}
