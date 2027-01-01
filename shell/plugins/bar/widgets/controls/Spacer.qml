import QtQuick
import qs.services
import qs.services.bar

// First-class spacer with Noctalia v5 `expand` support: fixed pixel size by
// default, or flexible fill within start/end lanes when `expand === true`.
Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    property bool vertical: root.widgetBar ? (root.widgetBar.axes.position === "left" || root.widgetBar.axes.position === "right") : false

    readonly property bool expand: BarWidgetDefaults.option("spacer", root.widgetEntry, "expand") === true
    readonly property real spacerSize: BarWidgetDefaults.option("spacer", root.widgetEntry, "size")

    implicitWidth: root.vertical ? 1 : (root.expand ? 0 : root.spacerSize)
    implicitHeight: root.vertical ? (root.expand ? 0 : root.spacerSize) : 1
    width: root.vertical ? 1 : (root.expand ? Math.max(0, parent ? parent.width : 0) : root.spacerSize)
    height: root.vertical ? (root.expand ? Math.max(0, parent ? parent.height : 0) : root.spacerSize) : 1
}
