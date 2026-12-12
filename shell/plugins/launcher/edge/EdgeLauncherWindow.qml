pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import ".."
import "../../../commons/SpotlightCommands.js" as Commands

// Fork & Trim from references/caelestia/modules/launcher/Wrapper.qml
// Faithful 1:1 Caelestia bottom-edge drawer with concave skirt wings fusing seamlessly into screen bottom.
PanelWindow {
    id: root

    visible: false
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "nyxuri-shell-spotlight"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.windowPhase === "hidden" ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    Material.theme: Appearance.m3colors.darkmode ? Material.Dark : Material.Light
    Material.accent: Appearance.colors.colPrimary

    property string windowPhase: "hidden"
    property real offsetScale: 1
    property real _animTarget: 1
    property string mode: "apps"
    property string query: ""
    property int selectedResultIndex: 0
    property bool resultsRetained: false

    readonly property bool resultsLoaded: contentLoader.item !== null
    readonly property string appsLayout: "list"
    readonly property var resultsPanel: null
    readonly property bool showing: root.windowPhase !== "hidden" && root.visible
    readonly property int skirtRadius: NexusStyle.rounding.extraLarge
    readonly property real effectiveOpacity: PersonalizationConfig.spotlightOpacity >= 0
        ? PersonalizationConfig.spotlightOpacity
        : PersonalizationConfig.shellBackgroundOpacity
    readonly property color drawerFillColor: Appearance.applyAlpha(Appearance.m3colors.m3surface, effectiveOpacity)

    readonly property string effectiveMode: {
        if (root.query.startsWith(">"))
            return "commands";
        if (root.query.startsWith("/")) {
            const m = /^\/([^\s]*)/.exec(root.query);
            const cmd = m ? m[1].toLowerCase() : "";
            if (cmd === "wallpaper" || cmd === "wallpapers")
                return "wallpapers";
            if (cmd === "files")
                return "files";
            if (cmd === "apps")
                return "apps";
            return "commands";
        }
        return root.mode === "search" ? "apps" : root.mode;
    }
    readonly property string providerQuery: {
        if (root.query.startsWith(">"))
            return root.query.slice(1);
        if (root.query.startsWith("/")) {
            const spaceIdx = root.query.indexOf(" ");
            return spaceIdx >= 0 ? root.query.slice(spaceIdx + 1) : (effectiveMode === "commands" ? root.query.slice(1) : "");
        }
        return root.query;
    }

    readonly property var activeResults: {
        switch (effectiveMode) {
        case "wallpapers":
            return wallpaperProvider.results;
        case "files":
            return fileProvider.results;
        case "commands":
            return commandProvider.results;
        default:
            return appProvider.results;
        }
    }

    SpotlightAppProvider {
        id: appProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "apps"
        query: active ? root.providerQuery : ""
        order: UiPreferences.spotlightAppOrder
        limit: 60
    }

    SpotlightWallpaperProvider {
        id: wallpaperProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "wallpapers"
        query: active ? root.providerQuery : ""
    }

    SpotlightFileProvider {
        id: fileProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "files"
        query: active ? root.providerQuery : ""
        onActivated: root.requestClose()
    }

    SpotlightCommandProvider {
        id: commandProvider
        active: root.showing && root.windowPhase !== "closing" && root.effectiveMode === "commands"
        query: active ? root.providerQuery : ""
        sessionState: ({ mode: root.mode, tool: "" })
    }

    onActiveResultsChanged: {
        if (activeResults.length === 0)
            root.selectedResultIndex = -1;
        else if (root.selectedResultIndex < 0 || root.selectedResultIndex >= activeResults.length)
            root.selectedResultIndex = 0;
    }

    function normalizedMode(value) {
        const requested = String(value || "").toLowerCase();
        if (requested === "search" || requested === "apps")
            return "apps";
        if (requested === "wallpapers" || requested === "files" || requested === "commands")
            return requested;
        return "";
    }

    function openSpotlight(requestedMode) {
        root.resultsRetained = true;
        const target = normalizedMode(requestedMode || "apps") || "apps";
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            root.query = "";
        root.mode = target;
        root.selectedResultIndex = 0;

        if (root.windowPhase === "open" || root.windowPhase === "opening") {
            if (contentLoader.item)
                contentLoader.item.focusInput();
            return true;
        }

        root.visible = true;
        root.windowPhase = "opening";
        if (target === "wallpapers")
            wallpaperProvider.refresh();
        animateDrawer(0);
        Qt.callLater(() => {
            if (contentLoader.item)
                contentLoader.item.focusInput();
        });
        return true;
    }

    function openWebMode() {
        return openSpotlight("apps");
    }

    function requestClose() {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return false;
        root.windowPhase = "closing";
        animateDrawer(1);
        return true;
    }

    function toggleWindow() {
        if (root.windowPhase === "hidden" || root.windowPhase === "closing")
            return openSpotlight("apps");
        return requestClose();
    }

    function runCommand(name) {
        const entry = Commands.exact(name);
        if (!entry)
            return "INVALID_COMMAND";
        if (entry.kind === "mode") {
            openSpotlight(entry.value);
            return "OK";
        }
        if (entry.id === "clipboard.open") {
            if (ActionGateway.clipboardHost)
                ActionGateway.clipboardHost.open();
            return "OK";
        }
        if (entry.id === "theme.light" || entry.id === "theme.dark") {
            ThemeService.setThemeMode(entry.id === "theme.dark" ? "dark" : "light");
            return "OK";
        }
        if (entry.id === "settings.open") {
            ActionGateway.requestSettingsOpen();
            return "OK";
        }
        return "INVALID_COMMAND";
    }

    function activateAt(index) {
        if (index < 0 || index >= root.activeResults.length)
            return;
        const item = root.activeResults[index];
        if (!item)
            return;

        if (root.effectiveMode === "apps") {
            if (appProvider.execute(index))
                root.requestClose();
        } else if (root.effectiveMode === "wallpapers") {
            if (wallpaperProvider.execute(index))
                root.requestClose();
        } else if (root.effectiveMode === "files") {
            fileProvider.execute(index, false);
        } else if (root.effectiveMode === "commands") {
            const cmdId = String(item.id || "");
            const entry = Commands.byId(cmdId);
            if (!entry)
                return;
            if (entry.kind === "mode") {
                root.query = "";
                root.mode = normalizedMode(entry.value) || "apps";
            } else if (entry.id === "clipboard.open") {
                root.requestClose();
                if (ActionGateway.clipboardHost)
                    ActionGateway.clipboardHost.open();
            } else if (entry.id === "theme.light" || entry.id === "theme.dark") {
                ThemeService.setThemeMode(entry.id === "theme.dark" ? "dark" : "light");
                root.requestClose();
            } else if (entry.id === "settings.open") {
                root.requestClose();
                ActionGateway.requestSettingsOpen();
            } else if (entry.id === "location.open") {
                root.requestClose();
                ActionGateway.requestSettingsOpen("language-region.section.region-weather-location");
            } else if (entry.kind === "tool" && entry.value === "web") {
                SpotlightSearchService.openUrl(SpotlightSearchService.searchUrl(root.providerQuery || "", true));
                root.requestClose();
            }
        }
    }

    function animateDrawer(target) {
        root._animTarget = target;
        drawerAnim.stop();
        drawerAnim.from = root.offsetScale;
        drawerAnim.to = target;
        drawerAnim.restart();
    }

    NumberAnimation {
        id: drawerAnim
        target: root
        property: "offsetScale"
        duration: root._animTarget === 0
            ? Appearance.animation.expressiveDefaultSpatial.duration
            : Animations.durations.small
        easing.type: root._animTarget === 0
            ? Appearance.animation.expressiveDefaultSpatial.type
            : Appearance.animation.emphasizedAccel.type
        easing.bezierCurve: root._animTarget === 0
            ? Appearance.animation.expressiveDefaultSpatial.bezierCurve
            : Appearance.animation.emphasizedAccel.bezierCurve
        onFinished: {
            if (root._animTarget === 0) {
                root.offsetScale = 0;
                root.windowPhase = "open";
                if (contentLoader.item)
                    contentLoader.item.focusInput();
            } else {
                root.offsetScale = 1;
                root.windowPhase = "hidden";
                root.visible = false;
                root.query = "";
                root.mode = "apps";
                root.selectedResultIndex = 0;
                root.resultsRetained = false;
            }
        }
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: drawerBlurAnchor
        blurEnabled: root.showing && root.offsetScale <= 0.01 && PersonalizationConfig.spotlightBlurEnabled
    }

    // Click outside drawer to close
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: root.requestClose()
    }

    // Bottom-anchored drawer + concave left/right skirt wings
    Item {
        id: drawerWrapper
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -(height + 8) * root.offsetScale
        width: (contentLoader.item ? contentLoader.item.implicitWidth : 632) + root.skirtRadius * 2
        height: contentLoader.item ? contentLoader.item.implicitHeight : 94
        opacity: 1 - root.offsetScale

        Item {
            id: drawerBlurAnchor
            anchors.centerIn: drawerSurface
            width: drawerSurface.width
            height: drawerSurface.height
            readonly property real radius: root.skirtRadius
        }

        // Left concave skirt wing fusing into bottom edge
        EdgeSkirtCorner {
            anchors.right: drawerSurface.left
            anchors.bottom: drawerSurface.bottom
            implicitSize: root.skirtRadius
            corner: EdgeSkirtCorner.CornerEnum.BottomRight
            color: root.drawerFillColor
        }

        // Right concave skirt wing fusing into bottom edge
        EdgeSkirtCorner {
            anchors.left: drawerSurface.right
            anchors.bottom: drawerSurface.bottom
            implicitSize: root.skirtRadius
            corner: EdgeSkirtCorner.CornerEnum.BottomLeft
            color: root.drawerFillColor
        }

        Rectangle {
            id: drawerSurface
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: contentLoader.item ? contentLoader.item.implicitWidth : 632
            height: parent.height
            topLeftRadius: root.skirtRadius
            topRightRadius: root.skirtRadius
            bottomLeftRadius: 0
            bottomRightRadius: 0
            antialiasing: true
            color: root.drawerFillColor
            clip: true

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Loader {
                id: contentLoader
                anchors.fill: parent
                active: root.resultsRetained

                sourceComponent: EdgeContent {
                    mode: root.effectiveMode
                    query: root.query
                    results: root.activeResults
                    selectedIndex: root.selectedResultIndex
                    maxHeight: Math.max(240, root.height - NexusStyle.padding.extraLarge * 2)
                    maxWidth: Math.max(400, root.width - NexusStyle.padding.extraLarge * 2 - root.skirtRadius * 2)
                    loading: root.effectiveMode === "files" && fileProvider.searchState === "loading"
                    onQueryEdited: text => {
                        root.query = text;
                        root.selectedResultIndex = 0;
                    }
                    onSelectionMoved: delta => {
                        const count = root.activeResults.length;
                        if (count === 0)
                            return;
                        const current = root.selectedResultIndex < 0 ? 0 : root.selectedResultIndex;
                        root.selectedResultIndex = Math.max(0, Math.min(count - 1, current + delta));
                    }
                    onSelectionRequested: idx => root.selectedResultIndex = idx
                    onActivationRequested: idx => root.activateAt(idx)
                    onRevealRequested: idx => fileProvider.execute(idx, true)
                    onAccepted: root.activateAt(root.selectedResultIndex)
                    onModeSelected: targetMode => {
                        root.query = "";
                        root.mode = targetMode;
                        root.selectedResultIndex = 0;
                        if (targetMode === "wallpapers")
                            wallpaperProvider.refresh();
                    }
                    onModeCycleRequested: delta => {
                        const cycle = ["apps", "wallpapers", "files"];
                        const cur = Math.max(0, cycle.indexOf(root.effectiveMode));
                        const next = cycle[(cur + delta + cycle.length) % cycle.length];
                        root.query = "";
                        root.mode = next;
                        root.selectedResultIndex = 0;
                        if (next === "wallpapers")
                            wallpaperProvider.refresh();
                    }
                    onCloseRequested: root.requestClose()
                }
            }
        }
    }
}
