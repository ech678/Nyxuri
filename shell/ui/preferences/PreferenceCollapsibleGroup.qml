import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Collapsible M3 Expressive preference group (for Advanced / optional sections).
ColumnLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: "tune"
    property bool expanded: false
    property bool first: false
    property Component bodyComponent: null
    default property alias content: innerGroup.data

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : M3Tokens.spacing.large - ((parent as ColumnLayout)?.spacing ?? 0)
    spacing: M3Tokens.dp(2)

    ConnectedRect {
        id: headerCard

        Layout.fillWidth: true
        first: true
        last: !root.expanded && bodyHost.height === 0
        implicitHeight: headerRow.implicitHeight + M3Tokens.padding.medium * 2

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            color: M3Tokens.color.m3onSurface
            hovered: headerMouse.containsMouse
            pressed: headerMouse.pressed
        }

        MouseArea {
            id: headerMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
            onReleased: stateLayer.finishRipple()
            onCanceled: stateLayer.clearRipple()
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            id: headerRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                visible: root.icon.length > 0
                Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
                text: root.icon
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.subtitle.length > 0
                    text: root.subtitle
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    font.weight: M3Tokens.type.baseline.labelSmall.weight
                    elide: Text.ElideRight
                }
            }

            MaterialSymbol {
                text: "expand_more"
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3onSurfaceVariant
                rotation: root.expanded ? 180 : 0

                Behavior on rotation {
                    M3.SpatialAnim {
                        schemeOverride: "standard"
                        speed: M3Motion.fast
                    }
                }
            }
        }
    }

    Item {
        id: bodyHost

        readonly property real targetHeight: root.bodyComponent !== null ? (bodyLoader.item ? bodyLoader.item.implicitHeight : 0) : innerGroup.implicitHeight
        Layout.fillWidth: true
        implicitHeight: root.expanded ? bodyHost.targetHeight : 0
        height: implicitHeight
        clip: true
        visible: height > 0 || root.expanded
        // Only allocate an offscreen OpacityMask FBO during open/close transitions;
        // fully expanded rows carry their own bottom extraLarge rounding.
        layer.enabled: height > 0 && Math.abs(height - bodyHost.targetHeight) > 0.5
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: bodyHost.width
                height: bodyHost.height
                color: "white"
                antialiasing: true
                topLeftRadius: M3Tokens.shape.extraSmall
                topRightRadius: M3Tokens.shape.extraSmall
                bottomLeftRadius: M3Tokens.shape.extraLarge
                bottomRightRadius: M3Tokens.shape.extraLarge
            }
        }

        Behavior on implicitHeight {
            M3.SpatialAnim {
                speed: M3Motion.normal
            }
        }

        PreferenceGroup {
            id: innerGroup

            connectTop: false
            visible: root.bodyComponent === null
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
        }

        Loader {
            id: bodyLoader

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            asynchronous: true
            active: root.bodyComponent !== null && (root.expanded || bodyHost.height > 0)
            sourceComponent: root.bodyComponent
        }
    }
}
