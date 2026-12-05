// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Extras/BarPill.qml
// + BarPillHorizontal.qml + BarPillVertical.qml
// SPDX-License-Identifier: MIT
//
// Unified dual-orientation expandable capsule pill for atomic bar widgets:
// renders a compact icon pill in collapsed state (`displayMode: "onhover"` or
// `"alwaysHide"`), smoothly revealing text + suffix on hover or `forceOpen`
// (`displayMode: "always"`). Uses explicit geometry rather than conditional
// anchors so vertical/horizontal axis swaps remain warning-free.

import QtQuick
import qs.commons
import qs.services
import qs.ui

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property bool vertical: false
    property string icon: ""
    property string text: ""
    property string suffix: ""
    property string tooltipText: ""

    // "always" | "onhover" | "alwaysHide"
    property string displayMode: "onhover"
    property bool autoHide: false
    property bool oppositeDirection: false
    property string iconPosition: ""
    property bool rotateText: false
    property bool hovered: false

    property color pillColor: "transparent"
    property color iconColor: Appearance.colors.colOnLayer1
    property color textColor: Appearance.colors.colOnLayer1
    property color hoverColor: Appearance.colors.colLayer1Hover

    property real customRadius: {
        const r = root.widgetEntry && root.widgetEntry.overrides ? root.widgetEntry.overrides.radius : undefined;
        if (r !== undefined && Number(r) >= 0)
            return Number(r);
        if ((root.barAxes.capsuleRadius === "px" || root.barAxes.widgetStyle === "separate") && (root.barAxes.widgetRadius ?? -1) >= 0)
            return Number(root.barAxes.widgetRadius);
        return -1;
    }
    property real capsuleHeight: Math.max(20, PersonalizationConfig.resolvedBarHeight(root.barAxes) - ((root.widgetEntry?.overrides?.verticalInset ?? root.barAxes.capsuleVerticalInset ?? 4) * 2))
    property real iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
    property real fontPixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
    property string fontFamily: Appearance.font.main

    readonly property bool forceOpen: root.displayMode === "always"
    readonly property bool forceClose: root.displayMode === "alwaysHide"
    readonly property bool collapseToIcon: root.forceClose && !root.forceOpen
    readonly property bool hasIcon: root.icon !== ""
    readonly property bool hasText: root.text !== ""

    property bool showPill: false
    readonly property bool revealed: root.hasText && !root.forceClose && (root.forceOpen || root.showPill)

    signal shown
    signal hidden
    signal clicked(int button)
    signal wheeled(int delta)

    function show(): void {
        if (!root.showPill && root.hasText) {
            root.showPill = true;
            root.shown();
        }
        hideTimer.stop();
    }

    function hide(): void {
        if (root.forceOpen)
            return;
        if (root.showPill) {
            root.showPill = false;
            root.hidden();
        }
        hideTimer.stop();
    }

    function showDelayed(): void {
        root.show();
        if (root.autoHide && !root.forceOpen)
            hideTimer.restart();
    }

    readonly property real padH: NexusStyle.padding.small
    readonly property real padV: NexusStyle.padding.extraSmall
    readonly property real iconExtent: root.hasIcon ? root.capsuleHeight : 0
    readonly property real textBlockW: root.hasText ? Math.ceil(labelText.implicitWidth + root.padH * 2) : 0
    readonly property real textBlockH: root.hasText ? Math.ceil(labelText.implicitHeight + root.padV * 2) : 0

    // Horizontal vs vertical revealed pill extents
    readonly property real horizTextTargetW: root.collapseToIcon ? 0 : (root.revealed ? Math.max(1, root.textBlockW) : 0)
    readonly property real vertTextTargetW: root.collapseToIcon ? root.capsuleHeight : (root.revealed ? (root.rotateText ? root.capsuleHeight : Math.max(root.capsuleHeight, root.textBlockW)) : 0)
    readonly property real vertTextTargetH: root.collapseToIcon ? 0 : (root.revealed ? (root.rotateText ? Math.max(1, labelText.implicitWidth + root.padH * 2) : Math.max(1, root.textBlockH)) : 0)

    property real animHorizTextW: root.horizTextTargetW
    property real animVertTextH: root.vertTextTargetH

    Behavior on animHorizTextW {
        NumberAnimation {
            duration: 200
            easing.type: Easing.OutCubic
        }
    }
    Behavior on animVertTextH {
        NumberAnimation {
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    readonly property bool iconAtStart: (root.iconPosition === "left" || root.iconPosition === "right") ? (root.iconPosition === "left") : !root.oppositeDirection

    implicitWidth: root.vertical ? Math.max(root.capsuleHeight, root.revealed && !root.rotateText ? Math.min(root.capsuleHeight + 16, root.textBlockW) : root.capsuleHeight) : Math.max(root.hasIcon ? root.capsuleHeight : 0, (root.hasIcon ? (root.capsuleHeight + Math.max(0, root.animHorizTextW - 4)) : root.animHorizTextW))
    implicitHeight: root.vertical ? (root.hasIcon ? (root.capsuleHeight + Math.max(0, root.animVertTextH - 4)) : root.animVertTextH) : root.capsuleHeight

    Timer {
        id: hideTimer
        interval: 2200
        repeat: false
        onTriggered: {
            if (!root.hovered && !root.forceOpen)
                root.hide();
        }
    }

    Rectangle {
        id: capsuleBg
        x: 0
        y: 0
        width: root.implicitWidth
        height: root.implicitHeight
        radius: root.customRadius >= 0 ? root.customRadius : (root.capsuleHeight / 2)
        color: root.hovered ? root.hoverColor : root.pillColor
    }

    // Text label item positioned to complement the icon circle
    Item {
        id: textClip
        clip: true
        x: root.vertical ? 0 : (root.hasIcon ? (root.iconAtStart ? (root.capsuleHeight - 4) : 0) : 0)
        y: root.vertical ? (root.hasIcon ? (root.iconAtStart ? (root.capsuleHeight - 4) : 0) : 0) : 0
        width: root.vertical ? root.implicitWidth : Math.max(0, root.animHorizTextW)
        height: root.vertical ? Math.max(0, root.animVertTextH) : root.capsuleHeight

        StyledText {
            id: labelText
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            rotation: root.vertical && root.rotateText ? -90 : 0
            text: root.text + (root.suffix || "")
            color: root.textColor
            font.family: root.fontFamily
            font.pixelSize: root.fontPixelSize
            font.features: ({
                    "tnum": 1
                })
            opacity: root.revealed ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    Item {
        id: iconHolder
        visible: root.hasIcon
        x: root.vertical ? (root.implicitWidth - width) / 2 : (root.iconAtStart ? 0 : Math.max(0, root.implicitWidth - width))
        y: root.vertical ? (root.iconAtStart ? 0 : Math.max(0, root.implicitHeight - height)) : 0
        width: root.capsuleHeight
        height: root.capsuleHeight

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            iconSize: root.iconSize
            color: root.iconColor
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onEntered: {
            root.hovered = true;
            if (!root.forceOpen && !root.forceClose && root.hasText)
                root.show();
        }
        onExited: {
            root.hovered = false;
            if (!root.forceOpen)
                root.hide();
        }
        onClicked: mouse => root.clicked(mouse.button)
        onWheel: wheel => root.wheeled(wheel.angleDelta.y)
    }

    PopupToolTip {
        text: root.tooltipText
        extraVisibleCondition: root.hovered && root.tooltipText !== ""
    }
}
