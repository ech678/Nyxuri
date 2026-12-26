import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// M3 Expressive segmented list row for sidebars.
// Standalone or inside SegmentedGroup: 16dp outer corners, 4dp inner corners,
// morphing all four corners to 16dp when highlighted (m3primaryContainer) or
// 12dp when pressed.
M3.MorphSurface {
    id: root

    property string iconName: ""
    property string title: ""
    property string supportingText: ""
    property bool interactive: false
    property bool highlighted: false
    property real iconFill: highlighted ? 1 : 0
    property Component leading
    property alias trailing: trailingSlot.data

    readonly property bool isSegmentedRow: true
    property bool first: true
    property bool last: true

    readonly property real outerRadius: M3Tokens.shape.large
    readonly property real innerRadius: M3Tokens.shape.extraSmall
    readonly property real _overrideRadius: (root.interactive && pointer.pressed)
        ? M3Tokens.shape.medium
        : (root.highlighted ? M3Tokens.shape.large : -1)

    readonly property color _titleColor: root.highlighted ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurface
    readonly property color _subtitleColor: root.highlighted ? Qt.alpha(M3Tokens.color.m3onPrimaryContainer, 0.82) : M3Tokens.color.m3onSurfaceVariant
    readonly property color _iconColor: root.highlighted ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant

    signal clicked

    implicitHeight: Math.max(M3Tokens.dp(52), rowLayout.implicitHeight + M3Tokens.padding.small * 2)
    tonalElevation: 2
    surfaceColor: root.highlighted ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
    animateRadius: root.interactive || root.highlighted
    animateColor: M3Motion.activeFor(root)
    radiusAnimSpeed: M3Motion.fast
    colorAnimSpeed: M3Motion.fast
    topLeftRadius: root._overrideRadius >= 0 ? root._overrideRadius : (root.first ? root.outerRadius : root.innerRadius)
    topRightRadius: root._overrideRadius >= 0 ? root._overrideRadius : (root.first ? root.outerRadius : root.innerRadius)
    bottomLeftRadius: root._overrideRadius >= 0 ? root._overrideRadius : (root.last ? root.outerRadius : root.innerRadius)
    bottomRightRadius: root._overrideRadius >= 0 ? root._overrideRadius : (root.last ? root.outerRadius : root.innerRadius)
    opacity: enabled ? 1 : M3Tokens.stateOpacity.disabledContent

    M3.StateLayer {
        id: stateLayer
        anchors.fill: parent
        visible: root.interactive
        enabled: root.enabled && root.interactive
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        hovered: pointer.containsMouse
        pressed: pointer.pressed
        focused: root.activeFocus
        color: root._titleColor
    }

    RowLayout {
        id: rowLayout

        z: 1
        spacing: M3Tokens.spacing.medium

        anchors {
            fill: parent
            leftMargin: M3Tokens.padding.medium
            rightMargin: M3Tokens.padding.medium
            topMargin: M3Tokens.padding.small
            bottomMargin: M3Tokens.padding.small
        }

        Loader {
            visible: root.leading !== null
            active: visible
            Layout.preferredWidth: visible ? M3Tokens.dp(32) : 0
            Layout.preferredHeight: visible ? M3Tokens.dp(32) : 0
            sourceComponent: root.leading
        }

        MaterialSymbol {
            visible: root.leading === null && root.iconName.length > 0
            Layout.alignment: Qt.AlignVCenter
            text: root.iconName
            iconSize: M3Tokens.size.iconS
            fill: root.iconFill
            color: root._iconColor

            Behavior on color {
                enabled: M3Motion.activeFor(root)
                M3.ColorAnim {
                    speed: M3Motion.fast
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.dp(1)

            M3.Label {
                Layout.fillWidth: true
                role: root.supportingText.length > 0 ? "bodyMedium" : "labelLarge"
                emphasized: root.supportingText.length === 0 || root.highlighted
                text: root.title
                color: root._titleColor
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            M3.Label {
                Layout.fillWidth: true
                visible: root.supportingText.length > 0
                role: "bodySmall"
                text: root.supportingText
                color: root._subtitleColor
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                maximumLineCount: 2
            }
        }

        RowLayout {
            id: trailingSlot

            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.spacing.extraSmall
        }
    }

    MouseArea {
        id: pointer

        anchors.fill: parent
        enabled: root.enabled && root.interactive
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.clicked()
    }
}
