import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

RippleButton {
    id: root

    property string buttonIcon: ""
    property string buttonText: ""

    readonly property real baseWidth: contentRow.implicitWidth + NexusStyle.padding.large * 2
    readonly property color fgColor: root.toggled ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface

    implicitHeight: 36
    implicitWidth: down ? baseWidth + 6 : baseWidth
    padding: 0
    buttonRadius: NexusStyle.rounding.full
    buttonRadiusPressed: NexusStyle.rounding.small
    containerColor: Appearance.m3colors.m3surfaceContainerHigh
    colBackgroundToggled: Appearance.m3colors.m3primary
    colBackgroundToggledHover: Appearance.m3colors.m3primary
    rippleColor: fgColor
    hoverStateLayerColor: fgColor
    focusStateLayerColor: fgColor
    pressedStateLayerColor: fgColor
    Accessible.name: root.buttonText.length > 0 ? root.buttonText : root.buttonIcon

    Behavior on implicitWidth {
        enabled: Appearance.animationsEnabled
        NumberAnimation {
            duration: Animations.durations.small
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastSpatial
        }
    }

    contentItem: Item {
        anchors.fill: parent
        implicitWidth: contentRow.implicitWidth
        implicitHeight: contentRow.implicitHeight

        RowLayout {
            id: contentRow

            anchors.centerIn: parent
            spacing: NexusStyle.spacing.extraSmall

            MaterialSymbol {
                visible: root.buttonIcon !== ""
                text: root.buttonIcon
                iconSize: NexusStyle.icon.small
                fill: root.toggled ? 1 : 0
                color: root.fgColor
            }

            StyledText {
                Layout.preferredHeight: 24
                visible: root.buttonText !== ""
                text: root.buttonText
                verticalAlignment: Text.AlignVCenter
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelMedium
                font.weight: NexusStyle.font.labelMediumWeight
                color: root.fgColor
            }
        }
    }
}
