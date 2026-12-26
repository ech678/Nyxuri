pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.legacy

RippleButton {
    id: root

    property string iconName: ""
    property string tooltipText: ""
    property bool active: false

    implicitWidth: 40
    implicitHeight: 40
    padding: 0
    toggled: active
    buttonRadius: Appearance.rounding.full
    containerColor: root.active ? Appearance.colors.colSecondaryContainer : "transparent"
    stateLayerColor: root.active ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colLayer3Hover
    rippleColor: root.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface

    contentItem: MaterialSymbol {
        text: root.iconName
        iconSize: 20
        fill: root.active ? 1 : 0
        color: root.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
    }

    PopupToolTip {
        extraVisibleCondition: root.pointerHovered && root.tooltipText !== ""
        text: root.tooltipText
    }
}
