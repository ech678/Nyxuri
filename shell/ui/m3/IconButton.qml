pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical IconButton (XS–XL, 3 width variants,
// 4 color styles, Round/Square, Default & Toggle with fill + weight + shape morph).
// Built on ButtonSurface (zero QtQuick.Controls, zero Qt5Compat, zero legacy dialects).
Item {
    id: root

    property string size: "s"              // "xs" | "s" | "m" | "l" | "xl"
    property string widthVariant: "default" // "narrow" | "default" | "wide"
    property string variant: "standard"    // "filled" | "tonal" | "outlined" | "standard"
    property string tone: "default"        // "default" | "error" | "onErrorContainer"
    property color contentColorOverride: "transparent"
    property string shape: "round"         // "round" | "square"
    property bool toggleable: false
    property bool autoToggle: true
    property bool checked: false
    property real minWidth: 0
    property string icon: ""
    property string accessibleName: ""
    property bool forcePressed: false
    property bool forceHovered: false
    property bool expandTouchTarget: true

    property real overrideTopLeftRadius: -1
    property real overrideTopRightRadius: -1
    property real overrideBottomLeftRadius: -1
    property real overrideBottomRightRadius: -1
    property real extraWidthDelta: 0

    readonly property bool pressed: mouseArea.pressed || root.forcePressed
    readonly property bool hovered: mouseArea.containsMouse || root.forceHovered
    readonly property bool isSelected: root.toggleable && root.checked
    readonly property int iconFill: root.toggleable ? (root.checked ? 1 : 0) : 1
    readonly property int iconWeight: (root.toggleable && root.checked) ? Font.DemiBold : Font.Normal

    readonly property var _spec: {
        switch (root.size) {
        case "xs":
            return {
                h: 32, icon: 20, narrow: 4, def: 6, wide: 10, outline: 1,
                sqRad: M3Tokens.shape.medium, pressRad: M3Tokens.shape.small
            };
        case "m":
            return {
                h: 56, icon: 24, narrow: 12, def: 16, wide: 24, outline: 1,
                sqRad: M3Tokens.shape.large, pressRad: M3Tokens.shape.medium
            };
        case "l":
            return {
                h: 96, icon: 32, narrow: 16, def: 32, wide: 48, outline: 2,
                sqRad: M3Tokens.shape.extraLarge, pressRad: M3Tokens.shape.large
            };
        case "xl":
            return {
                h: 136, icon: 40, narrow: 32, def: 48, wide: 72, outline: 3,
                sqRad: M3Tokens.shape.extraLarge, pressRad: M3Tokens.shape.large
            };
        default: // "s"
            return {
                h: 40, icon: 24, narrow: 4, def: 8, wide: 14, outline: 1,
                sqRad: M3Tokens.shape.medium, pressRad: M3Tokens.shape.small
            };
        }
    }

    readonly property int containerHeight: M3Tokens.dp(root._spec.h)
    readonly property int iconSize: M3Tokens.dp(root._spec.icon)
    readonly property int horizontalPadding: M3Tokens.dp(
        root.widthVariant === "narrow" ? root._spec.narrow
        : root.widthVariant === "wide" ? root._spec.wide
        : root._spec.def
    )
    readonly property int outlineWidth: M3Tokens.dp(root._spec.outline)
    readonly property real baseWidth: Math.max(root.minWidth, root.iconSize + root.horizontalPadding * 2)

    readonly property real restingRadiusToken: {
        const isSquareResting = root.shape === "square";
        const useSquare = root.isSelected ? !isSquareResting : isSquareResting;
        return useSquare ? root._spec.sqRad : M3Tokens.shape.full;
    }
    readonly property real activeRadiusToken: root.pressed ? root._spec.pressRad : root.restingRadiusToken

    function _cornerToken(overrideVal) {
        if (overrideVal >= 0)
            return root.pressed ? Math.min(overrideVal, root._spec.pressRad) : overrideVal;
        return root.activeRadiusToken;
    }

    readonly property real targetTopLeftRadius: M3Tokens.resolvedRadius(root._cornerToken(root.overrideTopLeftRadius), surface.width, surface.height)
    readonly property real targetTopRightRadius: M3Tokens.resolvedRadius(root._cornerToken(root.overrideTopRightRadius), surface.width, surface.height)
    readonly property real targetBottomLeftRadius: M3Tokens.resolvedRadius(root._cornerToken(root.overrideBottomLeftRadius), surface.width, surface.height)
    readonly property real targetBottomRightRadius: M3Tokens.resolvedRadius(root._cornerToken(root.overrideBottomRightRadius), surface.width, surface.height)

    readonly property color _containerColor: {
        if (!root.enabled) {
            if (root.variant === "standard" || (root.variant === "outlined" && !root.isSelected))
                return "transparent";
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledButtonContainer);
        }
        if (root.tone === "onErrorContainer")
            return "transparent";
        const isErr = root.tone === "error";
        if (root.toggleable) {
            if (root.isSelected) {
                switch (root.variant) {
                case "tonal":
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3secondary;
                case "outlined":
                    return M3Tokens.color.m3inverseSurface;
                case "standard":
                    return "transparent";
                default: // filled
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
                }
            } else {
                switch (root.variant) {
                case "filled":
                    return M3Tokens.color.m3surfaceContainer;
                case "tonal":
                    return isErr ? M3Tokens.color.m3errorContainer : M3Tokens.color.m3secondaryContainer;
                default: // outlined, standard
                    return "transparent";
                }
            }
        }
        switch (root.variant) {
        case "filled":
            return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
        case "tonal":
            return isErr ? M3Tokens.color.m3errorContainer : M3Tokens.color.m3secondaryContainer;
        default: // outlined, standard
            return "transparent";
        }
    }

    readonly property color _contentColor: {
        if (!root.enabled)
            return Qt.alpha(root.contentColorOverride.a > 0 ? root.contentColorOverride : M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        if (root.contentColorOverride.a > 0)
            return root.contentColorOverride;
        if (root.tone === "onErrorContainer")
            return M3Tokens.color.m3onErrorContainer;
        const isErr = root.tone === "error";
        if (root.toggleable) {
            if (root.isSelected) {
                switch (root.variant) {
                case "filled":
                    return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onPrimary;
                case "tonal":
                    return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onSecondary;
                case "outlined":
                    return M3Tokens.color.m3inverseOnSurface;
                default: // standard
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
                }
            } else {
                if (isErr)
                    return root.variant === "tonal" ? M3Tokens.color.m3onErrorContainer : M3Tokens.color.m3error;
                return root.variant === "tonal"
                    ? M3Tokens.color.m3onSecondaryContainer
                    : M3Tokens.color.m3onSurfaceVariant;
            }
        }
        switch (root.variant) {
        case "filled":
            return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onPrimary;
        case "tonal":
            return isErr ? M3Tokens.color.m3onErrorContainer : M3Tokens.color.m3onSecondaryContainer;
        default: // outlined, standard
            return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant;
        }
    }

    readonly property color _stateLayerColor: {
        if (root.contentColorOverride.a > 0)
            return root.contentColorOverride;
        if (!root.isSelected && root.tone === "default" && (root.variant === "outlined" || root.variant === "standard"))
            return M3Tokens.color.m3primary;
        return root._contentColor;
    }

    readonly property bool _showOutline: root.variant === "outlined" && !(root.enabled && root.isSelected)
    readonly property color _outlineColor: root.enabled
        ? (root.tone === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3outline)
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer)

    readonly property real _extraHitX: root.expandTouchTarget ? Math.max(0, (M3Tokens.size.touchTarget - root.implicitWidth) / 2) : 0
    readonly property real _extraHitY: root.expandTouchTarget ? Math.max(0, (M3Tokens.size.touchTarget - root.containerHeight) / 2) : 0

    property bool _ready: false

    signal clicked()
    signal toggled(bool checked)

    function _activate() {
        if (!root.enabled)
            return;
        if (root.toggleable && root.autoToggle) {
            root.checked = !root.checked;
            root.toggled(root.checked);
        }
        root.clicked();
    }

    implicitWidth: Math.max(root.iconSize + M3Tokens.dp(4), root.baseWidth + root.extraWidthDelta)
    implicitHeight: root.containerHeight
    focus: false
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName
    Accessible.checkable: root.toggleable
    Accessible.checked: root.checked
    Accessible.focusable: root.enabled
    Accessible.onPressAction: root._activate()

    Component.onCompleted: Qt.callLater(() => {
        if (root) root._ready = true;
    })

    Keys.onSpacePressed: event => {
        event.accepted = true;
        root._activate();
    }
    Keys.onReturnPressed: event => {
        event.accepted = true;
        root._activate();
    }
    Keys.onEnterPressed: event => {
        event.accepted = true;
        root._activate();
    }

    Behavior on extraWidthDelta {
        enabled: root._ready && M3Motion.activeFor(root)
        SpatialAnim {
            speed: M3Motion.fast
        }
    }

    ButtonSurface {
        id: surface

        anchors.fill: parent
        enabled: root.enabled
        surfaceColor: root._containerColor
        stateLayerColor: root._stateLayerColor
        hovered: root.hovered
        focused: root.activeFocus
        pressed: root.pressed
        topLeftRadius: root.targetTopLeftRadius
        topRightRadius: root.targetTopRightRadius
        bottomLeftRadius: root.targetBottomLeftRadius
        bottomRightRadius: root.targetBottomRightRadius
        border.width: root._showOutline ? root.outlineWidth : 0
        border.color: root._showOutline ? root._outlineColor : "transparent"

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            iconSize: root.iconSize
            color: root._contentColor
            fill: root.iconFill
            glyphWeight: root.iconWeight
            animateFill: root.toggleable && M3Motion.enabled

            Behavior on color {
                enabled: root._ready && M3Motion.enabled && !M3Motion.colorAnimationsSuppressed
                ColorAnim {
                    speed: M3Motion.fast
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
        anchors.leftMargin: -root._extraHitX
        anchors.rightMargin: -root._extraHitX
        anchors.topMargin: -root._extraHitY
        anchors.bottomMargin: -root._extraHitY
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPressed: mouse => {
            const localX = Math.max(0, Math.min(surface.width, mouse.x - root._extraHitX));
            const localY = Math.max(0, Math.min(surface.height, mouse.y - root._extraHitY));
            surface.startRipple(localX, localY);
        }
        onReleased: surface.finishRipple()
        onCanceled: surface.clearRipple()
        onClicked: root._activate()
    }
}
