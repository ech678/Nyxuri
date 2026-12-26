import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"
import qs.ui.m3 as M3

Item {
    id: root

    signal presentationClosed

    property string roleId: "quicksettings"
    property var panelScreen: null
    property bool presentationAllowed: true
    readonly property bool requestedOpen: WidgetState.isSidebarOpen(root.roleId)
    readonly property bool onLeft: PersonalizationConfig.sidebarSide(root.roleId) === "left"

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

    readonly property string activeView: WidgetState.sidebarView(root.roleId) || SidebarPolicy.defaultView(root.roleId)
    readonly property string activeSubView: SidebarPolicy.subviewIds(root.roleId).indexOf(root.activeView) >= 0 ? root.activeView : ""
    readonly property bool hasSubView: activeSubView.length > 0
    readonly property var subViewComponents: ({
            "network": subNetworkComponent,
            "bluetooth": subBluetoothComponent,
            "idle": subIdleComponent,
            "audio": subAudioComponent,
            "microphone": subMicrophoneComponent,
            "night": subNightComponent
        })

    // Independent floating card geometry: primarySurface -> secondarySurface -> mediaSurface (bottom)
    readonly property real mediaHeight: Math.ceil((mediaCard ? mediaCard.implicitHeight : 0) * uiScale)
    readonly property real primaryNaturalHeight: Math.ceil((quickSettingsLoader.item ? quickSettingsLoader.item.desiredHeight : 430) * uiScale)
    readonly property real minPrimaryHeight: Math.min(primaryNaturalHeight, Math.max(0, availableTotalHeight - mediaHeight - cardGap))
    readonly property real secondaryReserve: hasSubView ? Math.min(Math.max(120, secondaryNaturalHeight), Math.max(0, availableTotalHeight - mediaHeight - cardGap * 2 - minPrimaryHeight)) : 0
    readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, Math.max(minPrimaryHeight, availableTotalHeight - mediaHeight - cardGap - (hasSubView ? secondaryReserve + cardGap : 0))))
    readonly property real primaryTopY: Math.round(root.topClearance)
    readonly property real secondaryTopY: Math.round(primaryTopY + root.primaryHeight + cardGap)
    readonly property real maxSecondaryHeight: Math.max(0, availableTotalHeight - targetPrimaryHeight - mediaHeight - cardGap * 2)
    readonly property real mediaTopY: Math.round(root.secondaryHeight > 0 ? (secondaryTopY + root.secondaryHeight + cardGap) : (primaryTopY + root.primaryHeight + cardGap))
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
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    Behavior on secondaryHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    readonly property alias blurBackgroundItem: primarySurface.blurItem
    readonly property var blurBackgroundItems: [primarySurface.blurItem, secondarySurface.blurItem, mediaSurface.blurItem]

    property bool panelPresented: false
    property bool contentRetained: false
    readonly property var mediaCard: mediaLoader.item
    property bool presentationOpen: false
    readonly property real revealProgress: revealController.spatialProgress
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
        if (mediaCard)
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
        presentationOpen = false;
        panelPresented = false;
        if (mediaCard)
            mediaCard.closeOutputs();
        if (quickSettingsLoader.item)
            quickSettingsLoader.item.editMode = false;
        if (!PersonalizationConfig.keepSidebarsLoaded)
            contentRetained = false;
        root.presentationClosed();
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
            if (mediaCard)
                mediaCard.closeOutputs();
            beginClosing();
        }
    }

    onPresentationAllowedChanged: {
        if (presentationAllowed)
            startPresentation();
    }

    onContentReadyChanged: {
        if (contentReady)
            startPresentation();
    }

    M3.RevealContainer {
        id: revealController
        controllerOnly: true
        open: root.presentationOpen
        originEdge: root.onLeft ? "left" : "right"
        revealMode: "grow"
        speed: M3Motion.normal
        onClosed: {
            if (!root.presentationOpen && root.panelPresented)
                root.finishClosing();
        }
    }

    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth

    // 1. Detached Primary Quick Settings card (top)
    FloatingCardSurface {
        id: primarySurface

        active: root.panelPresented
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.spatialProgress
        effectsProgress: revealController.effectsProgress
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

    // 2. Detached Subview card (opened between primarySurface and mediaSurface)
    FloatingCardSurface {
        id: secondarySurface

        active: root.panelPresented && root.hasSubView && root.secondaryHeight > 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.spatialProgress
        effectsProgress: revealController.effectsProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.secondaryTopY
        width: root.sidebarWidth
        height: root.secondaryHeight

        Loader {
            id: subViewLoader

            anchors.fill: parent
            active: root.contentRetained && root.hasSubView
            sourceComponent: root.hasSubView ? (root.subViewComponents[root.activeSubView] || null) : null
        }
    }

    // 3. Detached Media Player card (always at the bottom)
    FloatingCardSurface {
        id: mediaSurface

        active: root.panelPresented
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        spatialProgress: revealController.spatialProgress
        effectsProgress: revealController.effectsProgress
        uiScale: root.uiScale
        borderWidth: mediaCard && mediaCard.hasReadyArt ? 0 : 1
        blurEnabled: !(mediaCard && mediaCard.hasReadyArt)
        surfaceColor: mediaCard && mediaCard.hasReadyArt ? "transparent" : Appearance.applyAlpha(Appearance.colors.colLayer0Base, PersonalizationConfig.sidebarOpacity >= 0 ? PersonalizationConfig.sidebarOpacity : PersonalizationConfig.shellBackgroundOpacity)
        x: root.cardX
        y: root.mediaTopY
        width: root.sidebarWidth
        height: root.mediaHeight

        Loader {
            id: mediaLoader
            anchors.fill: parent
            active: root.contentRetained
            sourceComponent: mediaCardComponent
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            roleId: root.roleId
            screen: root.panelScreen
            foreground: root.contentOperational && !root.hasSubView
        }
    }

    Component {
        id: mediaCardComponent

        MediaPlayerCard {
            anchors.fill: parent
            activeTracking: root.contentOperational
            expanded: !PersonalizationConfig.sidebarMediaCardCompact
            cardRadius: mediaSurface.cardRadius / root.uiScale
        }
    }

    Component {
        id: subNetworkComponent
        NetworkContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subBluetoothComponent
        BluetoothContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subIdleComponent
        IdleContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subAudioComponent
        AudioContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subMicrophoneComponent
        MicrophoneContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subNightComponent
        NightModeContent {
            roleId: root.roleId
            outerPadding: NexusStyle.padding.large
        }
    }
}
