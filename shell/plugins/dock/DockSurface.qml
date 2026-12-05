pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "."

PanelWindow {
    id: dockRoot

    property string edge: "bottom"
    readonly property string popupEdge: edge
    readonly property bool isVertical: edge === "left" || edge === "right"
    readonly property bool isTop: edge === "top"
    readonly property bool isBottom: edge === "bottom"
    readonly property bool isLeft: edge === "left"
    readonly property bool isRight: edge === "right"

    readonly property bool isFloatStyle: DockService.style === "float"
    readonly property bool isPanelStyle: DockService.style === "panel"
    readonly property bool isPillStyle: DockService.style === "pill"

    readonly property int dockHeight: DockService.dockHeight
    readonly property int effectiveEdgeMargin: (dockRoot.isFloatStyle || dockRoot.isPillStyle) ? DockService.edgeMargin : 0
    readonly property int shadowMargin: dockRoot.isPanelStyle ? 0 : Appearance.sizes.elevationMargin
    readonly property int magnifyHeadroom: dockRoot.isFloatStyle ? Math.round(DockService.iconSize * 0.45) : 0
    readonly property int inwardPad: Math.max(dockRoot.shadowMargin, dockRoot.magnifyHeadroom)

    readonly property int shelfSpan: (dockRoot.isVertical ? dockColumn.implicitHeight : dockRow.implicitWidth) + 16
    readonly property int windowCrossThickness: dockRoot.dockHeight + dockRoot.inwardPad + dockRoot.effectiveEdgeMargin
    readonly property int windowAlongSpan: dockRoot.shelfSpan + dockRoot.shadowMargin * 2

    readonly property bool isPinnedMode: DockService.revealMode === "pinned"
    readonly property bool isSmartMode: DockService.revealMode === "desktop"
    readonly property bool isHoverMode: DockService.revealMode === "hover"

    // Noctalia smart_auto_hide: pin visible while this output's active workspace
    // has no windows; auto-hide as soon as a window is present on this output.
    readonly property string outputName: dockRoot.screen?.name ?? ""
    readonly property var activeWorkspace: CompositorDriver.available && outputName.length > 0
        ? CompositorDriver.activeWorkspaceForOutput(outputName)
        : null
    readonly property bool workspaceHasWindows: dockRoot.isSmartMode
        && CompositorDriver.available
        && dockRoot.activeWorkspace !== null
        && dockRoot.activeWorkspace !== undefined
        && (CompositorDriver.windowsForWorkspace(dockRoot.activeWorkspace.id ?? -1).length > 0)
    readonly property bool autoHideActive: dockRoot.isHoverMode || (dockRoot.isSmartMode && dockRoot.workspaceHasWindows)

    readonly property bool activeChildPopup: dockRoot.isVertical
        ? dockAppsVertical.requestDockShow
        : dockApps.requestDockShow
    readonly property bool fullscreenOnScreen: CompositorDriver.fullscreenToplevelOnScreen(dockRoot.outputName)
    readonly property bool hiddenForOverview: CompositorDriver.inOverview && !DockService.showOnOverview

    readonly property bool rawPointerHover: edgeMouseArea.containsMouse
        || windowHoverArea.containsMouse
        || bodyHover.hovered
        || containerHover.hovered
        || (dockRoot.isVertical ? dockAppsVertical.buttonHovered : dockApps.buttonHovered)
        || dockRoot.activeChildPopup

    property bool pointerRevealReady: false
    property bool hideHoldActive: false
    property bool slideAnimating: false

    onRawPointerHoverChanged: {
        if (!dockRoot.rawPointerHover) {
            revealDwellTimer.stop();
            dockRoot.pointerRevealReady = false;
        } else if (!dockRoot.autoHideActive || dockRoot.reveal || dockRoot.hideHoldActive || DockService.revealDelayMs <= 0) {
            revealDwellTimer.stop();
            dockRoot.pointerRevealReady = true;
        } else {
            revealDwellTimer.restart();
        }
    }

    readonly property bool pointerShow: dockRoot.pointerRevealReady && dockRoot.rawPointerHover

    readonly property bool wantsReveal: !DockService.screenLocked && !dockRoot.hiddenForOverview && (
        (dockRoot.isPinnedMode && !dockRoot.fullscreenOnScreen)
        || (dockRoot.isSmartMode && !dockRoot.fullscreenOnScreen && (!dockRoot.workspaceHasWindows || dockRoot.pointerShow))
        || (dockRoot.isHoverMode && dockRoot.pointerShow)
        || (DockService.showOnOverview && CompositorDriver.inOverview)
        || dockRoot.activeChildPopup
    )

    onWantsRevealChanged: {
        if (dockRoot.wantsReveal) {
            hideHoldTimer.stop();
            dockRoot.hideHoldActive = true;
            if (dockRoot.autoHideActive)
                revealSettleTimer.restart();
        } else if (revealSettleTimer.running) {
            // Deferred until mask settle completes.
        } else if (dockRoot.autoHideActive) {
            hideHoldTimer.restart();
        } else {
            dockRoot.hideHoldActive = false;
        }
    }

    onAutoHideActiveChanged: {
        if (!dockRoot.autoHideActive) {
            revealDwellTimer.stop();
            revealSettleTimer.stop();
            hideHoldTimer.stop();
            dockRoot.pointerRevealReady = false;
            dockRoot.hideHoldActive = false;
        } else if (!dockRoot.wantsReveal) {
            dockRoot.pointerRevealReady = false;
            dockRoot.hideHoldActive = false;
        }
    }

    Timer {
        id: revealDwellTimer
        interval: Math.max(1, DockService.revealDelayMs)
        repeat: false
        onTriggered: {
            if (dockRoot.rawPointerHover)
                dockRoot.pointerRevealReady = true;
        }
    }

    Timer {
        id: revealSettleTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (!dockRoot.wantsReveal) {
                if (dockRoot.autoHideActive)
                    hideHoldTimer.restart();
                else
                    dockRoot.hideHoldActive = false;
            }
        }
    }

    Timer {
        id: hideHoldTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (!dockRoot.wantsReveal && !revealSettleTimer.running)
                dockRoot.hideHoldActive = false;
        }
    }

    Timer {
        id: slideSettleTimer
        interval: 205
        repeat: false
        onTriggered: dockRoot.slideAnimating = false
    }

    readonly property bool reveal: !DockService.screenLocked && !dockRoot.hiddenForOverview && (
        dockRoot.wantsReveal || dockRoot.hideHoldActive
    )

    onRevealChanged: {
        if (dockRoot.reveal) {
            dockRoot.slideAnimating = true;
            slideSettleTimer.restart();
        } else {
            slideSettleTimer.stop();
            dockRoot.slideAnimating = false;
        }
    }

    visible: DockService.enabled && !DockService.screenLocked
    color: "transparent"
    WlrLayershell.namespace: "nyxuri:dock"
    WlrLayershell.layer: WlrLayer.Top

    anchors {
        top: dockRoot.isTop || dockRoot.isVertical
        bottom: dockRoot.isBottom || dockRoot.isVertical
        left: dockRoot.isLeft || !dockRoot.isVertical
        right: dockRoot.isRight || !dockRoot.isVertical
    }

    exclusiveZone: dockRoot.isPinnedMode && !dockRoot.fullscreenOnScreen && !dockRoot.hiddenForOverview
        ? (dockRoot.dockHeight + dockRoot.effectiveEdgeMargin)
        : 0

    implicitWidth: dockRoot.isVertical ? dockRoot.windowCrossThickness : 0
    implicitHeight: dockRoot.isVertical ? 0 : dockRoot.windowCrossThickness

    // Static two-part input mask (Noctalia dock_geometry): 2px edge trigger when hidden,
    // static settled capsule + zoom headroom when revealed.
    mask: Region {
        Region {
            item: edgeTrigger
        }
        Region {
            item: dockRoot.reveal ? dockInputArea : null
        }
    }

    readonly property Item blurTargetItem: dockRoot.isFloatStyle ? floatBackground : dockVisualBackground

    CompositorBlurRegion {
        targetWindow: dockRoot
        backgroundItem: dockRoot.blurTargetItem
        blurEnabled: DockService.blurEnabled
                     && DockService.showBackground
                     && !dockRoot.isPillStyle
                     && dockRoot.reveal
                     && !dockRoot.slideAnimating
        radius: dockRoot.blurTargetItem?.radius ?? 0
    }

    MouseArea {
        id: windowHoverArea
        anchors.fill: parent
        z: 0
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }

    // Fixed 6px screen-edge trigger strip aligned to the dock footprint (never moves).
    Item {
        id: edgeTrigger
        z: 10

        width: dockRoot.isVertical ? 6 : Math.max(180, dockRoot.shelfSpan)
        height: dockRoot.isVertical ? Math.max(180, dockRoot.shelfSpan) : 6
        x: dockRoot.isVertical
            ? (dockRoot.isLeft ? 0 : dockRoot.width - width)
            : Math.round((dockRoot.width - width) / 2)
        y: dockRoot.isVertical
            ? Math.round((dockRoot.height - height) / 2)
            : (dockRoot.isTop ? 0 : dockRoot.height - height)

        MouseArea {
            id: edgeMouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }
    }

    // Static settled hit region bridging the shelf, edge gap, and float magnification headroom.
    Item {
        id: dockInputArea

        width: dockRoot.isVertical ? (dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + dockRoot.magnifyHeadroom) : dockRoot.shelfSpan
        height: dockRoot.isVertical ? dockRoot.shelfSpan : (dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + dockRoot.magnifyHeadroom)
        x: dockRoot.isVertical
            ? (dockRoot.isLeft ? 0 : (dockRoot.inwardPad - dockRoot.magnifyHeadroom))
            : Math.round((dockRoot.width - width) / 2)
        y: dockRoot.isVertical
            ? Math.round((dockRoot.height - height) / 2)
            : (dockRoot.isTop ? 0 : (dockRoot.inwardPad - dockRoot.magnifyHeadroom))

        HoverHandler {
            id: bodyHover
        }
    }

    // Visual dock container: centered along the edge, slides via GPU Translate.
    Item {
        id: dockContainer
        z: 5
        visible: opacity > 0
        width: dockRoot.isVertical ? dockRoot.windowCrossThickness : dockRoot.windowAlongSpan
        height: dockRoot.isVertical ? dockRoot.windowAlongSpan : dockRoot.windowCrossThickness
        x: dockRoot.isVertical ? 0 : Math.round((dockRoot.width - width) / 2)
        y: dockRoot.isVertical ? Math.round((dockRoot.height - height) / 2) : 0
        opacity: dockRoot.reveal ? 1 : 0

        HoverHandler {
            id: containerHover
        }

        Behavior on opacity {
            enabled: Appearance.animationsEnabled
            NumberAnimation {
                duration: dockRoot.reveal ? 180 : 150
                easing.type: dockRoot.reveal ? Easing.OutCubic : Easing.InQuad
            }
        }

        transform: Translate {
            id: hideTranslate
            x: dockRoot.reveal
                ? 0
                : (dockRoot.isLeft
                    ? -(dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + 10)
                    : (dockRoot.isRight
                        ? (dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + 10)
                        : 0))
            y: dockRoot.reveal
                ? 0
                : (dockRoot.isTop
                    ? -(dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + 10)
                    : (dockRoot.isBottom
                        ? (dockRoot.dockHeight + dockRoot.effectiveEdgeMargin + 10)
                        : 0))

            Behavior on x {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: dockRoot.reveal ? 200 : 180
                    easing.type: dockRoot.reveal ? Easing.OutCubic : Easing.InQuad
                }
            }
            Behavior on y {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: dockRoot.reveal ? 200 : 180
                    easing.type: dockRoot.reveal ? Easing.OutCubic : Easing.InQuad
                }
            }
        }

        Item {
            id: dockShelfBox
            width: dockRoot.isVertical ? dockRoot.dockHeight : dockRoot.shelfSpan
            height: dockRoot.isVertical ? dockRoot.shelfSpan : dockRoot.dockHeight
            x: dockRoot.isVertical
                ? (dockRoot.isLeft ? dockRoot.effectiveEdgeMargin : dockRoot.inwardPad)
                : dockRoot.shadowMargin
            y: dockRoot.isVertical
                ? dockRoot.shadowMargin
                : (dockRoot.isTop ? dockRoot.effectiveEdgeMargin : dockRoot.inwardPad)

            // Panel style: edge-hugging solid taskbar shelf (square edge corners, no drop shadow)
            Rectangle {
                id: dockVisualBackground
                anchors.fill: parent
                visible: DockService.showBackground && dockRoot.isPanelStyle
                color: Appearance.applyAlpha(Appearance.colors.colSurfaceContainer, 0.94)
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant
                radius: Appearance.rounding.large
                topLeftRadius: (dockRoot.isTop || dockRoot.isLeft) ? 0 : radius
                topRightRadius: (dockRoot.isTop || dockRoot.isRight) ? 0 : radius
                bottomLeftRadius: (dockRoot.isBottom || dockRoot.isLeft) ? 0 : radius
                bottomRightRadius: (dockRoot.isBottom || dockRoot.isRight) ? 0 : radius
            }

            // Floating style: frosted glass shelf with highlight rim and shadow
            DockFloatBackground {
                id: floatBackground
                anchors.fill: parent
                visible: DockService.showBackground && dockRoot.isFloatStyle
                dockHeight: dockRoot.dockHeight
                vertical: dockRoot.isVertical
                nativeBlurActive: DockService.blurEnabled
            }

            RowLayout {
                id: dockRow
                visible: !dockRoot.isVertical
                anchors.centerIn: dockShelfBox
                spacing: dockRoot.isPanelStyle ? 4 : 6

                DockApps {
                    id: dockApps
                    enabled: !dockRoot.isVertical
                    vertical: false
                    dockPosition: dockRoot.edge
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    width: 1
                    height: Math.max(20, dockRoot.dockHeight - 28)
                    color: Appearance.applyAlpha(Appearance.colors.colOutlineVariant, 0.65)
                }

                DockButton {
                    vertical: false
                    dockPosition: dockRoot.edge
                    implicitWidth: Math.max(46, DockService.iconSize + 12)
                    implicitHeight: Math.max(46, DockService.iconSize + 12)
                    background.implicitWidth: implicitWidth
                    background.implicitHeight: implicitHeight
                    onClicked: DockService.toggleOverview()

                    PopupToolTip {
                        text: I18n.tr("Overview")
                        alternativeVisibleCondition: parent.buttonHovered
                        extraVisibleCondition: false
                    }

                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        iconSize: Math.round(DockService.iconSize * 0.56)
                        text: "apps"
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }

            ColumnLayout {
                id: dockColumn
                visible: dockRoot.isVertical
                anchors.centerIn: dockShelfBox
                spacing: dockRoot.isPanelStyle ? 4 : 6

                DockApps {
                    id: dockAppsVertical
                    enabled: dockRoot.isVertical
                    vertical: true
                    dockPosition: dockRoot.edge
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: Math.max(20, dockRoot.dockHeight - 28)
                    height: 1
                    color: Appearance.applyAlpha(Appearance.colors.colOutlineVariant, 0.65)
                }

                DockButton {
                    vertical: true
                    dockPosition: dockRoot.edge
                    implicitWidth: Math.max(46, DockService.iconSize + 12)
                    implicitHeight: Math.max(46, DockService.iconSize + 12)
                    background.implicitWidth: implicitWidth
                    background.implicitHeight: implicitHeight
                    onClicked: DockService.toggleOverview()

                    PopupToolTip {
                        text: I18n.tr("Overview")
                        alternativeVisibleCondition: parent.buttonHovered
                        extraVisibleCondition: false
                    }

                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        iconSize: Math.round(DockService.iconSize * 0.56)
                        text: "apps"
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }
    }
}
