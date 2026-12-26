import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    // === Required ===
    required property bool isPlaying

    // === Colors ===
    property color playingBg: M3Tokens.color.m3primary
    property color playingFg: M3Tokens.color.m3onPrimary
    property color pausedBg: M3Tokens.color.m3secondaryContainer
    property color pausedFg: M3Tokens.color.m3onSecondaryContainer
    property color stateLayerPlaying: M3Tokens.color.m3onPrimary
    property color stateLayerPaused: M3Tokens.color.m3onSecondaryContainer

    // === Geometry ===
    property real buttonSize: 54
    property real iconSize: 34
    property string iconFontFamily: M3Tokens.font.iconOutlined
    property string playIconName: "play_arrow"
    property string pauseIconName: "pause"

    // === Shape morph ===
    property bool morphEnabled: true
    property real morphExpandWidth: 10
    property real morphPressWidth: 18
    property real morphPlayingRadius: 16
    property real morphPressRadius: 12
    property real pressedScale: 1.0
    property real hoverScale: 1.0

    signal clicked

    implicitWidth: morphEnabled ? (buttonSize + morphExpandWidth + morphPressWidth) : buttonSize
    implicitHeight: buttonSize
    scale: playMa.pressed ? pressedScale : (playMa.containsMouse ? hoverScale : 1.0)

    Behavior on scale {
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Rectangle {
        id: btnRect
        anchors.centerIn: parent

        width: {
            if (!root.morphEnabled)
                return root.buttonSize;
            return root.buttonSize + (playMa.pressed ? root.morphPressWidth : (root.isPlaying ? root.morphExpandWidth : 0));
        }
        height: root.buttonSize

        radius: {
            if (!root.morphEnabled)
                return root.buttonSize / 2;
            return playMa.pressed ? root.morphPressRadius : (root.isPlaying ? root.morphPlayingRadius : root.buttonSize / 2);
        }

        color: root.isPlaying ? root.playingBg : root.pausedBg

        Behavior on width {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }
        Behavior on radius {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }
        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.normal
            }
        }

        M3.StateLayer {
            id: playStateLayer
            anchors.fill: parent
            radius: parent.radius
            showFocusRing: false
            hovered: playMa.containsMouse
            pressed: playMa.pressed
            color: root.isPlaying ? root.stateLayerPlaying : root.stateLayerPaused
        }

        Text {
            id: playIcon
            anchors.centerIn: parent
            text: root.isPlaying ? root.pauseIconName : root.playIconName
            renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: root.isPlaying ? root.playingFg : root.pausedFg
            font.family: root.iconFontFamily
            font.pixelSize: root.iconSize

            Behavior on color {
                M3.ColorAnim {
                    speed: M3Motion.normal
                }
            }

            Behavior on text {
                SequentialAnimation {
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                        target: playIcon
                        property: "scale"
                        to: 0.0
                    }
                    PropertyAction {
                        target: playIcon
                        property: "text"
                    }
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                        target: playIcon
                        property: "scale"
                        to: 1.0
                    }
                }
            }
        }

        MouseArea {
            id: playMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => playStateLayer.startRipple(mouse.x, mouse.y)
            onReleased: playStateLayer.finishRipple()
            onCanceled: playStateLayer.clearRipple()
            onClicked: root.clicked()
        }
    }
}
