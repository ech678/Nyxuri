import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.legacy

RippleButton {
    id: root

    property bool vertical: false
    property string dockPosition: "bottom"
    property bool customInteraction: false
    property bool customHovered: false
    readonly property bool buttonHovered: customInteraction ? customHovered : pointerHovered

    Layout.fillHeight: !vertical
    Layout.fillWidth: vertical

    implicitWidth: 50
    implicitHeight: 50
    buttonRadius: Appearance.rounding.normal

    colBackground: "transparent"
    colBackgroundHover: Appearance.colors.colLayer0Hover
    colRipple: Appearance.colors.colLayer0Active

    background.implicitHeight: 50
    background.implicitWidth: 50
}
