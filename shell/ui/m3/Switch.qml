pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical Switch (52x32 track, 16/24/28 handle morph,
// optional icons, 40dp circular state layer, track-bound dual-stroke focus ring,
// click + drag + keyboard). Pure QtQuick — zero Qt5Compat / QtQuick.Controls.
Item {
    id: root

    property bool checked: false
    property string checkedIcon: "check"
    property string uncheckedIcon: ""
    property string accessibleName: ""
    property bool forcePressed: false
    property bool forceHovered: false

    readonly property int trackWidth: M3Tokens.dp(52)
    readonly property int trackHeight: M3Tokens.dp(32)
    readonly property int trackOutlineWidth: M3Tokens.dp(2)
    readonly property int stateLayerSize: M3Tokens.dp(40)
    readonly property int handleIconSize: M3Tokens.dp(16)

    readonly property bool pressed: mouseArea.pressed || root.forcePressed
    readonly property bool hovered: mouseArea.containsMouse || root.forceHovered
    readonly property string activeIcon: root.checked ? root.checkedIcon : root.uncheckedIcon
    readonly property bool hasActiveIcon: root.activeIcon.length > 0

    readonly property int handleDiameter: {
        if (root.pressed)
            return M3Tokens.dp(28);
        if (root.checked || root.hasActiveIcon)
            return M3Tokens.dp(24);
        return M3Tokens.dp(16);
    }

    readonly property real _minCenterX: root.trackHeight / 2
    readonly property real _maxCenterX: root.trackWidth - root.trackHeight / 2
    readonly property real _targetCenterX: root.checked ? root._maxCenterX : root._minCenterX
    property real _dragCenterX: root._targetCenterX
    property bool _dragging: false
    property real _pressStartX: 0
    property bool _ready: false

    readonly property real handleCenterX: root._dragging ? root._dragCenterX : root._targetCenterX

    readonly property color _trackColor: {
        if (!root.enabled) {
            return root.checked
                ? Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer)
                : Qt.alpha(M3Tokens.color.m3surfaceContainerHighest, M3Tokens.stateOpacity.disabledContainer);
        }
        return root.checked ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerHighest;
    }

    readonly property color _trackBorderColor: {
        if (root.checked)
            return "transparent";
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer);
        return M3Tokens.color.m3outline;
    }

    readonly property color _handleColor: {
        if (!root.enabled) {
            return root.checked
                ? M3Tokens.color.m3surface
                : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        }
        if (root.checked)
            return (root.pressed || root.hovered) ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3onPrimary;
        return (root.pressed || root.hovered) ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3outline;
    }

    function _relativeLuminance(c) {
        function channel(v) {
            return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
    }

    function _contrastRatio(a, b) {
        const la = root._relativeLuminance(a);
        const lb = root._relativeLuminance(b);
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    readonly property color _iconColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        if (!root.checked)
            return M3Tokens.color.m3surfaceContainerHighest;
        // Keep official m3onPrimaryContainer whenever contrast meets WCAG 3:1
        // for UI glyphs; fall back to m3primary under light scheme-content with
        // dark wallpapers where pale onPrimaryContainer vanishes on white thumbs.
        const preferred = M3Tokens.color.m3onPrimaryContainer;
        return root._contrastRatio(preferred, root._handleColor) >= 3.0 ? preferred : M3Tokens.color.m3primary;
    }

    readonly property real _extraHitY: Math.max(0, (M3Tokens.size.touchTarget - root.trackHeight) / 2)

    signal toggled(bool checked)

    function _toggle() {
        if (!root.enabled)
            return;
        root.checked = !root.checked;
        root.toggled(root.checked);
    }

    implicitWidth: root.trackWidth
    implicitHeight: root.trackHeight
    focus: false
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.focusable: root.enabled
    Accessible.onPressAction: root._toggle()

    Component.onCompleted: Qt.callLater(() => {
        if (root) root._ready = true;
    })

    Keys.onSpacePressed: event => {
        event.accepted = true;
        root._toggle();
    }
    Keys.onReturnPressed: event => {
        event.accepted = true;
        root._toggle();
    }

    Rectangle {
        id: track

        anchors.fill: parent
        radius: height / 2
        color: root._trackColor
        border.width: root.checked ? 0 : root.trackOutlineWidth
        border.color: root._trackBorderColor

        Behavior on color {
            enabled: root._ready && M3Motion.activeFor(root)
            ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on border.color {
            enabled: root._ready && M3Motion.activeFor(root)
            ColorAnim {
                speed: M3Motion.fast
            }
        }

        // Dual-stroke focus ring bound cleanly to the 52x32 pill track (never clips).
        FocusIndicator {
            id: trackFocusRing
            active: root.enabled && root.activeFocus
            radius: track.radius
        }
    }

    // 40dp circular state layer centered on the handle.
    Item {
        id: handleAnchor

        x: root.handleCenterX
        y: root.trackHeight / 2
        width: 0
        height: 0

        Behavior on x {
            enabled: root._ready && !root._dragging && M3Motion.activeFor(root)
            SpatialAnim {
                speed: M3Motion.fast
            }
        }

        StateLayer {
            id: stateLayer

            x: -root.stateLayerSize / 2
            y: -root.stateLayerSize / 2
            width: root.stateLayerSize
            height: root.stateLayerSize
            radius: root.stateLayerSize / 2
            enabled: root.enabled
            showFocusRing: false
            color: root.checked ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurface
            hovered: root.hovered
            focused: root.activeFocus
            pressed: root.pressed
        }

        Rectangle {
            id: handle

            x: -width / 2
            y: -height / 2
            width: root.handleDiameter
            height: root.handleDiameter
            radius: width / 2
            color: root._handleColor

            Behavior on color {
                enabled: root._ready && M3Motion.activeFor(root)
                ColorAnim {
                    speed: M3Motion.fast
                }
            }

            Behavior on width {
                enabled: root._ready && M3Motion.activeFor(root)
                SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            Behavior on height {
                enabled: root._ready && M3Motion.activeFor(root)
                SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.hasActiveIcon
                text: root.activeIcon
                iconSize: root.handleIconSize
                color: root._iconColor
                glyphWeight: Font.DemiBold
                opacity: root.hasActiveIcon ? 1 : 0

                Behavior on opacity {
                    enabled: root._ready && M3Motion.activeFor(root)
                    EffectsAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }
    }

    MouseArea {
        id: mouseArea

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: -root._extraHitY
        anchors.bottomMargin: -root._extraHitY
        enabled: root.enabled
        hoverEnabled: true
        preventStealing: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPressed: mouse => {
            root._pressStartX = mouse.x;
            root._dragging = false;
            root._dragCenterX = root._targetCenterX;
            stateLayer.startRipple(root.stateLayerSize / 2, root.stateLayerSize / 2);
        }

        onPositionChanged: mouse => {
            if (!pressed)
                return;
            if (!root._dragging && Math.abs(mouse.x - root._pressStartX) > 4)
                root._dragging = true;
            if (root._dragging) {
                root._dragCenterX = Math.max(root._minCenterX, Math.min(root._maxCenterX, mouse.x));
            }
        }

        onReleased: mouse => {
            stateLayer.finishRipple();
            if (root._dragging) {
                const nextChecked = root._dragCenterX >= root.trackWidth / 2;
                root._dragging = false;
                if (nextChecked !== root.checked) {
                    root.checked = nextChecked;
                    root.toggled(root.checked);
                }
            } else {
                root._toggle();
            }
        }

        onCanceled: {
            root._dragging = false;
            stateLayer.clearRipple();
        }
    }
}
