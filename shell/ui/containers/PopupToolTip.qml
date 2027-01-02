pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui.m3 as M3
import "TooltipCoordinator.js" as TooltipCoordinator

// Material Design 3 PlainTooltip (opaque inverseSurface / inverseOnSurface,
// CornerExtraSmall 4dp, 24dp single-line height, 8x4dp padding, 4dp anchor gap).
// Idle instances keep zero resident children, zero resident Loaders, zero
// resident Timers, and perform zero creation-time ancestor walks.
// Arbitrated globally via TooltipCoordinator.js (500ms cold delay, 120ms warm
// handoff, O(1) direct callback preemption).
Item {
    id: root

    property string text: ""
    property int textFormat: Text.AutoText
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    // Negative sentinel defers M3Tokens lookup until the tooltip actually opens.
    property real horizontalPadding: -1
    property real verticalPadding: -1
    property real gap: -1
    property real maxWidth: -1
    property real minHeight: -1
    property int delay: -1
    // Null sentinel defers contextual ancestor walk until the tooltip opens.
    property var anchorEdges: null
    property var anchorGravity: null

    function findContextEdge(item) {
        let current = item;
        while (current !== null && current !== undefined) {
            if (current.popupEdge !== undefined)
                return current.popupEdge;
            current = current.parent;
        }
        return "";
    }

    function edgeToAnchor(edge) {
        switch (edge) {
        case "top":
            return Edges.Bottom;
        case "bottom":
            return Edges.Top;
        case "left":
            return Edges.Right;
        case "right":
            return Edges.Left;
        default:
            return Edges.Top;
        }
    }

    function resolvedAnchorEdges() {
        if (root.anchorEdges !== null && root.anchorEdges !== undefined)
            return root.anchorEdges;
        return root.edgeToAnchor(root.findContextEdge(root.parent));
    }

    function resolvedAnchorGravity(edges) {
        if (root.anchorGravity !== null && root.anchorGravity !== undefined)
            return root.anchorGravity;
        return edges !== undefined ? edges : root.resolvedAnchorEdges();
    }

    readonly property var anchorWindow: root.QsWindow.window
    readonly property bool anchorWindowReady: root.anchorWindow !== null && root.anchorWindow !== undefined && root.anchorWindow.backingWindowVisible
    readonly property bool _parentPressed: root.parent !== null && root.parent !== undefined && root.parent.pressed === true
    // Short-circuit before text.trim() so unhovered dynamic labels do no string work.
    readonly property bool _wantVisible: root.visible && !root._parentPressed && ((root.extraVisibleCondition && (root.parent === null || root.parent.hovered === undefined || root.parent.hovered)) || root.alternativeVisibleCondition) && root.text.trim().length > 0

    property int _token: 0
    property bool _open: false
    property bool _shown: false
    property bool _usingFallback: false
    property string _pendingAction: ""
    property var _popupObj: null
    property var _timerObj: null

    readonly property bool internalVisibleCondition: root._open
    readonly property bool usingFallback: root._usingFallback
    readonly property var popupWindow: root._usingFallback ? null : root._popupObj
    readonly property var popupContentItem: root._popupObj ? (root._usingFallback ? root._popupObj.contentItem : root._popupObj.tooltipContentItem) : null

    function updateAnchor() {
        if (!root._usingFallback && root._popupObj && root._popupObj.anchor)
            root._popupObj.anchor.updateAnchor();
    }

    function _ensureToken() {
        if (root._token <= 0)
            root._token = TooltipCoordinator.allocateToken();
        return root._token;
    }

    function _ensureTimer() {
        if (!root._timerObj)
            root._timerObj = timerComp.createObject(root);
        return root._timerObj;
    }

    function _destroyTimer() {
        root._pendingAction = "";
        const old = root._timerObj;
        root._timerObj = null;
        if (old) {
            old.stop();
            old.destroy();
        }
    }

    function _destroyPopup() {
        const old = root._popupObj;
        root._popupObj = null;
        root._usingFallback = false;
        if (old)
            old.destroy();
    }

    function _forceClose() {
        root._destroyTimer();
        root._shown = false;
        root._open = false;
        root._destroyPopup();
    }

    function _scheduleShow() {
        if (root._open && root._popupObj) {
            root._destroyTimer();
            TooltipCoordinator.claim(root._ensureToken(), root._forceClose);
            root._shown = true;
            return;
        }
        const waitMs = TooltipCoordinator.effectiveDelay(root.delay);
        if (waitMs <= 0) {
            root._destroyTimer();
            root._activateNow();
        } else {
            const t = root._ensureTimer();
            if (!t)
                return;
            root._pendingAction = "show";
            t.interval = waitMs;
            t.restart();
        }
    }

    function _activateNow() {
        if (!root._wantVisible)
            return;
        root._destroyTimer();
        const token = root._ensureToken();
        TooltipCoordinator.claim(token, root._forceClose);
        const edges = root.resolvedAnchorEdges();
        const gravity = root.resolvedAnchorGravity(edges);
        root._destroyPopup();
        root._open = true;
        if (root.anchorWindowReady) {
            root._usingFallback = false;
            root._popupObj = popupWindowComp.createObject(root, {
                resolvedEdges: edges,
                resolvedGravity: gravity
            });
        } else if (root.anchorWindow === null || root.anchorWindow === undefined) {
            root._usingFallback = true;
            root._popupObj = fallbackComp.createObject(root, {
                resolvedEdges: edges
            });
        }
        if (!root._popupObj) {
            root._open = false;
            root._usingFallback = false;
            TooltipCoordinator.release(token, false);
            return;
        }
        Qt.callLater(() => {
            if (root && root._open && root._wantVisible && root._popupObj && TooltipCoordinator.currentActiveToken() === token)
                root._shown = true;
        });
    }

    function _scheduleHide(recordWarm) {
        if (!root._open) {
            root._destroyTimer();
            return;
        }
        if (root._token > 0)
            TooltipCoordinator.release(root._token, recordWarm);
        root._shown = false;
        const exitMs = M3Motion.enabled ? Math.round(M3Motion.effectsSpec(M3Motion.fast).duration / M3Motion.speedScale) : 0;
        if (exitMs > 0) {
            const t = root._ensureTimer();
            if (t) {
                root._pendingAction = "hide";
                t.interval = exitMs;
                t.restart();
                return;
            }
        }
        root._forceClose();
    }

    function _onTimerTriggered() {
        const action = root._pendingAction;
        root._destroyTimer();
        if (action === "show")
            root._activateNow();
        else if (action === "hide" && !root._wantVisible) {
            root._open = false;
            root._destroyPopup();
        }
    }

    on_WantVisibleChanged: {
        if (root._wantVisible)
            root._scheduleShow();
        else
            root._scheduleHide(true);
    }

    Component.onCompleted: {
        if (root._wantVisible)
            root._scheduleShow();
    }

    Component.onDestruction: {
        root._destroyTimer();
        root._destroyPopup();
        if (root._token > 0)
            TooltipCoordinator.release(root._token, false);
    }

    Component {
        id: timerComp

        Timer {
            repeat: false
            onTriggered: root._onTimerTriggered()
        }
    }

    Component {
        id: popupWindowComp

        PopupWindow {
            id: tooltipWindow

            required property var resolvedEdges
            required property var resolvedGravity
            readonly property alias tooltipContentItem: tooltipContent

            visible: true
            color: "transparent"
            implicitWidth: tooltipContent.implicitWidth
            implicitHeight: tooltipContent.implicitHeight

            anchor {
                window: root.anchorWindow
                item: root.parent
                edges: tooltipWindow.resolvedEdges
                gravity: tooltipWindow.resolvedGravity
                adjustment: PopupAdjustment.Slide | PopupAdjustment.Flip
            }

            mask: Region {
                item: null
            }

            TooltipContent {
                id: tooltipContent

                text: root.text
                textFormat: root.textFormat
                shown: root._shown
                anchorEdges: tooltipWindow.resolvedEdges
                horizontalPadding: root.horizontalPadding
                verticalPadding: root.verticalPadding
                gap: root.gap
                maxWidth: root.maxWidth
                minHeight: root.minHeight
            }
        }
    }

    Component {
        id: fallbackComp

        ToolTip {
            id: fallbackTooltip

            required property var resolvedEdges

            visible: true
            delay: 0
            padding: 0
            background: null

            contentItem: TooltipContent {
                text: root.text
                textFormat: root.textFormat
                shown: root._shown
                anchorEdges: fallbackTooltip.resolvedEdges
                horizontalPadding: root.horizontalPadding
                verticalPadding: root.verticalPadding
                gap: root.gap
                maxWidth: root.maxWidth
                minHeight: root.minHeight
            }
        }
    }

    component TooltipContent: Item {
        id: contentRoot

        property int textFormat: Text.AutoText
        required property string text
        property bool shown: false
        property var anchorEdges: Edges.Top
        property real horizontalPadding: -1
        property real verticalPadding: -1
        property real gap: -1
        property real maxWidth: -1
        property real minHeight: -1

        readonly property real effHPad: contentRoot.horizontalPadding >= 0 ? contentRoot.horizontalPadding : M3Tokens.padding.small
        readonly property real effVPad: contentRoot.verticalPadding >= 0 ? contentRoot.verticalPadding : M3Tokens.padding.extraSmall
        readonly property real effGap: contentRoot.gap >= 0 ? contentRoot.gap : M3Tokens.spacing.extraSmall
        readonly property real effMaxWidth: contentRoot.maxWidth >= 0 ? contentRoot.maxWidth : M3Tokens.dp(240)
        readonly property real effMinHeight: contentRoot.minHeight >= 0 ? contentRoot.minHeight : M3Tokens.dp(24)

        readonly property real gapLeft: contentRoot.anchorEdges === Edges.Right ? contentRoot.effGap : 0
        readonly property real gapRight: contentRoot.anchorEdges === Edges.Left ? contentRoot.effGap : 0
        readonly property real gapTop: contentRoot.anchorEdges === Edges.Bottom ? contentRoot.effGap : 0
        readonly property real gapBottom: contentRoot.anchorEdges === Edges.Top ? contentRoot.effGap : 0

        readonly property real cardWidth: Math.ceil(textRow.implicitWidth + contentRoot.effHPad * 2)
        readonly property real cardHeight: Math.max(contentRoot.effMinHeight, Math.ceil(textRow.implicitHeight + contentRoot.effVPad * 2))

        implicitWidth: contentRoot.cardWidth + contentRoot.gapLeft + contentRoot.gapRight
        implicitHeight: contentRoot.cardHeight + contentRoot.gapTop + contentRoot.gapBottom
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            id: backgroundRectangle

            x: contentRoot.gapLeft
            y: contentRoot.gapTop
            width: contentRoot.cardWidth
            height: contentRoot.cardHeight

            color: M3Tokens.color.m3inverseSurface
            radius: M3Tokens.shape.extraSmall
            opacity: contentRoot.shown ? 1 : 0
            scale: (M3Motion.reducedMotion || contentRoot.shown) ? 1.0 : 0.92
            transformOrigin: contentRoot.anchorEdges === Edges.Top
                ? Item.Bottom
                : contentRoot.anchorEdges === Edges.Bottom
                    ? Item.Top
                    : contentRoot.anchorEdges === Edges.Left
                        ? Item.Right
                        : Item.Left
            antialiasing: true

            Behavior on scale {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                    schemeOverride: "standard"
                    exiting: !contentRoot.shown
                }
            }

            Behavior on opacity {
                M3.EffectsAnim {
                    speed: M3Motion.fast
                }
            }

            RowLayout {
                id: textRow

                anchors.centerIn: parent
                spacing: 0

                M3.Label {
                    id: tooltipText

                    Layout.maximumWidth: Math.max(M3Tokens.dp(40), contentRoot.effMaxWidth - contentRoot.effHPad * 2)
                    role: "bodySmall"
                    applyLineHeight: true
                    text: contentRoot.text
                    textFormat: contentRoot.textFormat
                    color: M3Tokens.color.m3inverseOnSurface
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignLeft
                }
            }
        }
    }
}
