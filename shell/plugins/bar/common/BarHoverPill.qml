// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Extras/BarPill*.qml + Noctalia v5 peek
// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.services
import qs.ui.m3 as M3
import qs.ui.containers

// Pure expandable content host (icon slot + smoothly clipped text region).
// Supports Noctalia v5 `glyphPosition` ("before" | "after"), `peekDelayMs`,
// `showGlyph`, `customLabel`, and `showTooltip`. Zero legacy/NexusStyle refs.
Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property bool vertical: false
    property string icon: ""
    property real iconFill: 0
    property string text: ""
    property string suffix: ""
    property string tooltipText: ""
    property bool showTooltip: true

    property string displayMode: "onhover"
    property bool autoHide: false
    property bool oppositeDirection: false
    property string iconPosition: ""
    property int peekDelayMs: 0
    property bool rotateText: false
    property bool hovered: false

    property color iconColor: Appearance.colors.colOnLayer1
    property color textColor: Appearance.colors.colOnLayer1

    readonly property real capsuleFraction: Math.max(0.1, Math.min(1.0, Number(root.barAxes ? root.barAxes.capsuleThickness : 0.78)))
    property real capsuleHeight: Math.max(16, Math.round(PersonalizationConfig.resolvedBarThickness(root.barAxes) * root.capsuleFraction))
    property real iconSize: 18 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
    property real fontPixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
    property string fontFamily: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
    property int fontWeight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)

    readonly property bool showGlyphAllowed: !(root.widgetEntry && root.widgetEntry.overrides && root.widgetEntry.overrides.showGlyph === false)
    readonly property string effectiveCustomLabel: root.widgetEntry && root.widgetEntry.overrides ? String(root.widgetEntry.overrides.customLabel || "") : ""
    readonly property string displayText: root.effectiveCustomLabel !== "" ? root.effectiveCustomLabel : (root.text + root.suffix)
    readonly property bool forceOpen: root.displayMode === "always"
    readonly property bool forceClose: root.displayMode === "alwaysHide"
    readonly property bool collapseToIcon: root.forceClose && !root.forceOpen
    readonly property bool hasIcon: root.showGlyphAllowed && root.icon !== ""
    readonly property bool hasText: root.displayText !== ""

    property bool showPill: false
    readonly property bool revealed: root.hasText && !root.forceClose && (root.forceOpen || root.showPill)
    readonly property bool circularWhenCompact: !root.revealed && root.hasIcon

    default property alias badgeOverlay: iconOverlaySlot.data

    readonly property real animTextW: Math.max(0, Math.round(root.animHorizTextW))
    readonly property real animTextH: Math.max(0, Math.round(root.animVertTextH))
    readonly property real innerGap: root.hasIcon ? Math.min(4, Math.round((root.vertical ? root.animTextH : root.animTextW) * 0.5)) : 0
    readonly property real textTargetW: root.collapseToIcon ? 0 : (root.revealed ? Math.max(1, Math.ceil(labelText.implicitWidth)) : 0)
    readonly property real textTargetH: root.collapseToIcon ? 0 : (root.revealed ? (root.rotateText ? Math.max(1, Math.ceil(labelText.implicitWidth)) : Math.max(1, Math.ceil(labelText.implicitHeight))) : 0)
    property real animHorizTextW: root.textTargetW
    property real animVertTextH: root.textTargetH

    Behavior on animHorizTextW {
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    Behavior on animVertTextH {
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    readonly property real iconW: root.hasIcon ? Math.ceil(Math.max(root.iconSize, iconSymbol.implicitWidth)) : 0
    readonly property real iconH: root.hasIcon ? Math.ceil(Math.max(root.iconSize, iconSymbol.implicitHeight)) : 0
    readonly property bool iconAtStart: {
        if (root.iconPosition === "left" || root.iconPosition === "before")
            return true;
        if (root.iconPosition === "right" || root.iconPosition === "after")
            return false;
        return !root.oppositeDirection;
    }

    Timer {
        id: peekDelayTimer
        interval: Math.max(1, root.peekDelayMs)
        repeat: false
        onTriggered: {
            if (root.hovered && root.displayMode === "onhover")
                root.showPill = true;
        }
    }

    onAutoHideChanged: {
        if (root.autoHide && root.revealed)
            hideTimer.restart();
        else
            hideTimer.stop();
    }
    onTextChanged: {
        if (root.autoHide && root.hasText) {
            root.showPill = true;
            hideTimer.restart();
        }
    }
    onHoveredChanged: {
        if (root.displayMode === "onhover") {
            if (root.hovered) {
                if (root.peekDelayMs > 0)
                    peekDelayTimer.restart();
                else
                    root.showPill = true;
            } else {
                peekDelayTimer.stop();
                root.showPill = false;
            }
        }
        if (root.hovered)
            hideTimer.stop();
        else if (root.autoHide && root.revealed)
            hideTimer.restart();
    }

    implicitWidth: {
        if (root.vertical)
            return Math.max(root.iconW, root.animTextW > 0 && !root.rotateText ? Math.min(root.capsuleHeight + 12, Math.ceil(labelText.implicitWidth)) : root.iconW);
        if (!root.hasIcon)
            return root.animTextW;
        return root.iconW + (root.animTextW > 0 ? (root.innerGap + root.animTextW) : 0);
    }

    implicitHeight: {
        if (!root.vertical)
            return Math.max(root.iconH, root.hasText && root.animTextW > 0 ? Math.ceil(labelText.implicitHeight) : 0);
        if (!root.hasIcon)
            return root.animTextH;
        return root.iconH + (root.animTextH > 0 ? (root.innerGap + root.animTextH) : 0);
    }

    Timer {
        id: hideTimer
        interval: 2500
        onTriggered: {
            if (!root.hovered && root.displayMode !== "always")
                root.showPill = false;
        }
    }

    Item {
        id: iconHolder
        visible: root.hasIcon
        width: root.iconW
        height: root.iconH
        x: root.vertical ? Math.round((parent.width - width) / 2) : (root.iconAtStart ? 0 : Math.max(0, parent.width - width))
        y: root.vertical ? (root.iconAtStart ? 0 : Math.max(0, parent.height - height)) : Math.round((parent.height - height) / 2)

        MaterialSymbol {
            id: iconSymbol
            anchors.centerIn: parent
            text: root.icon
            iconSize: root.iconSize
            fill: root.iconFill
            color: root.iconColor
        }

        Item {
            id: iconOverlaySlot
            anchors.fill: parent
        }
    }

    Item {
        id: textClip
        clip: true
        width: root.vertical ? parent.width : root.animTextW
        height: root.vertical ? root.animTextH : parent.height
        x: root.vertical ? 0 : (root.iconAtStart ? (root.hasIcon ? iconHolder.width + root.innerGap : 0) : 0)
        y: root.vertical ? (root.iconAtStart ? (root.hasIcon ? iconHolder.height + root.innerGap : 0) : 0) : 0
        opacity: {
            const cur = root.vertical ? root.animTextH : root.animTextW;
            const denom = Math.max(12, root.vertical ? root.textTargetH : root.textTargetW);
            return Math.max(0, Math.min(1, cur / denom));
        }

        StyledText {
            id: labelText
            x: root.vertical ? Math.round((parent.width - width) / 2) : (root.iconAtStart ? 0 : Math.round(parent.width - width))
            y: root.vertical ? (root.iconAtStart ? 0 : Math.round(parent.height - height)) : Math.round((parent.height - height) / 2)
            rotation: root.vertical && root.rotateText ? 90 : 0
            text: root.displayText
            font.pixelSize: root.fontPixelSize
            font.family: root.fontFamily
            font.weight: root.fontWeight
            color: root.textColor
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        onEntered: root.hovered = true
        onExited: root.hovered = false
    }

    PopupToolTip {
        text: root.tooltipText
        extraVisibleCondition: root.showTooltip && root.hovered && root.tooltipText !== "" && (!root.revealed || root.tooltipText !== root.displayText)
    }
}
