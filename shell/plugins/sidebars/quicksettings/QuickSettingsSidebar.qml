import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../common"

Item {
    id: root

    signal presentationClosed

    property var panelScreen: null
    property bool presentationAllowed: true
    readonly property bool requestedOpen: WidgetState.quickSettingsOpen
    readonly property bool onLeft: PersonalizationConfig.quickSettingsSidebarSide === "left"

    // ScreenBarLayout avoidance insets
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
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    readonly property real cardGap: Math.round(NexusStyle.spacing.medium * uiScale)
    property real _availableHeightValue: 0
    readonly property real availableTotalHeight: _availableHeightValue
    function refreshAvailableHeight() {
        root._availableHeightValue = Math.max(0, height - topClearance - bottomClearance);
    }
    function scheduleAvailableHeightRefresh() {
        Qt.callLater(root.refreshAvailableHeight);
    }
    onHeightChanged: root.scheduleAvailableHeightRefresh()
    onTopClearanceChanged: root.scheduleAvailableHeightRefresh()
    onBottomClearanceChanged: root.scheduleAvailableHeightRefresh()

    readonly property string activeSubView: {
        switch (WidgetState.quickSettingsView) {
        case "network":
        case "bluetooth":
        case "idle":
        case "audio":
        case "microphone":
        case "night":
        case "display":
            return WidgetState.quickSettingsView;
        default:
            return "";
        }
    }
    readonly property bool hasSubView: activeSubView.length > 0

    // Independent floating card geometry: mediaSurface -> primarySurface -> secondarySurface
    readonly property real mediaHeight: Math.ceil(mediaCard.implicitHeight * uiScale)
    readonly property real primaryNaturalHeight: Math.ceil((quickSettingsLoader.item ? quickSettingsLoader.item.desiredHeight : 430) * uiScale)
    readonly property real secondaryReserve: hasSubView ? Math.min(Math.max(120, secondaryNaturalHeight), Math.max(0, availableTotalHeight - mediaHeight - cardGap - 160)) : 0
    readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, Math.max(0, availableTotalHeight - mediaHeight - cardGap - secondaryReserve)))
    readonly property real mediaTopY: Math.round(root.topClearance)
    readonly property real primaryTopY: Math.round(mediaTopY + mediaHeight + cardGap)
    readonly property real secondaryTopY: Math.round(primaryTopY + targetPrimaryHeight + cardGap)
    readonly property real maxSecondaryHeight: Math.max(0, (root.availableTotalHeight + root.topClearance) - secondaryTopY)
    readonly property real secondaryNaturalHeight: Math.ceil((subViewLoader.item && subViewLoader.item.desiredContentHeight > 0 ? subViewLoader.item.desiredContentHeight : 320) * uiScale)
    property real _targetSecondaryHeightValue: 0
    readonly property real targetSecondaryHeight: _targetSecondaryHeightValue
    function refreshTargetSecondaryHeight() {
        root._targetSecondaryHeightValue = Math.round(hasSubView ? Math.min(maxSecondaryHeight, Math.max(Math.min(120, maxSecondaryHeight), secondaryNaturalHeight)) : 0);
    }
    function scheduleTargetSecondaryHeightRefresh() {
        Qt.callLater(root.refreshTargetSecondaryHeight);
    }
    onHasSubViewChanged: root.scheduleTargetSecondaryHeightRefresh()
    onMaxSecondaryHeightChanged: root.scheduleTargetSecondaryHeightRefresh()
    onSecondaryNaturalHeightChanged: root.scheduleTargetSecondaryHeightRefresh()
    onAvailableTotalHeightChanged: root.scheduleTargetSecondaryHeightRefresh()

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

    readonly property alias blurBackgroundItem: primarySurface.blurItem
    readonly property var blurBackgroundItems: [primarySurface.blurItem, secondarySurface.blurItem, mediaSurface.blurItem]

    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    property real revealProgress: 0
    readonly property bool contentReady: quickSettingsLoader.status === Loader.Ready && quickSettingsLoader.item !== null && quickSettingsLoader.item.readyForPresentation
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
        root.presentationClosed();
    }

    function finishClosing() {
        if (requestedOpen)
            return;
        revealAnimation.stop();
        revealProgress = 0;
        panelPresented = false;
        mediaCard.closeOutputs();
        if (quickSettingsLoader.item)
            quickSettingsLoader.item.editMode = false;
        if (!PersonalizationConfig.keepSidebarsLoaded)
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

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return mediaSurface.containsPoint(root, hostX, hostY) || primarySurface.containsPoint(root, hostX, hostY) || secondarySurface.containsPoint(root, hostX, hostY);
    }

    Component.onCompleted: {
        root.scheduleAvailableHeightRefresh();
        root.scheduleTargetSecondaryHeightRefresh();
        if (requestedOpen)
            preparePresentation();
    }

    onRequestedOpenChanged: {
        if (requestedOpen) {
            preparePresentation();
        } else {
            mediaCard.closeOutputs();
            beginClosing();
        }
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

    // 1. Detached Media Player card
    FloatingCardSurface {
        id: mediaSurface

        active: root.panelPresented
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        borderWidth: mediaCard.hasReadyArt ? 0 : 1
        blurEnabled: !mediaCard.hasReadyArt
        surfaceColor: mediaCard.hasReadyArt ? "transparent" : Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)
        x: root.cardX
        y: root.mediaTopY
        width: root.sidebarWidth
        height: root.mediaHeight

        MediaPlayerCard {
            id: mediaCard

            anchors.fill: parent
            activeTracking: root.contentOperational
            expanded: !PersonalizationConfig.sidebarMediaCardCompact
            cardRadius: mediaSurface.cardRadius / root.uiScale
        }
    }

    // 2. Detached Primary Quick Settings card
    FloatingCardSurface {
        id: primarySurface

        active: root.panelPresented
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.primaryTopY
        width: root.sidebarWidth
        height: root.primaryHeight

        Loader {
            id: quickSettingsLoader

            anchors.fill: parent
            active: root.contentRetained
            asynchronous: true
            sourceComponent: quickSettingsComponent
        }
    }

    // 3. Detached Subview card (opened separately below primarySurface)
    FloatingCardSurface {
        id: secondarySurface

        active: root.panelPresented && root.hasSubView && root.secondaryHeight > 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.secondaryTopY
        width: root.sidebarWidth
        height: root.secondaryHeight

        Loader {
            id: subViewLoader

            anchors.fill: parent
            active: root.contentRetained && root.hasSubView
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
                case "display":
                    return subDisplayComponent;
                default:
                    return null;
                }
            }
            onLoaded: {
                if (item && item.foreground !== undefined)
                    item.foreground = Qt.binding(function() { return root.contentOperational; });
            }
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            screen: root.panelScreen
            foreground: root.contentOperational && !root.hasSubView
        }
    }

    Component {
        id: subNetworkComponent
        NetworkContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subBluetoothComponent
        BluetoothContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subIdleComponent
        IdleContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subAudioComponent
        AudioContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subDisplayComponent
        DisplayContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subMicrophoneComponent
        MicrophoneContent {
            outerPadding: NexusStyle.padding.large
        }
    }

    Component {
        id: subNightComponent
        NightModeContent {
            outerPadding: NexusStyle.padding.large
        }
    }
}
