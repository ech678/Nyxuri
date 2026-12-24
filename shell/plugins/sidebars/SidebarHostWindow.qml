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

    property string lastOpenedSidebar: SidebarPolicy.defaultRole()
    property string openingScreenName: ""
    property int _extensionRevision: 0
    readonly property bool sameEdge: root._extensionRevision >= 0 && SidebarPolicy.positionsShareEdge(PersonalizationConfig.sidebarPositions)
    property var rolePanels: ({})
    readonly property var roleComponents: ({
            "dashboard": dashboardSidebarComponent,
            "quicksettings": quickSettingsSidebarComponent
        })

    readonly property var extensionPanels: {
        const rows = PluginRegistry.sidebarPanels || [];
        const out = [];
        for (let i = 0; i < rows.length; i++) {
            const row = rows[i];
            if (!row || !row.id || !row.entryUrl)
                continue;
            if (!StateProjection.isEnabledUnit(row.unitId) || !PluginRegistry.dependenciesReady(row.unitId))
                continue;
            out.push({
                id: row.id,
                extension: true,
                entryUrl: row.entryUrl,
                width: Number(row.width) > 0 ? Number(row.width) : 420,
                side: row.side === "right" ? "right" : "left",
                sourceRevision: String(row.sourceRevision || ""),
                component: ""
            });
        }
        return out;
    }

    function panelFor(role) {
        return root.rolePanels[role] || null;
    }

    function registerPanel(role, panel) {
        const next = Object.assign({}, root.rolePanels);
        if (panel)
            next[role] = panel;
        else
            delete next[role];
        root.rolePanels = next;
    }

    function rolePanelPresented(role) {
        const panel = root.panelFor(role);
        return !!(panel && panel.panelPresented === true);
    }

    function anyPanelPresented() {
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i) {
            if (root.rolePanelPresented(ids[i]))
                return true;
        }
        return false;
    }

    function otherPanelPresented(role) {
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i) {
            if (ids[i] !== role && root.rolePanelPresented(ids[i]))
                return true;
        }
        return false;
    }

    function blurBackgroundItems() {
        const out = [];
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i) {
            const panel = root.panelFor(ids[i]);
            const items = panel && panel.blurBackgroundItems ? panel.blurBackgroundItems : [];
            for (let j = 0; j < items.length; ++j) {
                if (items[j] && out.indexOf(items[j]) < 0)
                    out.push(items[j]);
            }
        }
        return out;
    }

    function primaryBlurBackgroundItem() {
        const items = root.blurBackgroundItems();
        return items.length > 0 ? items[0] : null;
    }

    function panelContains(panel, x, y) {
        if (!panel)
            return false;
        if (typeof panel.containsPoint === "function")
            return panel.containsPoint(x, y);
        if (typeof panel.contains === "function")
            return panel.contains(panel.mapFromItem(root, Qt.point(x, y)));
        return false;
    }

    function overviewMaskItem(index) {
        if (!CompositorDriver.inOverview)
            return null;
        const items = root.blurBackgroundItems();
        return index >= 0 && index < items.length ? items[index] : null;
    }

    function reconcileSidebars() {
        const positions = PersonalizationConfig.sidebarPositions;
        const openStates = {};
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i)
            openStates[ids[i]] = WidgetState.isSidebarOpen(ids[i]);
        const state = SidebarPolicy.resolveOpenState(openStates, lastOpenedSidebar, positions);
        for (let i = 0; i < ids.length; ++i) {
            const entry = SidebarPolicy.role(ids[i]);
            if (entry && entry.closeCancelsDrag && openStates[ids[i]] && !state[ids[i]] && SystemCardDragSession.active)
                SystemCardDragSession.requestCancel();
        }
        for (let j = 0; j < ids.length; ++j) {
            if (WidgetState.isSidebarOpen(ids[j]) !== state[ids[j]])
                WidgetState.setSidebarOpen(ids[j], state[ids[j]]);
        }
    }

    function sidebarOpen(target) {
        const openStates = {};
        const views = {};
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i) {
            openStates[ids[i]] = WidgetState.isSidebarOpen(ids[i]);
            views[ids[i]] = WidgetState.sidebarView(ids[i]);
        }
        return SidebarPolicy.targetOpen(target, openStates, views);
    }

    function toggleSidebar(target) {
        const current = root.sidebarOpen(target);
        return current === null ? "INVALID_SIDE" : root.setSidebarOpen(target, !current);
    }

    function setSidebarOpen(target, open) {
        const role = SidebarPolicy.normalizeTarget(target);
        if (role === "")
            return "INVALID_SIDE";
        if (open) {
            const requestedView = SidebarPolicy.targetView(target);
            if (requestedView !== "")
                WidgetState.setSidebarView(role, requestedView);
        }
        WidgetState.setSidebarOpen(role, !!open);
        const alias = String(target || "").trim().toLowerCase();
        const label = alias === "left" || alias === "right" ? alias : role;
        return label.toUpperCase() + (open ? "_OPEN" : "_CLOSED");
    }

    function opened(role) {
        lastOpenedSidebar = role;
        reconcileSidebars();
        const requested = BrightnessService.getScreenByName(openingScreenName || WidgetState.sidebarScreenNameFor(role));
        const nextScreen = requested || BrightnessService.activeScreen;
        if (nextScreen)
            retainedScreenName = nextScreen.name;
    }

    function openOnScreen(role, view, screenName) {
        const request = SidebarPolicy.openOnScreen(role, view);
        if (!request)
            return "INVALID_VIEW";
        const requestedScreen = BrightnessService.getScreenByName(screenName);
        if (!requestedScreen)
            return "SCREEN_UNAVAILABLE";

        openingScreenName = requestedScreen.name;
        retainedScreenName = requestedScreen.name;
        WidgetState.setSidebarScreenName(request.role, requestedScreen.name);
        WidgetState.setSidebarView(request.role, request.view);
        const result = setSidebarOpen(role, true);
        openingScreenName = "";
        return result;
    }

    readonly property bool anySidebarOpen: WidgetState.anySidebarOpen
    readonly property bool panelsPresented: root.anyPanelPresented()
    property bool _rolesOpen: false
    property bool _postFrameReady: false
    property bool _postFramePrewarmScheduled: false
    onAnySidebarOpenChanged: {
        if (root.anySidebarOpen)
            root._rolesOpen = true;
        else if (!root.panelsPresented)
            root._rolesOpen = false;
    }
    onPanelsPresentedChanged: {
        if (!root.panelsPresented && !root.anySidebarOpen)
            root._rolesOpen = false;
    }
    readonly property bool rolesMounted: root._rolesOpen || root.anySidebarOpen
        || root._postFrameReady
        || (CompositorDriver.inOverview && PersonalizationConfig.overviewEnabled)
    readonly property bool postFrameWanted: PersonalizationConfig.keepSidebarsLoaded && ShellStartupService.postFirstFrame && !root._postFrameReady
    function prewarmAfterFirstFrame() {
        if (!root.postFrameWanted || root._postFramePrewarmScheduled)
            return;
        root._postFramePrewarmScheduled = true;
        Qt.callLater(() => {
            root._postFrameReady = true;
        });
    }
    onPostFrameWantedChanged: root.prewarmAfterFirstFrame()
    readonly property var fallbackScreen: BrightnessService.activeScreen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    // DPMS cycles can replace the Screen instance while preserving its name.
    property string retainedScreenName: ""
    readonly property var retainedScreen: BrightnessService.getScreenByName(retainedScreenName)

    screen: retainedScreen || fallbackScreen
    onScreenChanged: WidgetState.sidebarScreenName = screen ? screen.name : ""
    visible: (retainedScreen !== null || fallbackScreen !== null) && (root.anySidebarOpen || root.anyPanelPresented())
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
    WlrLayershell.keyboardFocus: (root.anySidebarOpen && !CompositorDriver.inOverview) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Binding {
        target: WidgetState
        property: "sidebarPresentationActive"
        value: root.anySidebarOpen || root.anyPanelPresented()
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

        Region {
            item: root.overviewMaskItem(0)
        }
        Region {
            item: root.overviewMaskItem(1)
        }
        Region {
            item: root.overviewMaskItem(2)
        }
        Region {
            item: root.overviewMaskItem(3)
        }
        Region {
            item: root.overviewMaskItem(4)
        }
        Region {
            item: root.overviewMaskItem(5)
        }
        Region {
            item: root.overviewMaskItem(6)
        }
        Region {
            item: root.overviewMaskItem(7)
        }
        Region {
            item: root.overviewMaskItem(8)
        }
        Region {
            item: root.overviewMaskItem(9)
        }
        Region {
            item: root.overviewMaskItem(10)
        }
        Region {
            item: root.overviewMaskItem(11)
        }

        HotCornerExclusionRegion {
            active: CompositorDriver.hotCornersReady
            cornerActions: PersonalizationConfig.hotCornerActions
            surfaceWidth: root.width
            surfaceHeight: root.height
        }
    }

    Component.onCompleted: {
        root.prewarmAfterFirstFrame();
        root.syncExtensionRoles();
        WidgetState.refreshExtensionRoles(PluginRegistry.sidebarPanels);
        ActionGateway.sidebarHost = root;
        if (root.fallbackScreen)
            root.retainedScreenName = root.fallbackScreen.name;
        WidgetState.sidebarScreenName = root.screen ? root.screen.name : "";
        root.reconcileSidebars();
    }

    Component.onDestruction: {
        if (ActionGateway.sidebarHost === root)
            ActionGateway.sidebarHost = null;
    }

    function syncExtensionRoles() {
        const rows = PluginRegistry.sidebarPanels || [];
        SidebarPolicy.setExtensionRoles(rows);
        if (typeof ActionGateway.refreshSidebarRoles === "function")
            ActionGateway.refreshSidebarRoles(rows);
        root._extensionRevision++;
    }

    Connections {
        target: WidgetState

        function onSidebarScreenChanged(role, screenName) {
            const requestedScreen = BrightnessService.getScreenByName(screenName);
            if (requestedScreen)
                root.retainedScreenName = requestedScreen.name;
        }

        function onSidebarOpenChanged(role, open) {
            if (open)
                root.opened(role);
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
                const ids = SidebarPolicy.roleIds();
                for (let i = 0; i < ids.length; ++i) {
                    if (WidgetState.isSidebarOpen(ids[i]))
                        continue;
                    const panel = root.panelFor(ids[i]);
                    if (panel && typeof panel.finishClosing === "function")
                        panel.finishClosing();
                }
            }
        }
    }

    Connections {
        target: StateProjection

        function onUnitsChanged() {
            const rows = PluginRegistry.sidebarPanels || [];
            for (let i = 0; i < rows.length; ++i) {
                if ((!StateProjection.isEnabledUnit(rows[i].unitId) || !PluginRegistry.dependenciesReady(rows[i].unitId))
                        && WidgetState.isSidebarOpen(rows[i].id))
                    WidgetState.setSidebarOpen(rows[i].id, false);
            }
        }
    }

    Connections {
        target: PluginRegistry

        function onPluginsChanged() {
            root.syncExtensionRoles();
            WidgetState.refreshExtensionRoles(PluginRegistry.sidebarPanels);
            const ids = SidebarPolicy.extensionIds();
            const rows = PluginRegistry.sidebarPanels || [];
            for (let i = 0; i < ids.length; ++i) {
                if (!WidgetState.isSidebarOpen(ids[i]))
                    continue;
                const row = rows.find(entry => entry.id === ids[i]);
                if (!row || !StateProjection.isEnabledUnit(row.unitId) || !PluginRegistry.dependenciesReady(row.unitId))
                    WidgetState.setSidebarOpen(ids[i], false);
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
            const ids = SidebarPolicy.roleIds();
            for (let i = 0; i < ids.length; ++i) {
                const role = ids[i];
                if (!WidgetState.isSidebarOpen(role))
                    continue;
                const panel = root.panelFor(role);
                if (!root.panelContains(panel, mouse.x, mouse.y))
                    WidgetState.setSidebarOpen(role, false);
            }
        }
    }

    Item {
        id: sidebarLayer
        anchors.fill: parent

        Repeater {
            model: SidebarPolicy.roles().filter(entry => entry.extension !== true)

            delegate: Loader {
                id: sidebarLoader

                required property var modelData
                readonly property string roleId: modelData.id
                anchors.fill: parent
                active: root.rolesMounted
                sourceComponent: root.roleComponents[modelData.component] || null
                onLoaded: {
                    if (!item)
                        return;
                    item.roleId = sidebarLoader.roleId;
                    item.panelScreen = Qt.binding(() => root.screen);
                    item.presentationAllowed = Qt.binding(() => !root.sameEdge || !root.otherPanelPresented(sidebarLoader.roleId));
                    root.registerPanel(sidebarLoader.roleId, item);
                }
                onItemChanged: {
                    if (!item)
                        root.registerPanel(sidebarLoader.roleId, null);
                }
                Component.onDestruction: root.registerPanel(sidebarLoader.roleId, null)
            }
        }

        Repeater {
            model: root.extensionPanels

            delegate: Item {
                id: extensionPanel

                required property var modelData
                readonly property string roleId: modelData.id
                readonly property int panelWidth: modelData.width
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: modelData.side === "left" ? parent.left : undefined
                anchors.right: modelData.side === "right" ? parent.right : undefined
                width: modelData.width
                visible: WidgetState.isSidebarOpen(extensionPanel.roleId)

                Loader {
                    id: extensionLoader

                    anchors.fill: parent
                    source: modelData.entryUrl
                        + (modelData.sourceRevision ? "?v=" + encodeURIComponent(modelData.sourceRevision) : "")
                    onLoaded: {
                        if (!item)
                            return;
                        item.roleId = extensionPanel.roleId;
                        if (item.panelWidth !== undefined)
                            item.panelWidth = extensionPanel.panelWidth;
                        if (item.panelScreen !== undefined)
                            item.panelScreen = Qt.binding(() => root.screen);
                        root.registerPanel(extensionPanel.roleId, item);
                    }
                    onItemChanged: {
                        if (!item)
                            root.registerPanel(extensionPanel.roleId, null);
                    }
                }

                Component.onDestruction: root.registerPanel(extensionPanel.roleId, null)
            }
        }
    }

    Component {
        id: dashboardSidebarComponent

        DashboardSidebar {
            anchors.fill: parent
        }
    }

    Component {
        id: quickSettingsSidebarComponent

        QuickSettingsSidebar {
            anchors.fill: parent
        }
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: root.primaryBlurBackgroundItem()
        additionalBackgroundItems: root.blurBackgroundItems()
        blurEnabled: PersonalizationConfig.sidebarBlurEnabled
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
