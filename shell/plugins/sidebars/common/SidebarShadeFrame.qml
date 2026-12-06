import QtQuick
import qs.commons
import qs.services
import qs.ui

// Unified Material You Shade container (Birth Law + ScreenBarLayout avoidance).
// Hosts a single M3 surfaceContainerLowest sheet instead of fragmented floating rectangles.
Item {
    id: root

    signal presentationClosed

    property var panelScreen: null
    property bool onLeft: true
    property bool requestedOpen: false
    property bool presentationAllowed: true
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded
    property bool contentReady: true
    property real desiredContentHeight: 520
    property real minimumContentHeight: 240
    property real contentScalePadding: 0

    default property alias content: contentSlot.data

    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: Metrics.popupMargin
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)

    readonly property real uiScale: height > 0 ? Math.max(0.75, Math.min(1.0, height / 1300)) : 1.0
    readonly property real configuredBaseWidth: PersonalizationConfig.sidebarWidth === 420 ? Metrics.sidebarWidthComfortable : PersonalizationConfig.sidebarWidth
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth * uiScale, Math.max(0, width - leftClearance - rightClearance)))
    readonly property real availableTotalHeight: Math.max(0, height - topClearance - bottomClearance)
    readonly property real targetShadeHeight: Math.round(Math.min(availableTotalHeight, Math.max(Math.min(availableTotalHeight, minimumContentHeight * uiScale), desiredContentHeight * uiScale)))
    property real shadeHeight: targetShadeHeight

    Behavior on shadeHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastSpatial
        }
    }

    readonly property color surfaceColor: Appearance.applyAlpha(BlurService.opaqueBackgroundColor(Appearance.m3colors.m3surfaceContainerLowest), PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)

    readonly property alias blurBackgroundItem: shadeSurface
    readonly property var blurBackgroundItems: [shadeSurface]

    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    property real revealProgress: 0
    readonly property bool contentOperational: panelPresented

    function preparePresentation() {
        contentRetained = true;
        startPresentation();
    }

    function startPresentation() {
        if (!requestedOpen || !contentReady || !presentationAllowed)
            return;
        panelPresented = true;
        presentationOpen = true;
    }

    function beginClosing() {
        presentationOpen = false;
        if (panelPresented)
            return;
        if (!keepLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function finishClosing() {
        if (requestedOpen)
            return;
        revealAnimation.stop();
        revealProgress = 0;
        panelPresented = false;
        if (!root.keepLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function animateReveal() {
        revealAnimation.stop();
        const targetProgress = presentationOpen ? 1 : 0;
        if (revealProgress === targetProgress) {
            if (!presentationOpen) {
                Qt.callLater(() => {
                    if (!root.presentationOpen && root.panelPresented && root.revealProgress === 0)
                        root.finishClosing();
                });
            }
            return;
        }
        revealAnimation.from = revealProgress;
        revealAnimation.to = targetProgress;
        revealAnimation.duration = Math.round((presentationOpen ? Animations.durations.expressiveFastSpatial : Animations.durations.small) * Math.abs(targetProgress - revealProgress));
        revealAnimation.easing.bezierCurve = presentationOpen ? Animations.curves.expressiveDefaultSpatial : Animations.curves.standardAccel;
        revealAnimation.start();
    }

    Component.onCompleted: {
        if (requestedOpen)
            preparePresentation();
    }

    onRequestedOpenChanged: {
        if (requestedOpen)
            preparePresentation();
        else
            beginClosing();
    }

    onPresentationOpenChanged: animateReveal()

    onPresentationAllowedChanged: {
        if (presentationAllowed)
            startPresentation();
    }

    onContentReadyChanged: {
        if (contentReady)
            startPresentation();
    }

    onKeepLoadedChanged: {
        if (!root.keepLoaded && !requestedOpen && !root.panelPresented)
            root.contentRetained = false;
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented || !shadeSurface.visible || shadeSurface.width <= 0 || shadeSurface.height <= 0)
            return false;
        const localPosition = shadeSurface.mapFromItem(root, hostX, hostY);
        return localPosition.x >= 0 && localPosition.x < shadeSurface.width && localPosition.y >= 0 && localPosition.y < shadeSurface.height;
    }

    NumberAnimation {
        id: revealAnimation

        target: root
        property: "revealProgress"
        easing.type: Easing.BezierSpline
        onFinished: {
            if (!root.presentationOpen)
                root.finishClosing();
        }
    }

    readonly property real animOpacity: Math.max(0, Math.min(1, root.revealProgress))
    readonly property real animScale: 0.96 + 0.04 * animOpacity
    readonly property real animTranslateX: (1 - animOpacity) * (root.onLeft ? -28 : 28)

    StyledRectangularShadow {
        target: shadeSurface
        visible: shadeSurface.visible
        opacity: shadeSurface.opacity
    }

    Rectangle {
        id: shadeSurface

        visible: root.panelPresented
        x: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth
        y: root.topClearance
        width: root.sidebarWidth
        height: root.shadeHeight
        radius: NexusStyle.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: Appearance.m3colors.m3outlineVariant
        clip: true
        opacity: root.animOpacity
        scale: root.animScale
        transformOrigin: root.onLeft ? Item.Left : Item.Right
        transform: Translate {
            x: root.animTranslateX
        }

        Item {
            id: contentSlot

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
        }
    }
}
