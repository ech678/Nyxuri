import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import "../common"
import "./notifications"
import "./infotools"
import "./weather"

// M3 Expressive Side Sheet Dashboard (default left, default 420dp wide, full height).
// Unified single-container architecture in both framed and frameless modes:
//   - Primary Tabs (Inbox | Tools | Weather) sit flush at the top sharing the
//     same surface, separated by a 1dp hairline divider and a 3dp sliding underline.
//   - Weather rises full-bleed behind the translucent tab row and smoothly adapts
//     tab ink to day/night sky contrast.
Item {
    id: root

    signal presentationClosed

    property string roleId: "dashboard"
    property var panelScreen: null
    property bool presentationAllowed: true
    property var weatherSourceOverride: null
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded

    readonly property bool requestedOpen: WidgetState.isSidebarOpen(root.roleId)
    readonly property bool onLeft: PersonalizationConfig.sidebarSide(root.roleId) === "left"
    readonly property string originEdge: root.onLeft ? "left" : "right"
    readonly property bool framed: PersonalizationConfig.sidebarFramed
    readonly property string defaultView: SidebarPolicy.defaultView(root.roleId)
    readonly property string activeView: WidgetState.sidebarView(root.roleId) || root.defaultView
    readonly property bool isInfoView: root.activeView === "info"
    readonly property bool isToolsView: root.activeView === "tools"
    readonly property bool isWeatherView: SidebarPolicy.viewPrimaryOnly(root.roleId, root.activeView) && root.activeView === "weather"

    // ScreenBarLayout avoidance insets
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
    readonly property real configuredBaseWidth: M3Tokens.dp(PersonalizationConfig.dashboardSidebarWidth)
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    property real _availableHeightValue: 0
    readonly property real availableTotalHeight: _availableHeightValue

    function refreshAvailableHeight() {
        root._availableHeightValue = Math.max(0, layoutHeight - topClearance - bottomClearance);
    }
    function scheduleAvailableHeightRefresh() {
        Qt.callLater(root.refreshAvailableHeight);
    }
    onHeightChanged: root.scheduleAvailableHeightRefresh()
    onTopClearanceChanged: root.scheduleAvailableHeightRefresh()
    onBottomClearanceChanged: root.scheduleAvailableHeightRefresh()

    readonly property alias blurBackgroundItem: sheetFrame.blurItem
    readonly property var blurBackgroundItems: {
        if (root.framed)
            return sheetFrame.blurItem ? [sheetFrame.blurItem] : [];
        return unifiedIsland.blurItem ? [unifiedIsland.blurItem] : [];
    }

    property bool panelPresented: false
    property bool contentRetained: false
    readonly property var notificationList: notificationLoader.item
    readonly property var toolsPane: toolsLoader.item
    readonly property var weatherView: weatherLoader.item
    property bool presentationOpen: false
    readonly property real revealProgress: revealController.spatialProgress
    readonly property bool contentReady: true
    readonly property bool contentOperational: root.panelPresented
    readonly property int instantiatedViewCount: (weatherLoader.item ? 1 : 0) + (notificationLoader.item ? 1 : 0) + (toolsLoader.item ? 1 : 0)
    readonly property real cardX: root.onLeft ? root.leftClearance : root.width - root.rightClearance - root.sidebarWidth

    function syncNotificationsState() {
        const activeInfo = root.contentOperational && root.isInfoView;
        if (activeInfo) {
            NotificationService.hideAllPopups();
            NotificationService.markAllRead();
            DateTime.refreshNow();
        }
    }
    onContentOperationalChanged: root.syncNotificationsState()
    onIsInfoViewChanged: root.syncNotificationsState()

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
        presentationOpen = false;
        panelPresented = false;
        if (!root.keepLoaded)
            contentRetained = false;
        root.presentationClosed();
    }

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return sheetFrame.containsPoint(root, hostX, hostY);
    }

    function cycleTab(delta) {
        const views = SidebarPolicy.views(root.roleId);
        if (views.length === 0)
            return;
        const idx = Math.max(0, views.findIndex(v => v.id === root.activeView));
        const next = (idx + delta + views.length) % views.length;
        WidgetState.setSidebarView(root.roleId, views[next].id);
    }

    Component.onCompleted: {
        root.scheduleAvailableHeightRefresh();
        if (requestedOpen)
            preparePresentation();
    }

    onRequestedOpenChanged: {
        if (requestedOpen)
            preparePresentation();
        else
            beginClosing();
    }

    onPresentationAllowedChanged: {
        if (presentationAllowed)
            startPresentation();
    }

    onKeepLoadedChanged: {
        if (!root.keepLoaded && !requestedOpen && !root.panelPresented)
            root.contentRetained = false;
    }

    Shortcut {
        sequence: "Ctrl+PgDown"
        context: Qt.WindowShortcut
        enabled: root.contentOperational
        onActivated: root.cycleTab(1)
    }

    Shortcut {
        sequence: "Ctrl+PgUp"
        context: Qt.WindowShortcut
        enabled: root.contentOperational
        onActivated: root.cycleTab(-1)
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
        height: root.availableTotalHeight

        // Single unified floating island when frameless (tabs + body share one surface & blur)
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

        // 1. Active tab body (Weather rises full-bleed behind the translucent tab row)
        Item {
            id: viewHost
            z: 1
            anchors.fill: parent

            // --- Notifications ---
            Item {
                id: notifPaneWrap
                anchors.fill: parent
                anchors.topMargin: tabBar.height
                opacity: root.isInfoView ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    enabled: root.panelPresented && M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }

                Loader {
                    id: notificationLoader
                    anchors.fill: parent
                    anchors.topMargin: M3Tokens.padding.medium
                    anchors.leftMargin: M3Tokens.padding.large
                    anchors.rightMargin: M3Tokens.padding.large
                    anchors.bottomMargin: M3Tokens.padding.large
                    active: root.contentRetained && root.isInfoView
                    asynchronous: true
                    sourceComponent: notificationListComponent
                }
            }

            // --- Tools (Planner / Pomodoro / Stopwatch) ---
            Item {
                id: toolsPaneWrap
                anchors.fill: parent
                anchors.topMargin: tabBar.height
                opacity: root.isToolsView ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    enabled: root.panelPresented && M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }

                Loader {
                    id: toolsLoader
                    anchors.fill: parent
                    active: root.contentRetained && root.isToolsView
                    asynchronous: true
                    sourceComponent: toolsPaneComponent
                }
            }

            // --- Weather (full-bleed sky canvas masked once to exact outer container radius) ---
            Item {
                id: weatherPaneWrap
                anchors.fill: parent
                opacity: root.isWeatherView ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    enabled: root.panelPresented && M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }

                Item {
                    id: weatherMaskWrap
                    anchors.fill: parent
                    layer.enabled: root.isWeatherView
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: weatherMaskWrap.width
                            height: weatherMaskWrap.height
                            radius: root.framed ? sheetFrame.sheetRadius : unifiedIsland.islandRadius
                            antialiasing: true
                        }
                    }

                    Loader {
                        id: weatherLoader
                        anchors.fill: parent
                        active: root.contentRetained && root.isWeatherView
                        asynchronous: true
                        sourceComponent: weatherComponent
                    }
                }
            }
        }

        // 2. Seamless M3 Primary Tabs overlaid flush at the top of the shared container
        DashboardSidebarContent {
            id: tabBar
            z: 2
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: M3Tokens.dp(56)
            roleId: root.roleId
            screenName: root.panelScreen ? root.panelScreen.name : ""
            foreground: root.contentOperational
            overlayMode: root.isWeatherView && weatherLoader.item !== null
            overlayInk: weatherLoader.item ? weatherLoader.item.headerInk : M3Tokens.color.m3primary
            overlayInkMuted: weatherLoader.item ? weatherLoader.item.headerInkMuted : M3Tokens.color.m3onSurfaceVariant
        }
    }

    Component {
        id: notificationListComponent
        NotificationList {
            anchors.fill: parent
        }
    }

    Component {
        id: toolsPaneComponent
        ToolsPane {
            anchors.fill: parent
            active: root.contentOperational && root.isToolsView
        }
    }

    Component {
        id: weatherComponent
        WeatherView {
            embedded: true
            topChromeInset: tabBar.height
            weatherSourceOverride: root.weatherSourceOverride
            foreground: root.contentOperational && root.isWeatherView
            presentationActive: root.contentOperational && root.isWeatherView
        }
    }
}
