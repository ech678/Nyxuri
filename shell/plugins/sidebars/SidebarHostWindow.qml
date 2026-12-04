import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons
import "../../commons/SidebarPolicy.js" as SidebarPolicy
import "dashboard"
import "quicksettings"
import qs.services
import qs.ui

PanelWindow {
    id: root

    property string lastOpenedSidebar: "dashboard"
    property string openingScreenName: ""
    property bool overviewOpenedDashboard: false
    property bool overviewOpenedQuickSettings: false
    readonly property bool sameEdge: PersonalizationConfig.sidebarPositions.dashboard
                                     === PersonalizationConfig.sidebarPositions.quickSettings

    function reconcileSidebars() {
        const positions = PersonalizationConfig.sidebarPositions;
        const state = SidebarPolicy.resolveOpenState(WidgetState.dashboardSidebarOpen,
                                                     WidgetState.quickSettingsOpen, lastOpenedSidebar,
                                                     positions.dashboard, positions.quickSettings);
        if (WidgetState.dashboardSidebarOpen && !state.dashboard && SystemCardDragSession.active)
            SystemCardDragSession.requestCancel();
        WidgetState.dashboardSidebarOpen = state.dashboard;
        WidgetState.quickSettingsOpen = state.quickSettings;
    }

    function sidebarOpen(target) {
        return SidebarPolicy.targetOpen(target, WidgetState.dashboardSidebarOpen,
                                        WidgetState.quickSettingsOpen, WidgetState.dashboardSidebarView);
    }

    function toggleSidebar(target) {
        const current = root.sidebarOpen(target);
        return current === null ? "INVALID_SIDE" : root.setSidebarOpen(target, !current);
    }

    function setSidebarOpen(target, open) {
        const role = SidebarPolicy.normalizeTarget(target);
        if (role === "")
            return "INVALID_SIDE";
        const requestedView = String(target || "").trim().toLowerCase();
        if (open && requestedView === "weather")
            WidgetState.dashboardSidebarView = requestedView;
        if (role === "dashboard")
            WidgetState.dashboardSidebarOpen = open;
        else
            WidgetState.quickSettingsOpen = open;
        const legacy = String(target || "").trim().toLowerCase();
        const label = legacy === "left" || legacy === "right" ? legacy : role;
        return label.toUpperCase() + (open ? "_OPEN" : "_CLOSED");
    }

    function opened(role) {
        lastOpenedSidebar = role;
        reconcileSidebars();
        const requested = BrightnessService.getScreenByName(openingScreenName || (role === "quicksettings"
                                                                                  ? WidgetState.quickSettingsScreenName :
                                                                                    ""));
        const nextScreen = requested || BrightnessService.activeScreen;
        if (nextScreen)
            retainedScreenName = nextScreen.name;
    }

    function openOnScreen(role, view, screenName) {
        const views = role === "dashboard" ? ["info", "weather"] : role === "quicksettings" ? ["settings", "network",
                                                                                               "bluetooth",
                                                                                               "audio", "microphone",
                                                                                               "idle", "night"] :
                                                                                              [];
        if (views.indexOf(view) < 0)
            return "INVALID_VIEW";
        const requestedScreen = BrightnessService.getScreenByName(screenName);
        if (!requestedScreen)
            return "SCREEN_UNAVAILABLE";

        openingScreenName = requestedScreen.name;
        retainedScreenName = requestedScreen.name;
        if (role === "dashboard") {
            WidgetState.dashboardSidebarView = view;
        } else {
            WidgetState.quickSettingsScreenName = requestedScreen.name;
            WidgetState.quickSettingsView = view;
        }
        const result = setSidebarOpen(role, true);
        openingScreenName = "";
        return result;
    }

    readonly property bool anySidebarOpen: WidgetState.dashboardSidebarOpen || WidgetState.quickSettingsOpen
    readonly property var fallbackScreen: BrightnessService.activeScreen || (Quickshell.screens.length > 0
                                                                             ? Quickshell.screens[0] : null)
    // DPMS cycles can replace the Screen instance while preserving its name.
    property string retainedScreenName: ""
    readonly property var retainedScreen: BrightnessService.getScreenByName(retainedScreenName)

    screen: retainedScreen || fallbackScreen
    onScreenChanged: WidgetState.sidebarScreenName = screen ? screen.name : ""
    visible: (retainedScreen !== null || fallbackScreen !== null) && (root.anySidebarOpen
                                                                      || dashboardSidebar.panelPresented
                                                                      || quickSettingsSidebar.panelPresented)
    color: "transparent"

    anchors {
        left: true
        top: true
        right: true
        bottom: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nyxuri-shell-sidebars"
    // Reveal from physical screen edges, including the bar/dock reserved area.
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: (root.anySidebarOpen && !CompositorDriver.inOverview)
                                 ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Binding {
        target: WidgetState
        property: "sidebarPresentationActive"
        value: root.anySidebarOpen || dashboardSidebar.panelPresented || quickSettingsSidebar.panelPresented
    }

    IpcHandler {
        target: "sidebar"

        function open(target: string): string {
            return root.setSidebarOpen(target, true);
        }

        function close(target: string): string {
            return root.setSidebarOpen(target, false);
        }

        function toggle(target: string): string {
            return root.toggleSidebar(target);
        }
    }

    mask: Region {
        item: (root.anySidebarOpen && !CompositorDriver.inOverview) ? interactionRegion : null

        Region { item: CompositorDriver.inOverview ? dashboardSidebar.blurBackgroundItems[0] : null }
        Region { item: CompositorDriver.inOverview ? dashboardSidebar.blurBackgroundItems[1] : null }
        Region { item: CompositorDriver.inOverview ? dashboardSidebar.blurBackgroundItems[2] : null }
        Region { item: CompositorDriver.inOverview ? quickSettingsSidebar.blurBackgroundItems[0] : null }
        Region { item: CompositorDriver.inOverview ? quickSettingsSidebar.blurBackgroundItems[1] : null }
        Region { item: CompositorDriver.inOverview ? quickSettingsSidebar.blurBackgroundItems[2] : null }

        HotCornerExclusionRegion {
            active: NiriConfigService.ready("hot-corners")
            cornerActions: PersonalizationConfig.hotCornerActions
            surfaceWidth: root.width
            surfaceHeight: root.height
        }
    }

    Component.onCompleted: {
        if (root.fallbackScreen)
            root.retainedScreenName = root.fallbackScreen.name;
        WidgetState.sidebarScreenName = root.screen ? root.screen.name : "";
        root.reconcileSidebars();
    }

    Connections {
        target: WidgetState

        function onQuickSettingsScreenNameChanged() {
            const requestedScreen = BrightnessService.getScreenByName(WidgetState.quickSettingsScreenName);
            if (requestedScreen)
                root.retainedScreenName = requestedScreen.name;
        }

        function onDashboardSidebarOpenChanged() {
            if (WidgetState.dashboardSidebarOpen)
                root.opened("dashboard");
        }

        function onQuickSettingsOpenChanged() {
            if (WidgetState.quickSettingsOpen)
                root.opened("quicksettings");
        }
    }

    Connections {
        target: CompositorDriver

        function onInOverviewChanged() {
            if (CompositorDriver.inOverview) {
                if (!root.sameEdge) {
                    if (!WidgetState.dashboardSidebarOpen) {
                        root.overviewOpenedDashboard = true;
                        WidgetState.dashboardSidebarOpen = true;
                    }
                    if (!WidgetState.quickSettingsOpen) {
                        root.overviewOpenedQuickSettings = true;
                        WidgetState.quickSettingsOpen = true;
                    }
                }
            } else {
                if (root.overviewOpenedDashboard) {
                    root.overviewOpenedDashboard = false;
                    WidgetState.dashboardSidebarOpen = false;
                }
                if (root.overviewOpenedQuickSettings) {
                    root.overviewOpenedQuickSettings = false;
                    WidgetState.quickSettingsOpen = false;
                }
            }
        }
    }

    Connections {
        target: PersonalizationConfig
        function onSidebarPositionsChanged() {
            if (SystemCardDragSession.active)
                SystemCardDragSession.requestCancel();
            root.reconcileSidebars();
            // A settings change can move already visible panels onto the same
            // edge. Retire the losing surface immediately instead of overlapping.
            if (root.sameEdge) {
                if (!WidgetState.dashboardSidebarOpen)
                    dashboardSidebar.finishClosing();
                if (!WidgetState.quickSettingsOpen)
                    quickSettingsSidebar.finishClosing();
            }
        }
    }

    Item {
        id: interactionRegion

        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.anySidebarOpen && !CompositorDriver.inOverview
        acceptedButtons: Qt.LeftButton

        onClicked: mouse => {
            if (WidgetState.dashboardSidebarOpen && !dashboardSidebar.containsPoint(mouse.x, mouse.y))
                WidgetState.dashboardSidebarOpen = false;

            if (WidgetState.quickSettingsOpen && !quickSettingsSidebar.containsPoint(mouse.x, mouse.y))
                WidgetState.quickSettingsOpen = false;
        }
    }

    DashboardSidebar {
        id: dashboardSidebar
        presentationAllowed: !root.sameEdge || !quickSettingsSidebar.panelPresented

        anchors.fill: parent
        panelScreen: root.screen
    }

    QuickSettingsSidebar {
        id: quickSettingsSidebar
        presentationAllowed: !root.sameEdge || !dashboardSidebar.panelPresented

        anchors.fill: parent
        panelScreen: root.screen
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: dashboardSidebar.blurBackgroundItem
        additionalBackgroundItems: dashboardSidebar.blurBackgroundItems.concat(quickSettingsSidebar.blurBackgroundItems)
    }

    Shortcut {
        sequence: "Esc"
        context: Qt.WindowShortcut
        enabled: root.anySidebarOpen
        onActivated: {
            if (SystemCardDragSession.active) {
                SystemCardDragSession.requestCancel();
                return;
            }

            WidgetState.closeAllPopups();
        }
    }
}
