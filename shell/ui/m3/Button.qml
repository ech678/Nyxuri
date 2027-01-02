pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical Button (XS–XL, 5 color styles, Round/Square,
// Default & Toggle with press/select shape morph). Built on ButtonSurface +
// M3 Text primitive (zero QtQuick.Controls, zero Qt5Compat, zero legacy dialects).
Item {
    id: root

    property string size: "s"              // "xs" | "s" | "m" | "l" | "xl"
    property string variant: "filled"      // "filled" | "tonal" | "elevated" | "outlined" | "text"
    property string tone: "default"        // "default" | "error"
    property string shape: "round"         // "round" | "square"
    property bool toggleable: false
    property bool autoToggle: true
    property bool checked: false
    property real minWidth: 0
    property string text: ""
    property string icon: ""
    property bool iconFilled: false
    property string accessibleName: ""
    property bool forcePressed: false
    property bool forceHovered: false

    // Per-corner token overrides (>= 0 overrides computed corner radius; used by ButtonGroup).
    property real overrideTopLeftRadius: -1
    property real overrideTopRightRadius: -1
    property real overrideBottomLeftRadius: -1
    property real overrideBottomRightRadius: -1
    // Animated width adjustment injected by Standard ButtonGroup during neighbor compression.
    property real extraWidthDelta: 0

    readonly property bool pressed: mouseArea.pressed || root.forcePressed
    readonly property bool hovered: mouseArea.containsMouse || root.forceHovered
    readonly property bool effectiveToggleable: root.toggleable && root.variant !== "text"
    readonly property bool isSelected: root.effectiveToggleable && root.checked
    readonly property bool hasIcon: root.icon.length > 0
    readonly property bool hasText: root.text.length > 0

    readonly property var _spec: {
        switch (root.size) {
        case "xs":
            return {
                h: 32, hPad: 16, textHPad: 12, icon: 20, gap: 8, outline: 1,
                sqRad: M3Tokens.shape.medium, pressRad: M3Tokens.shape.small,
                role: "labelLarge"
            };
        case "m":
            return {
                h: 56, hPad: 24, textHPad: 16, icon: 24, gap: 8, outline: 1,
                sqRad: M3Tokens.shape.large, pressRad: M3Tokens.shape.medium,
                role: "titleMedium"
            };
        case "l":
            return {
                h: 96, hPad: 48, textHPad: 24, icon: 32, gap: 12, outline: 2,
                sqRad: M3Tokens.shape.extraLarge, pressRad: M3Tokens.shape.large,
                role: "headlineSmall"
            };
        case "xl":
            return {
                h: 136, hPad: 64, textHPad: 32, icon: 40, gap: 16, outline: 3,
                sqRad: M3Tokens.shape.extraLarge, pressRad: M3Tokens.shape.large,
                role: "headlineLarge"
            };
        default: // "s"
            return {
                h: 40, hPad: 16, textHPad: 12, icon: 20, gap: 8, outline: 1,
                sqRad: M3Tokens.shape.medium, pressRad: M3Tokens.shape.small,
                role: "labelLarge"
            };
        }
    }

    readonly property int containerHeight: M3Tokens.dp(root._spec.h)
    readonly property int horizontalPadding: M3Tokens.dp(root.variant === "text" ? root._spec.textHPad : root._spec.hPad)
    readonly property int iconSize: M3Tokens.dp(root._spec.icon)
    readonly property int iconLabelSpace: M3Tokens.dp(root._spec.gap)
    readonly property int outlineWidth: M3Tokens.dp(root._spec.outline)
    readonly property real baseWidth: Math.max(root.minWidth, root.containerHeight, contentRow.implicitWidth + root.horizontalPadding * 2)

    readonly property int elevation: {
        if (root.variant !== "elevated" || !root.enabled)
            return 0;
        return (root.hovered && !root.pressed) ? 2 : 1;
    }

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
            if (root.variant === "text")
                return "transparent";
            if (root.variant === "outlined" && !root.isSelected)
                return "transparent";
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledButtonContainer);
        }
        const isErr = root.tone === "error";
        if (root.effectiveToggleable) {
            if (root.isSelected) {
                switch (root.variant) {
                case "tonal":
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3secondary;
                case "outlined":
                    return M3Tokens.color.m3inverseSurface;
                default: // filled, elevated
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
                }
            } else {
                switch (root.variant) {
                case "filled":
                    return M3Tokens.color.m3surfaceContainer;
                case "tonal":
                    return isErr ? M3Tokens.color.m3errorContainer : M3Tokens.color.m3secondaryContainer;
                case "elevated":
                    return M3Tokens.color.m3surfaceContainerLow;
                default: // outlined
                    return "transparent";
                }
            }
        }
        switch (root.variant) {
        case "tonal":
            return isErr ? M3Tokens.color.m3errorContainer : M3Tokens.color.m3secondaryContainer;
        case "elevated":
            return M3Tokens.color.m3surfaceContainerLow;
        case "outlined":
        case "text":
            return "transparent";
        default: // filled
            return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
        }
    }

    readonly property color _contentColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        const isErr = root.tone === "error";
        if (root.effectiveToggleable) {
            if (root.isSelected) {
                switch (root.variant) {
                case "tonal":
                    return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onSecondary;
                case "outlined":
                    return M3Tokens.color.m3inverseOnSurface;
                default: // filled, elevated
                    return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onPrimary;
                }
            } else {
                switch (root.variant) {
                case "elevated":
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
                case "tonal":
                    return isErr ? M3Tokens.color.m3onErrorContainer : M3Tokens.color.m3onSecondaryContainer;
                default: // filled, outlined
                    return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant;
                }
            }
        }
        switch (root.variant) {
        case "tonal":
            return isErr ? M3Tokens.color.m3onErrorContainer : M3Tokens.color.m3onSecondaryContainer;
        case "elevated":
        case "text":
            return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
        case "outlined":
            return isErr ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant;
        default: // filled
            return isErr ? M3Tokens.color.m3onError : M3Tokens.color.m3onPrimary;
        }
    }

    readonly property color _stateLayerColor: {
        if (root.isSelected || root.variant === "filled" || root.variant === "tonal")
            return root._contentColor;
        return root.tone === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3primary;
    }

    readonly property bool _showOutline: root.variant === "outlined" && !(root.enabled && root.isSelected)
    readonly property color _outlineColor: root.enabled
        ? (root.tone === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3outline)
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer)

    readonly property real _extraHitY: Math.max(0, (M3Tokens.size.touchTarget - root.containerHeight) / 2)

    property bool _ready: false

    signal clicked()
    signal toggled(bool checked)

    function _activate() {
        if (!root.enabled)
            return;
        if (root.effectiveToggleable && root.autoToggle) {
            root.checked = !root.checked;
            root.toggled(root.checked);
        }
        root.clicked();
    }

    implicitWidth: Math.max(contentRow.implicitWidth + root.iconLabelSpace, root.baseWidth + root.extraWidthDelta)
    implicitHeight: root.containerHeight
    focus: false
    activeFocusOnTab: root.enabled

    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : root.text
    Accessible.checkable: root.effectiveToggleable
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
        elevation: root.elevation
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

        Row {
            id: contentRow

            anchors.centerIn: parent
            spacing: root.hasIcon && root.hasText ? root.iconLabelSpace : 0

            MaterialSymbol {
                visible: root.hasIcon
                anchors.verticalCenter: parent.verticalCenter
                text: root.icon
                iconSize: root.iconSize
                color: root._contentColor
                fill: root.effectiveToggleable ? (root.checked ? 1 : 0) : (root.iconFilled ? 1 : 0)
                glyphWeight: (root.effectiveToggleable && root.checked) ? Font.DemiBold : Font.Normal
                animateFill: root.effectiveToggleable && M3Motion.enabled

                Behavior on color {
                    enabled: root._ready && M3Motion.enabled && !M3Motion.colorAnimationsSuppressed
                    ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            Label {
                visible: root.hasText
                anchors.verticalCenter: parent.verticalCenter
                role: root._spec.role
                text: root.text
                color: root._contentColor
                maximumLineCount: 1
                elide: Text.ElideRight

                Behavior on color {
                    enabled: root._ready && M3Motion.enabled
                    ColorAnim {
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
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPressed: mouse => {
            const localX = Math.max(0, Math.min(surface.width, mouse.x));
            const localY = Math.max(0, Math.min(surface.height, mouse.y - root._extraHitY));
            surface.startRipple(localX, localY);
        }
        onReleased: surface.finishRipple()
        onCanceled: surface.clearRipple()
        onClicked: root._activate()
    }
}
