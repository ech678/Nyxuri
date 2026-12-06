// Adapted from references/iNiR/modules/common/widgets/WindowDialog.qml (Fork & Trim -> Material You / NexusStyle).
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

Rectangle {
    id: root

    property bool show: false
    default property alias contentData: contentColumn.data
    property real backgroundHeight: -1
    property real backgroundWidth: Math.max(280, width - NexusStyle.padding.large * 2)
    property real backgroundAnimationMovementDistance: 36

    signal dismiss

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.dismiss();
            event.accepted = true;
        }
    }

    color: root.show ? Appearance.colors.colScrim : Appearance.applyAlpha(Appearance.colors.colScrim, 0)
    visible: root.show || dialogBackground.implicitHeight > 0 || contentColumn.opacity > 0
    radius: NexusStyle.rounding.extraLarge

    Behavior on color {
        enabled: Appearance.animationsEnabled
        ColorAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastEffects
        }
    }

    onShowChanged: {
        dialogBackgroundHeightAnimation.easing.bezierCurve = show ? Animations.curves.emphasizedDecel : Animations.curves.emphasizedAccel;
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.show
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: root.dismiss()
    }

    Rectangle {
        id: dialogBackground

        readonly property real contentPad: NexusStyle.padding.large
        readonly property real maxDialogHeight: Math.max(160, root.height - NexusStyle.padding.large * 2)
        readonly property real measuredContentHeight: contentColumn.implicitHeight + contentPad * 2
        readonly property real resolvedHeight: Math.round(Math.min(maxDialogHeight, root.backgroundHeight >= 0 ? root.backgroundHeight : measuredContentHeight))
        property real targetY: Math.round((root.height - resolvedHeight) / 2)

        x: Math.round((root.width - implicitWidth) / 2)
        y: root.show ? targetY : (targetY - root.backgroundAnimationMovementDistance)
        implicitWidth: Math.round(Math.min(root.backgroundWidth, Math.max(240, root.width - NexusStyle.padding.large * 2)))
        implicitHeight: root.show ? resolvedHeight : 0
        radius: NexusStyle.rounding.extraLarge
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.m3colors.m3outlineVariant
        clip: true

        Behavior on implicitHeight {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                id: dialogBackgroundHeightAnimation
                duration: Animations.durations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Animations.curves.emphasizedDecel
            }
        }

        Behavior on y {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: dialogBackgroundHeightAnimation.duration
                easing.type: dialogBackgroundHeightAnimation.easing.type
                easing.bezierCurve: dialogBackgroundHeightAnimation.easing.bezierCurve
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
        }
    }

    // Keep text and icons outside the resized background item so NativeRendering stays crisp during reveal.
    ColumnLayout {
        id: contentColumn

        x: dialogBackground.x + dialogBackground.contentPad
        y: dialogBackground.targetY + dialogBackground.contentPad
        width: Math.max(0, dialogBackground.implicitWidth - dialogBackground.contentPad * 2)
        height: Math.max(0, dialogBackground.resolvedHeight - dialogBackground.contentPad * 2)
        spacing: NexusStyle.spacing.medium
        opacity: root.show ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: Animations.durations.expressiveFastEffects
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Animations.curves.expressiveFastEffects
            }
        }
    }
}
