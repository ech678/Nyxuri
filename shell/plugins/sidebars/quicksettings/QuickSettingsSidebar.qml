import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

Item {
    id: root

    signal presentationClosed()

    property string roleId: "quicksettings"
    property var panelScreen: null
    property bool presentationAllowed: true
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded

    readonly property bool requestedOpen: WidgetState.isSidebarOpen(root.roleId)
    readonly property bool onLeft: PersonalizationConfig.sidebarSide(root.roleId) === "left"
    readonly property string originEdge: root.onLeft ? "left" : "right"
    readonly property bool framed: PersonalizationConfig.sidebarFramed

    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView
    readonly property string activeSubView: SidebarPolicy.subviewIds(root.roleId).indexOf(root.activeView) >= 0 ? root.activeView : ""
    readonly property bool hasSubView: root.activeSubView.length > 0
    readonly property var subViewComponents: ({
            "network": subNetworkComponent,
            "bluetooth": subBluetoothComponent,
            "idle": subIdleComponent,
            "audio": subAudioComponent,
            "microphone": subMicrophoneComponent,
            "night": subNightComponent
        })

    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: M3Tokens.padding.large
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)

    readonly property real layoutHeight: height > 0 ? height : (panelScreen ? panelScreen.height : 0)
    readonly property real uiScale: layoutHeight > 0 ? Math.max(0.8, Math.min(1.0, layoutHeight / 1080)) : 1.0
    readonly property real configuredBaseWidth: M3Tokens.dp(PersonalizationConfig.quickSettingsWidth)
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    property real _availableHeightValue: 0
    readonly property real availableTotalHeight: _availableHeightValue

    function refreshAvailableHeight() {
        root._availableHeightValue = Math.max(0, root.layoutHeight - root.topClearance - root.bottomClearance);
    }

    function scheduleAvailableHeightRefresh() {
        Qt.callLater(root.refreshAvailableHeight);
    }

    onHeightChanged: root.scheduleAvailableHeightRefresh()
    onTopClearanceChanged: root.scheduleAvailableHeightRefresh()
    onBottomClearanceChanged: root.scheduleAvailableHeightRefresh()

    readonly property bool fullHeight: PersonalizationConfig.quickSettingsHeightMode === "full"
    readonly property real desiredContentHeight: quickSettingsLoader.item ? Math.ceil(quickSettingsLoader.item.desiredHeight) : 0
    property real sheetHeight: root.fullHeight
        ? root.availableTotalHeight
        : Math.min(root.availableTotalHeight, Math.max(M3Tokens.dp(260), root.desiredContentHeight))

    Behavior on sheetHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth

    readonly property alias blurBackgroundItem: sheetFrame.blurItem
    readonly property var blurBackgroundItems: {
        if (root.framed)
            return sheetFrame.blurItem ? [sheetFrame.blurItem] : [];
        return unifiedIsland.blurItem ? [unifiedIsland.blurItem] : [];
    }

    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    readonly property real revealProgress: revealController.spatialProgress
    readonly property bool contentReady: quickSettingsLoader.status === Loader.Ready && quickSettingsLoader.item !== null && quickSettingsLoader.item.readyForPresentation
    readonly property bool contentOperational: root.panelPresented
    readonly property var mediaCard: quickSettingsLoader.item ? quickSettingsLoader.item.mediaCard : null

    function preparePresentation() {
        root.contentRetained = true;
        root.startPresentation();
    }

    function startPresentation() {
        if (!root.requestedOpen || !root.contentReady || !root.presentationAllowed)
            return;
        root.panelPresented = true;
        root.presentationOpen = true;
    }

    function beginClosing() {
        if (root.mediaCard)
            root.mediaCard.closeOutputs();
        root.presentationOpen = false;
        if (root.panelPresented)
            return;
        if (!root.keepLoaded)
            root.contentRetained = false;
        root.presentationClosed();
    }

    function finishClosing() {
        if (root.requestedOpen)
            return;
        root.presentationOpen = false;
        root.panelPresented = false;
        if (root.mediaCard)
            root.mediaCard.closeOutputs();
        if (quickSettingsLoader.item)
            quickSettingsLoader.item.editMode = false;
        if (!root.keepLoaded)
            root.contentRetained = false;
        root.presentationClosed();
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return sheetFrame.containsPoint(root, hostX, hostY);
    }

    Component.onCompleted: {
        root.scheduleAvailableHeightRefresh();
        if (root.requestedOpen)
            root.preparePresentation();
    }

    onRequestedOpenChanged: {
        if (root.requestedOpen) {
            root.preparePresentation();
        } else {
            if (root.mediaCard)
                root.mediaCard.closeOutputs();
            root.beginClosing();
        }
    }

    onPresentationAllowedChanged: {
        if (root.presentationAllowed)
            root.startPresentation();
    }

    onContentReadyChanged: {
        if (root.contentReady)
            root.startPresentation();
    }

    M3.RevealContainer {
        id: revealController

        controllerOnly: true
        open: root.presentationOpen
        originEdge: root.originEdge
        revealMode: "grow"
        speed: M3Motion.normal

        onClosed: {
            if (!root.presentationOpen && root.panelPresented)
                root.finishClosing();
        }
    }

    SidebarSheetFrame {
        id: sheetFrame

        active: root.panelPresented
        framed: root.framed
        originEdge: root.originEdge
        revealProgress: root.revealProgress
        spatialProgress: revealController.spatialProgress
        effectsProgress: revealController.effectsProgress
        uiScale: root.uiScale
        contentPadding: 0
        blurEnabled: PersonalizationConfig.sidebarBlurEnabled
        x: root.cardX
        y: root.topClearance
        width: root.sidebarWidth
        height: root.sheetHeight

        FloatingIsland {
            id: unifiedIsland

            z: 0
            anchors.fill: parent
            visible: !root.framed
            active: !root.framed && root.panelPresented
            originEdge: root.originEdge
            staggerIndex: 0
            revealProgress: root.revealProgress
            spatialProgress: revealController.spatialProgress
            effectsProgress: revealController.effectsProgress
            islandRadius: M3Tokens.shape.extraLarge
            blurEnabled: PersonalizationConfig.sidebarBlurEnabled
        }

        Item {
            id: contentHost

            z: 1
            anchors.fill: parent

            Loader {
                id: quickSettingsLoader

                anchors.fill: parent
                active: root.contentRetained
                asynchronous: true
                opacity: root.hasSubView ? 0 : 1
                visible: opacity > 0.001
                enabled: !root.hasSubView
                sourceComponent: quickSettingsComponent

                Behavior on opacity {
                    enabled: M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            Loader {
                id: subViewLoader

                anchors.fill: parent
                active: root.contentRetained && root.hasSubView
                opacity: root.hasSubView ? 1 : 0
                visible: opacity > 0.001
                sourceComponent: root.hasSubView ? (root.subViewComponents[root.activeSubView] || null) : null

                Behavior on opacity {
                    enabled: M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            roleId: root.roleId
            screen: root.panelScreen
            foreground: root.contentOperational && !root.hasSubView
            mediaActive: root.contentOperational
        }
    }

    Component {
        id: subNetworkComponent

        NetworkContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subBluetoothComponent

        BluetoothContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subIdleComponent

        IdleContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subAudioComponent

        AudioContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subMicrophoneComponent

        MicrophoneContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
            foreground: root.contentOperational
        }
    }

    Component {
        id: subNightComponent

        NightModeContent {
            roleId: root.roleId
            outerPadding: M3Tokens.padding.large
        }
    }
}
