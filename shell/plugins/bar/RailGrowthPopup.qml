import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services

PopupWindow {
    id: root

    property Item anchorItem: null
    property Component contentComponent: null
    property bool presented: false
    property bool closing: false
    property var barAxes: PersonalizationConfig.barAxes

    readonly property bool verticalBar: root.barAxes.position === "left" || root.barAxes.position === "right"

    visible: root.presented || root.closing
    color: "transparent"

    anchor {
        window: root.anchorItem ? root.anchorItem.QsWindow.window : null
        item: root.anchorItem
        edges: root.barAxes.position === "bottom" ? Edges.Top : root.barAxes.position === "top" ? Edges.Bottom
                                                                                                   : root.barAxes.position === "left" ? Edges.Right :
                                                                                                                                         Edges.Left
        gravity: root.barAxes.position === "bottom" ? Edges.Top : root.barAxes.position === "top" ? Edges.Bottom
                                                                                                 : root.barAxes.position === "left" ? Edges.Right :
                                                                                                                                       Edges.Left
    }

    implicitWidth: providedContent.item ? providedContent.item.implicitWidth + Appearance.sizes.elevationMargin * 2 : 0
    implicitHeight: providedContent.item ? providedContent.item.implicitHeight + Appearance.sizes.elevationMargin * 2 : 0

    Loader {
        id: providedContent

        anchors.centerIn: parent
        sourceComponent: root.contentComponent
        opacity: root.presented ? 1 : 0

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
            }
        }
    }
}
