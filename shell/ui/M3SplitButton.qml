import QtQuick
import qs.commons
import qs.ui

// Material 3 Expressive canonical SplitButton (XS-XL, 4 color styles,
// asymmetric inner corners + Standard-scheme 180-degree rotating chevron).
// Pure QtQuick — zero QtQuick.Controls or legacy dialects.
Item {
    id: root

    property string size: "s"          // "xs" | "s" | "m" | "l" | "xl"
    property string variant: "filled"  // "filled" | "tonal" | "elevated" | "outlined"
    property string text: ""
    property string icon: ""
    property bool expanded: false
    property string accessibleActionName: ""
    property string accessibleMenuName: "More options"

    readonly property alias leadingButton: leadSurface
    readonly property alias trailingButton: trailSurface
    readonly property bool hasIcon: root.icon.length > 0
    readonly property bool hasText: root.text.length > 0

    readonly property var _spec: {
        switch (root.size) {
        case "xs":
            return {
                h: 32, gap: 2, leadL: 12, leadR: 10, icon: 20, iconGap: 8,
                innerRad: M3Tokens.shape.extraSmall, pressInnerRad: M3Tokens.shape.small, outline: 1,
                trailIcon: 22, trailL: 13, trailR: 13, chevronOffset: -1,
                type: M3Tokens.type.baseline.labelLarge
            };
        case "m":
            return {
                h: 56, gap: 2, leadL: 24, leadR: 24, icon: 24, iconGap: 8,
                innerRad: M3Tokens.shape.extraSmall, pressInnerRad: M3Tokens.shape.medium, outline: 1,
                trailIcon: 26, trailL: 15, trailR: 15, chevronOffset: -2,
                type: M3Tokens.type.baseline.titleMedium
            };
        case "l":
            return {
                h: 96, gap: 2, leadL: 48, leadR: 48, icon: 32, iconGap: 12,
                innerRad: M3Tokens.shape.small, pressInnerRad: M3Tokens.shape.large, outline: 2,
                trailIcon: 38, trailL: 29, trailR: 29, chevronOffset: -3,
                type: M3Tokens.type.baseline.headlineSmall
            };
        case "xl":
            return {
                h: 136, gap: 2, leadL: 64, leadR: 64, icon: 40, iconGap: 16,
                innerRad: M3Tokens.shape.medium, pressInnerRad: M3Tokens.shape.largeIncreased, outline: 3,
                trailIcon: 50, trailL: 43, trailR: 43, chevronOffset: -6,
                type: M3Tokens.type.baseline.headlineLarge
            };
        default: // "s"
            return {
                h: 40, gap: 2, leadL: 16, leadR: 12, icon: 20, iconGap: 8,
                innerRad: M3Tokens.shape.extraSmall, pressInnerRad: M3Tokens.shape.small, outline: 1,
                trailIcon: 22, trailL: 13, trailR: 13, chevronOffset: -1,
                type: M3Tokens.type.baseline.labelLarge
            };
        }
    }

    readonly property int containerHeight: M3Tokens.dp(root._spec.h)
    readonly property int betweenSpace: M3Tokens.dp(root._spec.gap)
    readonly property int outlineWidth: M3Tokens.dp(root._spec.outline)
    readonly property real chevronOpticalOffset: root.expanded ? 0 : M3Tokens.dp(root._spec.chevronOffset)

    readonly property color _containerColor: {
        if (!root.enabled) {
            return root.variant === "outlined"
                ? "transparent"
                : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledButtonContainer);
        }
        switch (root.variant) {
        case "tonal":
            return M3Tokens.color.m3secondaryContainer;
        case "elevated":
            return M3Tokens.color.m3surfaceContainerLow;
        case "outlined":
            return "transparent";
        default: // filled
            return M3Tokens.color.m3primary;
        }
    }

    readonly property color _contentColor: {
        if (!root.enabled)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        switch (root.variant) {
        case "tonal":
            return M3Tokens.color.m3onSecondaryContainer;
        case "elevated":
            return M3Tokens.color.m3primary;
        case "outlined":
            return M3Tokens.color.m3onSurfaceVariant;
        default: // filled
            return M3Tokens.color.m3onPrimary;
        }
    }

    readonly property bool _showOutline: root.variant === "outlined"
    readonly property color _outlineColor: root.enabled
        ? M3Tokens.color.m3outlineVariant
        : Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer)
    readonly property real _extraHitY: Math.max(0, (M3Tokens.size.touchTarget - root.containerHeight) / 2)

    property bool _ready: false

    signal actionClicked()
    signal menuToggled(bool expanded)

    implicitWidth: row.implicitWidth
    implicitHeight: root.containerHeight
    width: implicitWidth
    height: implicitHeight

    Component.onCompleted: Qt.callLater(() => {
        if (root) root._ready = true;
    })

    Row {
        id: row

        spacing: root.betweenSpace
        height: root.containerHeight

        // Leading action segment
        M3Surface {
            id: leadSurface

            readonly property real innerRad: M3Tokens.resolvedRadius(
                leadMouse.pressed ? root._spec.pressInnerRad : root._spec.innerRad,
                leadSurface.width,
                leadSurface.height
            )
            readonly property real outerRad: M3Tokens.resolvedRadius(M3Tokens.shape.full, leadSurface.width, leadSurface.height)

            width: leadContent.implicitWidth + M3Tokens.dp(root._spec.leadL) + M3Tokens.dp(root._spec.leadR)
            height: root.containerHeight
            surfaceColor: root._containerColor
            animateRadius: true
            radiusAnimSpeed: M3Motion.fast
            topLeftRadius: leadSurface.outerRad
            bottomLeftRadius: leadSurface.outerRad
            topRightRadius: leadSurface.innerRad
            bottomRightRadius: leadSurface.innerRad
            border.width: root._showOutline ? root.outlineWidth : 0
            border.color: root._showOutline ? root._outlineColor : "transparent"

            Behavior on topLeftRadius {
                enabled: root._ready && leadSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: leadSurface.radiusAnimSpeed
                }
            }
            Behavior on topRightRadius {
                enabled: root._ready && leadSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: leadSurface.radiusAnimSpeed
                }
            }
            Behavior on bottomLeftRadius {
                enabled: root._ready && leadSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: leadSurface.radiusAnimSpeed
                }
            }
            Behavior on bottomRightRadius {
                enabled: root._ready && leadSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: leadSurface.radiusAnimSpeed
                }
            }
            focus: false
            activeFocusOnTab: root.enabled

            Accessible.role: Accessible.Button
            Accessible.name: root.accessibleActionName.length > 0 ? root.accessibleActionName : root.text
            Accessible.focusable: root.enabled
            Accessible.onPressAction: if (root.enabled) root.actionClicked()

            Keys.onSpacePressed: event => {
                event.accepted = true;
                if (root.enabled)
                    root.actionClicked();
            }
            Keys.onReturnPressed: event => {
                event.accepted = true;
                if (root.enabled)
                    root.actionClicked();
            }

            M3StateLayer {
                id: leadState

                anchors.fill: parent
                enabled: root.enabled
                color: root._contentColor
                hovered: leadMouse.containsMouse
                focused: leadSurface.activeFocus
                pressed: leadMouse.pressed
                topLeftRadius: leadSurface.topLeftRadius
                topRightRadius: leadSurface.topRightRadius
                bottomLeftRadius: leadSurface.bottomLeftRadius
                bottomRightRadius: leadSurface.bottomRightRadius
            }

            Row {
                id: leadContent

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: M3Tokens.dp(root._spec.leadL)
                spacing: root.hasIcon && root.hasText ? M3Tokens.dp(root._spec.iconGap) : 0

                MaterialSymbol {
                    visible: root.hasIcon
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.icon
                    iconSize: M3Tokens.dp(root._spec.icon)
                    color: root._contentColor
                    fill: 1
                }

                Text {
                    visible: root.hasText
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.text
                    color: root._contentColor
                    font.pixelSize: M3Tokens.scaledSize(root._spec.type.size)
                    font.weight: root._spec.type.weight
                    font.letterSpacing: root._spec.type.tracking
                    maximumLineCount: 1
                }
            }

            MouseArea {
                id: leadMouse

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: -root._extraHitY
                anchors.bottomMargin: -root._extraHitY
                enabled: root.enabled
                hoverEnabled: true
                cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                onPressed: mouse => leadState.startRipple(mouse.x, Math.max(0, Math.min(leadSurface.height, mouse.y - root._extraHitY)))
                onReleased: leadState.finishRipple()
                onCanceled: leadState.clearRipple()
                onClicked: if (root.enabled) root.actionClicked()
            }
        }

        // Trailing menu-chevron segment
        M3Surface {
            id: trailSurface

            readonly property real innerRad: M3Tokens.resolvedRadius(
                root.expanded ? M3Tokens.shape.full : (trailMouse.pressed ? root._spec.pressInnerRad : root._spec.innerRad),
                trailSurface.width,
                trailSurface.height
            )
            readonly property real outerRad: M3Tokens.resolvedRadius(M3Tokens.shape.full, trailSurface.width, trailSurface.height)

            // Same background color when expanded; 10% selected state layer shows active state.
            width: M3Tokens.dp(root._spec.trailIcon) + M3Tokens.dp(root._spec.trailL) + M3Tokens.dp(root._spec.trailR)
            height: root.containerHeight
            surfaceColor: root._containerColor
            animateRadius: true
            radiusAnimSpeed: M3Motion.fast
            topLeftRadius: trailSurface.innerRad
            bottomLeftRadius: trailSurface.innerRad
            topRightRadius: trailSurface.outerRad
            bottomRightRadius: trailSurface.outerRad
            border.width: root._showOutline ? root.outlineWidth : 0
            border.color: root._showOutline ? root._outlineColor : "transparent"

            Behavior on topLeftRadius {
                enabled: root._ready && trailSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: trailSurface.radiusAnimSpeed
                }
            }
            Behavior on topRightRadius {
                enabled: root._ready && trailSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: trailSurface.radiusAnimSpeed
                }
            }
            Behavior on bottomLeftRadius {
                enabled: root._ready && trailSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: trailSurface.radiusAnimSpeed
                }
            }
            Behavior on bottomRightRadius {
                enabled: root._ready && trailSurface.animateRadius && M3Motion.enabled
                M3SpatialAnim {
                    speed: trailSurface.radiusAnimSpeed
                }
            }
            focus: false
            activeFocusOnTab: root.enabled

            Accessible.role: Accessible.Button
            Accessible.name: root.accessibleMenuName
            Accessible.checkable: true
            Accessible.checked: root.expanded
            Accessible.focusable: root.enabled
            Accessible.onPressAction: {
                if (root.enabled) {
                    root.expanded = !root.expanded;
                    root.menuToggled(root.expanded);
                }
            }

            Keys.onSpacePressed: event => {
                event.accepted = true;
                if (root.enabled) {
                    root.expanded = !root.expanded;
                    root.menuToggled(root.expanded);
                }
            }
            Keys.onReturnPressed: event => {
                event.accepted = true;
                if (root.enabled) {
                    root.expanded = !root.expanded;
                    root.menuToggled(root.expanded);
                }
            }

            M3StateLayer {
                id: trailState

                anchors.fill: parent
                enabled: root.enabled
                color: root._contentColor
                hovered: trailMouse.containsMouse
                focused: trailSurface.activeFocus
                pressed: trailMouse.pressed
                selectedEnabled: true
                selected: root.expanded
                topLeftRadius: trailSurface.topLeftRadius
                topRightRadius: trailSurface.topRightRadius
                bottomLeftRadius: trailSurface.bottomLeftRadius
                bottomRightRadius: trailSurface.bottomRightRadius
            }

            MaterialSymbol {
                id: chevron

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: root.chevronOpticalOffset
                text: "expand_more"
                iconSize: M3Tokens.dp(root._spec.trailIcon)
                color: root._contentColor
                rotation: root.expanded ? 180 : 0

                // Official M3E spec: split button chevron ALWAYS uses Standard motion scheme.
                Behavior on rotation {
                    enabled: root._ready && M3Motion.enabled
                    M3SpatialAnim {
                        speed: M3Motion.fast
                        schemeOverride: "standard"
                    }
                }

                Behavior on anchors.horizontalCenterOffset {
                    enabled: root._ready && M3Motion.enabled
                    M3SpatialAnim {
                        speed: M3Motion.fast
                        schemeOverride: "standard"
                    }
                }
            }

            MouseArea {
                id: trailMouse

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: -root._extraHitY
                anchors.bottomMargin: -root._extraHitY
                enabled: root.enabled
                hoverEnabled: true
                cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                onPressed: mouse => trailState.startRipple(mouse.x, Math.max(0, Math.min(trailSurface.height, mouse.y - root._extraHitY)))
                onReleased: trailState.finishRipple()
                onCanceled: trailState.clearRipple()
                onClicked: {
                    if (root.enabled) {
                        root.expanded = !root.expanded;
                        root.menuToggled(root.expanded);
                    }
                }
            }
        }
    }
}
