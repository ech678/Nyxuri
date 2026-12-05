import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui

Item {
    id: root

    property var panelScreen: null
    readonly property bool onLeft: PersonalizationConfig.quickSettingsSidebarSide === "left"
    // D4g 批四b avoidance insets (ScreenBarLayout projection): the
    // same-edge rail reserves the x span; top/bottom bands reserve y.
    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: Metrics.popupMargin
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)
    readonly property color surfaceColor: Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)
    readonly property real cardGap: Math.round(Metrics.spacingM * uiScale)
    readonly property real uiScale: height > 0 ? Math.max(0.75, Math.min(1.0, height / 1300)) : 1.0
    property real sidebarWidth: Math.round(Math.min(Metrics.sidebarWidthComfortable * uiScale,
                                                    Math.max(0, width - leftClearance - rightClearance)))
    readonly property real availableTotalHeight: Math.max(0, height - topClearance - bottomClearance)

    readonly property string activeSubView: {
        switch (WidgetState.quickSettingsView) {
        case "network":
        case "bluetooth":
        case "idle":
        case "audio":
        case "microphone":
        case "night":
            return WidgetState.quickSettingsView;
        default:
            return "";
        }
    }
    readonly property bool hasSubView: activeSubView.length > 0

    readonly property real mediaHeight: Math.round(mediaCard.implicitHeight * uiScale)
    readonly property real primaryNaturalHeight: Math.round((quickSettingsLoader.item ? quickSettingsLoader.item.desiredHeight : 430) * uiScale)
    readonly property real targetPrimaryHeight: Math.round(Math.min(
                                                               primaryNaturalHeight,
                                                               Math.max(0, availableTotalHeight - mediaHeight - cardGap)))
    readonly property real mediaTopY: Math.round(root.topClearance)
    readonly property real primaryTopY: Math.round(mediaTopY + mediaHeight + cardGap)
    readonly property real secondaryTopY: Math.round(primaryTopY + targetPrimaryHeight + cardGap)
    readonly property real maxSecondaryHeight: Math.max(0, (root.height - root.bottomClearance) - secondaryTopY)
    readonly property real secondaryNaturalHeight: Math.round((subViewLoader.item && subViewLoader.item.desiredContentHeight > 0
                                                               ? subViewLoader.item.desiredContentHeight
                                                               : 320) * uiScale)
    readonly property real targetSecondaryHeight: Math.round(hasSubView
                                                             ? Math.min(maxSecondaryHeight,
                                                                        Math.max(Math.min(120, maxSecondaryHeight),
                                                                                 secondaryNaturalHeight))
                                                             : 0)

    property real primaryHeight: targetPrimaryHeight
    property real secondaryHeight: targetSecondaryHeight

    Behavior on primaryHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.standardDecel
        }
    }

    Behavior on secondaryHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.standardDecel
        }
    }

    readonly property alias blurBackgroundItem: primarySurface
    readonly property var blurBackgroundItems: [primarySurface, secondarySurface, mediaSurface]
    readonly property bool requestedOpen: WidgetState.quickSettingsOpen
    property bool presentationAllowed: true
    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    property real revealProgress: 0
    readonly property bool contentReady: quickSettingsLoader.status === Loader.Ready
                                         && quickSettingsLoader.item !== null
                                         && quickSettingsLoader.item.readyForPresentation
    // A presented surface is only created after contentReady. It remains
    // operational until the closing reveal has fully covered its contents.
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
        mediaCard.closeOutputs();
        presentationOpen = false;
        if (panelPresented)
            return;
        if (!PersonalizationConfig.keepSidebarsLoaded)
            contentRetained = false;
    }

    function finishClosing() {
        if (requestedOpen)
            return;

        mediaCard.closeOutputs();
        revealAnimation.stop();
        revealProgress = 0;
        panelPresented = false;
        if (!PersonalizationConfig.keepSidebarsLoaded)
            contentRetained = false;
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
        revealAnimation.duration = Math.round((presentationOpen ? 180 : 130)
                                              * Math.abs(targetProgress - revealProgress));
        revealAnimation.easing.bezierCurve = presentationOpen ? Animations.curves.standardDecel :
                                                                Animations.curves.standardAccel;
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

    Connections {
        target: PersonalizationConfig

        function onKeepSidebarsLoadedChanged() {
            if (!PersonalizationConfig.keepSidebarsLoaded && !root.requestedOpen && !root.panelPresented) {
                root.contentRetained = false;
            }
        }
    }

    function itemContainsHostPoint(item, hostX, hostY) {
        if (!item || !item.visible || item.width <= 0 || item.height <= 0)
            return false;
        const localPosition = item.mapFromItem(root, hostX, hostY);
        return localPosition.x >= 0 && localPosition.x < item.width
                && localPosition.y >= 0 && localPosition.y < item.height;
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return itemContainsHostPoint(primarySurface, hostX, hostY)
                || itemContainsHostPoint(secondarySurface, hostX, hostY)
                || itemContainsHostPoint(mediaSurface, hostX, hostY);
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

    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth
    readonly property real animOpacity: Math.max(0, Math.min(1, root.revealProgress))
    readonly property real animScale: 0.975 + 0.025 * animOpacity
    readonly property real animTranslateY: (1 - animOpacity) * (root.bottomInset > 0 ? 10 : -10)

    // 1. Primary menu card (一级目录)
    StyledRectangularShadow {
        target: primarySurface
        visible: primarySurface.visible
        opacity: primarySurface.opacity
    }

    Rectangle {
        id: primarySurface

        visible: root.panelPresented
        x: root.cardX
        y: root.primaryTopY
        width: root.sidebarWidth
        height: root.primaryHeight
        radius: Appearance.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        clip: true
        opacity: root.animOpacity
        scale: root.animScale
        transform: Translate {
            y: root.animTranslateY
        }
        transformOrigin: root.onLeft ? Item.TopLeft : Item.TopRight

        Loader {
            id: quickSettingsLoader

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
            active: root.contentRetained
            asynchronous: true
            sourceComponent: quickSettingsComponent
        }
    }

    // 2. Secondary sub-tab card (二级目录，平时隐藏)
    StyledRectangularShadow {
        target: secondarySurface
        visible: secondarySurface.visible
        opacity: secondarySurface.opacity
    }

    Rectangle {
        id: secondarySurface

        visible: root.panelPresented && (root.hasSubView || root.secondaryHeight > 1)
        x: root.cardX
        y: primarySurface.y + primarySurface.height + root.cardGap
        width: root.sidebarWidth
        height: root.secondaryHeight
        radius: Appearance.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        clip: true
        opacity: root.animOpacity * Math.min(1, root.secondaryHeight / 60)
        scale: root.animScale
        transform: Translate {
            y: root.animTranslateY
        }
        transformOrigin: root.onLeft ? Item.TopLeft : Item.TopRight

        Loader {
            id: subViewLoader

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
            active: root.contentRetained && (root.hasSubView || root.secondaryHeight > 1)
            sourceComponent: {
                switch (root.activeSubView) {
                case "network":
                    return subNetworkComponent;
                case "bluetooth":
                    return subBluetoothComponent;
                case "idle":
                    return subIdleComponent;
                case "audio":
                    return subAudioComponent;
                case "microphone":
                    return subMicrophoneComponent;
                case "night":
                    return subNightComponent;
                default:
                    return null;
                }
            }
        }
    }

    // 3. Media player card
    StyledRectangularShadow {
        target: mediaSurface
        visible: mediaSurface.visible
        opacity: mediaSurface.opacity
    }

    Rectangle {
        id: mediaSurface

        visible: root.panelPresented
        x: root.cardX
        y: root.mediaTopY
        width: root.sidebarWidth
        height: root.mediaHeight
        radius: Appearance.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        clip: true
        opacity: root.animOpacity
        scale: root.animScale
        transform: Translate {
            y: root.animTranslateY
        }
        transformOrigin: root.onLeft ? Item.TopLeft : Item.TopRight

        MediaPlayerCard {
            id: mediaCard

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
            activeTracking: root.contentOperational
            expanded: !PersonalizationConfig.sidebarMediaCardCompact
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            anchors.fill: parent
            screen: root.panelScreen
            foreground: root.contentOperational
        }
    }

    Component {
        id: subNetworkComponent

        NetworkContent {
            foreground: root.contentOperational && root.activeSubView === "network"
        }
    }

    Component {
        id: subBluetoothComponent

        BluetoothContent {
            foreground: root.contentOperational && root.activeSubView === "bluetooth"
        }
    }

    Component {
        id: subIdleComponent

        IdleContent {
            foreground: root.contentOperational && root.activeSubView === "idle"
        }
    }

    Component {
        id: subAudioComponent

        AudioContent {
            foreground: root.contentOperational && root.activeSubView === "audio"
        }
    }

    Component {
        id: subMicrophoneComponent

        MicrophoneContent {
            foreground: root.contentOperational && root.activeSubView === "microphone"
        }
    }

    Component {
        id: subNightComponent

        NightModeContent {}
    }
}
