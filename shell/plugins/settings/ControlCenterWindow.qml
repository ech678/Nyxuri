pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import "nav"
import "pages"
import qs.ui.containers
import qs.ui.effects

// Translucent M3 Expressive adaptive List-Detail shell (Caelestia Nexus aesthetic
// + official M3 layout.md breakpoints):
// - Compact (< 600dp): single pane, 16dp margin, single tonal back arrow
// - Medium (600-839dp): single pane, 24dp margin, single tonal back arrow
// - Expanded (840-1199dp): two panes, 24dp margin, 280-360dp nav pane
// - Large+ (>= 1200dp): two panes, 24dp margin, 320-412dp nav pane
// Back navigation injects cleanly into NexusPageBase's single header (never a
// duplicate top app bar); page switches use parallel async incubation and
// non-bouncy Standard motion per M3 transitions.md.
FloatingWindow {
    id: root

    property bool _wasShown: false
    property int currentPage: 0
    property int _lastPage: 0
    property real _animOffset: 0
    property bool _switchingPage: false
    property bool compactShowDetail: false
    property real _detailProgress: 0
    property string pendingPageSection: ""

    readonly property bool isCompactBreakpoint: root.width < M3Tokens.dp(600)
    readonly property bool isSinglePane: root.width < M3Tokens.dp(840)
    readonly property real paneMargin: root.isCompactBreakpoint ? M3Tokens.padding.large : M3Tokens.padding.extraLarge
    // Continuous monotonic curve (840dp -> 280dp, 1200dp -> 336dp, >=1472dp -> 412dp).
    readonly property real navPaneWidth: Math.max(
        M3Tokens.dp(280),
        Math.min(M3Tokens.dp(412), Math.round(root.width * 0.28))
    )

    readonly property var pages: SpotlightCatalog.routes.filter(
        entry => entry.path.length === 1
            && (!entry.pluginId || (StateProjection.isEnabledUnit(entry.pluginId) && PluginRegistry.dependenciesReady(entry.pluginId)))
            && (entry.pluginCategory !== "compositor" || entry.pluginDomain === CompositorDriver.sessionCompositor)
    ).map(entry => Object.assign({}, entry, {
        title: SpotlightCatalog.title(entry.id),
        sourceTitle: entry.title,
        description: SpotlightCatalog.description(entry.id)
    }))

    readonly property var searchEntries: SpotlightCatalog.settings.filter(
        entry => (!entry.pluginId || (StateProjection.isEnabledUnit(entry.pluginId) && PluginRegistry.dependenciesReady(entry.pluginId)))
            && (entry.pluginCategory !== "compositor" || entry.pluginDomain === CompositorDriver.sessionCompositor)
    )

    readonly property string currentRouteId: pages && pages[currentPage] ? pages[currentPage].id : ""
    readonly property var currentPageItem: pageLoader.item
    readonly property var hostBanners: {
        const list = [];
        if (SettingsSearch.searchError !== "")
            list.push({ tone: "error", message: SettingsSearch.searchError, tooltip: "" });
        if (ConfigService.degraded)
            list.push({ tone: "error", message: I18n.tr("The configuration file could not be read; settings are running on defaults and changes are not being saved"), tooltip: ConfigService.lastError });
        else if (ConfigService.diagnostics.length > 0) {
            const first = ConfigService.diagnostics[0];
            list.push({ tone: "warning", message: (first.source ? first.source + ": " : "") + first.path + " — " + first.message, tooltip: "" });
        }
        if (ConfigService.writeFailed)
            list.push({ tone: "error", message: I18n.tr("The configuration file could not be written; changes will be lost on restart"), tooltip: ConfigService.writeError });
        if (NotificationService.historyDegraded)
            list.push({ tone: "error", message: I18n.tr("Notification history could not be read; it will be replaced on the next save"), tooltip: "" });
        if (NotificationService.historySaveFailed)
            list.push({ tone: "error", message: I18n.tr("Notification history could not be written; it will be lost on restart"), tooltip: "" });
        const tripped = ShellStartupService.trippedUnitList();
        if (tripped.length > 0)
            list.push({ tone: "error", message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(tripped.map(entry => entry.unit + " (" + entry.reason + ")").join(", ")), tooltip: "" });
        const failed = PluginRegistry.failedPlugins || [];
        if (failed.length > 0)
            list.push({ tone: "warning", message: I18n.tr("Plugin manifest rejected: %1").arg(failed.map(entry => entry.id).join(", ")), tooltip: "" });
        return list;
    }
    // A loaded page that renders its own NexusPageBase title owns the header;
    // the interim route-title shim hides.
    readonly property bool pageRendersTitle: pageLoader.item && pageLoader.item.rendersPageTitle === true

    onPagesChanged: {
        if (pages && pages.length > 0 && currentPage >= pages.length) {
            currentPage = Math.max(0, pages.length - 1);
        }
    }

    function _setCompactDetail(show, animate) {
        const target = show ? 1 : 0;
        root.compactShowDetail = show;
        paneSlideAnim.stop();
        if (!root.isSinglePane || !animate || !root._wasShown || !M3Motion.enabled) {
            root._detailProgress = target;
            return;
        }
        paneSlideAnim.from = root._detailProgress;
        paneSlideAnim.to = target;
        paneSlideAnim.restart();
    }

    onIsSinglePaneChanged: {
        // Snap cleanly across the 840dp breakpoint: never animate resize drags.
        if (root.isSinglePane)
            root._setCompactDetail(true, false);
        else
            root._setCompactDetail(false, false);
    }

    property int searchRequestSerial: -1
    property var searchLeaf: null
    readonly property var searchPageAnchor: pageSearchAnchor

    function prepareSearchTarget(entry, serial) {
        if (!entry || !entry.path || entry.path.length === 0)
            return;
        searchRequestSerial = serial;
        root.openPage(entry.path[0]);
        if (root.isSinglePane)
            root._setCompactDetail(true, true);
        root.advanceSearchTarget(entry, serial);
    }

    function advanceSearchTarget(entry, serial) {
        if (searchRequestSerial !== serial)
            return "cancelled";
        if (!entry || !entry.path || !pages || !pages[currentPage] || pages[currentPage].id !== entry.path[0])
            return "cancelled";
        if (!pageLoader.ready || !pageLoader.item)
            return "loading";
        const page = pageLoader.item;
        const state = typeof page.openSearchPath === "function" ? page.openSearchPath(entry.path.slice(1), serial) : "ready";
        searchLeaf = page.searchLeaf || page;
        return state;
    }

    function handleSearchActivation(entry) {
        if (!entry)
            return;
        if (entry.anchor) {
            SettingsSearch.cancelSearch();
            SettingsSearch.searchError = "";
            SettingsSearch.beginSearch(entry);
            root.prepareSearchTarget(entry, SettingsSearch.searchSerial);
            SettingsSearch.retrySearch();
        } else {
            root.openPage(entry.id);
        }
        if (root.isSinglePane)
            root._setCompactDetail(true, true);
    }

    function goBack() {
        if (pageLoader.item && typeof pageLoader.item.handleBack === "function" && pageLoader.item.handleBack())
            return true;
        if (root.isSinglePane && root.compactShowDetail) {
            root._setCompactDetail(false, true);
            return true;
        }
        return false;
    }

    SettingsSearchAnchor {
        id: pageSearchAnchor
        registerAnchor: false
        anchorId: "page"
        target: root.searchLeaf
        wholePage: true
    }

    signal popoutClosed

    function updatePageSource() {
        const page = root.pages[root.currentPage];
        pageLoader.route = page ? String(page.id || "") : "";
        pageLoader.owner = page ? String(page.pluginId || "") : "";
        const target = root.pageSource(root.currentPage);
        if (pageLoader.source.toString() !== target.toString())
            pageLoader.source = target;
    }

    function showWindow() {
        fadeOutAnim.stop();
        switchAnim.stop();
        paneSlideAnim.stop();
        root._switchingPage = false;
        pageLoader.holdPresentation = false;
        pageContainer.opacity = 1;
        pageSlideTranslate.y = 0;
        root._detailProgress = root.isSinglePane && root.compactShowDetail ? 1 : 0;
        root.updatePageSource();
        root._wasShown = true;
        root.visible = true;
    }

    function hideWindow() {
        if (root.visible) {
            fadeOutAnim.stop();
            switchAnim.stop();
            root._switchingPage = false;
            pageLoader.holdPresentation = false;
            root.closeChildWindows();
            root.visible = false;
        }
    }

    function _maybeStartFadeIn() {
        if (!root._switchingPage || fadeOutAnim.running || !pageLoader.ready)
            return;
        root._switchingPage = false;
        pageSlideTranslate.y = root._animOffset;
        switchAnim.restart();
    }

    function toggleWindow() {
        if (root.visible)
            root.hideWindow();
        else
            root.showWindow();
    }

    function pageSource(index) {
        if (index < 0 || index >= pages.length)
            return Qt.resolvedUrl("pages/ThemePage.qml");

        if (pages[index].sourceUrl !== undefined)
            return pages[index].sourceUrl;

        return Qt.resolvedUrl("SchemaSettingsPage.qml");
    }

    function knowsPage(pageId) {
        if (!pageId)
            return false;
        for (let index = 0; index < pages.length; ++index) {
            const p = pages[index];
            if (p.id === pageId || (p.aliases && p.aliases.includes(pageId)))
                return true;
        }
        const targetRoute = SpotlightCatalog.route(pageId) || SpotlightCatalog.setting(pageId);
        if (!targetRoute || !targetRoute.path || targetRoute.path.length === 0)
            return pageId === "general";
        const topId = targetRoute.path[0];
        for (let index = 0; index < pages.length; ++index) {
            if (pages[index].id === topId)
                return true;
        }
        return false;
    }

    function openPage(pageId) {
        if (!pageId)
            return false;

        for (let index = 0; index < pages.length; ++index) {
            const p = pages[index];
            if (p.id === pageId || (p.aliases && p.aliases.includes(pageId))) {
                currentPage = index;
                return true;
            }
        }

        const targetRoute = SpotlightCatalog.route(pageId) || SpotlightCatalog.setting(pageId);
        if (targetRoute && targetRoute.path && targetRoute.path.length > 0) {
            const topId = targetRoute.path[0];
            for (let index = 0; index < pages.length; ++index) {
                if (pages[index].id === topId) {
                    currentPage = index;
                    if (!targetRoute.anchor && targetRoute.path.length > 1 && typeof targetRoute.path[1] === "string") {
                        root.pendingPageSection = targetRoute.path[1];
                        root.applyPendingPageSection();
                    }
                    return true;
                }
            }
        }

        if (pageId === "general") {
            const target = pages.findIndex(p => p.id === "bar");
            if (target >= 0) {
                currentPage = target;
                return true;
            }
        }
        return false;
    }

    function openPageSection(pageId, section) {
        root.pendingPageSection = section;
        if (!root.openPage(pageId)) {
            root.pendingPageSection = "";
            return false;
        }
        root.applyPendingPageSection();
        return true;
    }

    function applyPendingPageSection() {
        if (!root.pendingPageSection || !pageLoader.item)
            return;

        if (typeof pageLoader.item.openSection === "function") {
            const section = root.pendingPageSection;
            root.pendingPageSection = "";
            pageLoader.item.openSection(section);
        }
    }

    function closeChildWindows() {
        const page = pageLoader.item;
        if (page && typeof page.closeChildWindows === "function")
            page.closeChildWindows();
    }

    function flushPageCache() {
        root.closeChildWindows();
        pageLoader.flushCache();
    }

    visible: false
    // Focused by name through ToplevelManager — SettingsBackend.focusWindow()
    // matches this exact title; keep it stable.
    title: "nyxuri-settings"
    // Floor kept inside implicit-size math: Quickshell 0.3.2 collapses the
    // window to its floor when explicit min-size properties are assigned.
    implicitHeight: Math.max(M3Tokens.dp(500), Math.round((root.screen ? root.screen.height : 900) * 0.7))
    implicitWidth: Math.max(M3Tokens.dp(800), Math.round(root.implicitHeight * (16 / 9)))
    color: "transparent"

    onVisibleChanged: {
        if (!root.visible && root._wasShown) {
            SettingsSearch.cancelSearch();
            root.closeChildWindows();
            root._setCompactDetail(false, false);
            root._wasShown = false;
            root.popoutClosed();
        }
    }

    onCurrentPageChanged: {
        if (SettingsSearch.searchTarget && !SettingsSearch.applyingSearch && searchRequestSerial === SettingsSearch.searchSerial)
            SettingsSearch.cancelSearch();
        root.closeChildWindows();
        SettingsSearch.retrySearch();
        if (root.visible && root._wasShown) {
            fadeOutAnim.stop();
            switchAnim.stop();
            // M3 transitions.md: subtle non-bouncy directional settle. LRU hits
            // swap immediately; uncached pages incubate in parallel with fade-out.
            const target = root.pageSource(root.currentPage);
            root._animOffset = M3Tokens.spacing.large * (root.currentPage > root._lastPage ? 1 : -1);
            root._switchingPage = true;
            if (pageLoader.isCached(target)) {
                pageLoader.holdPresentation = false;
                root.updatePageSource();
                pageContainer.opacity = 0.65;
                root._maybeStartFadeIn();
            } else {
                pageLoader.holdPresentation = true;
                root.updatePageSource();
                fadeOutAnim.restart();
            }
        } else {
            root.updatePageSource();
        }
        root._lastPage = root.currentPage;
    }

    Component.onDestruction: root.closeChildWindows()

    Rectangle {
        id: outerBackground

        anchors.fill: parent
        color: BlurService.backgroundColor(M3Tokens.color.m3surface)
    }

    CompositorBlurRegion {
        targetWindow: root
        backgroundItem: outerBackground
    }

    FocusScope {
        id: focusBoundary

        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                if (root.isSinglePane)
                    root._setCompactDetail(false, true);
                navPane.focusSearch();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Left && (event.modifiers & Qt.AltModifier)) {
                event.accepted = root.goBack();
                return;
            }
            if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
                if (navPane.searchActive) {
                    navPane.clearSearch();
                    event.accepted = true;
                    return;
                }
                if (root.goBack()) {
                    event.accepted = true;
                    return;
                }
            }
        }

        function releaseInputFocus(position) {
            const input = focusBoundary.Window.activeFocusItem;
            if (!(input instanceof TextInput) && !(input instanceof TextEdit))
                return;
            if (input.contains(input.mapFromItem(focusBoundary, position)))
                return;
            input.focus = false;
            focusBoundary.forceActiveFocus(Qt.MouseFocusReason);
        }

        MouseArea {
            anchors.fill: parent
            z: 1000
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                focusBoundary.releaseInputFocus(Qt.point(mouse.x, mouse.y));
                mouse.accepted = false;
            }
            onWheel: wheel => wheel.accepted = false
        }

        // Left nav zone: full height on m3surfaceContainerLow; edge-locked single-pane slide.
        Rectangle {
            id: navZone

            x: root.isSinglePane ? (-root._detailProgress * focusBoundary.width) : 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.isSinglePane ? focusBoundary.width : (root.navPaneWidth + M3Tokens.padding.large * 2)
            opacity: root.isSinglePane ? (1 - root._detailProgress) : 1
            visible: !root.isSinglePane || root._detailProgress < 0.999
            color: M3Tokens.color.m3surfaceContainerLow

            Item {
                anchors.fill: parent
                z: 0

                DragHandler {
                    target: null
                    acceptedButtons: Qt.LeftButton
                    onActiveChanged: {
                        if (active)
                            WindowCompat.startSystemMove(root);
                    }
                }
            }

            NexusNavPane {
                id: navPane

                z: 1
                anchors.fill: parent
                anchors.margins: root.isSinglePane ? root.paneMargin : M3Tokens.padding.large
                currentIndex: root.currentPage
                showActiveIndicator: !root.isSinglePane
                routes: root.pages
                searchEntries: root.searchEntries
                onRouteActivated: index => {
                    root.currentPage = index;
                    if (root.isSinglePane)
                        root._setCompactDetail(true, true);
                }
                onRoutePrewarmRequested: index => pageLoader.prewarm(root.pageSource(index))
                onSearchEntryActivated: entry => root.handleSearchActivation(entry)
            }
        }

        // Right transparent detail canvas: edge-locked with navZone (navZone.x + navZone.width === detailPane.x).
        Item {
            id: detailPane

            x: root.isSinglePane ? ((1 - root._detailProgress) * focusBoundary.width) : navZone.width
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.isSinglePane ? focusBoundary.width : Math.max(0, focusBoundary.width - navZone.width)
            opacity: root.isSinglePane ? root._detailProgress : 1
            visible: !root.isSinglePane || root._detailProgress > 0.001

            Item {
                anchors.fill: parent
                anchors.margins: root.paneMargin

                // Invisible top drag band behind page content (leaves back buttons clickable).
                Item {
                    z: 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: M3Tokens.dp(44)

                    DragHandler {
                        target: null
                        acceptedButtons: Qt.LeftButton
                        onActiveChanged: {
                            if (active)
                                WindowCompat.startSystemMove(root);
                        }
                    }
                }

                ColumnLayout {
                    z: 200
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: M3Tokens.spacing.medium
                    spacing: M3Tokens.spacing.small
                    visible: root.hostBanners.length > 0

                    Repeater {
                        model: root.hostBanners

                        delegate: InlineStatusBanner {
                            id: hostBanner
                            required property var modelData

                            Layout.fillWidth: true
                            tone: hostBanner.modelData.tone
                            message: hostBanner.modelData.message

                            Loader {
                                anchors.fill: parent
                                active: hostBanner.modelData.tooltip !== ""
                                sourceComponent: Item {
                                    anchors.fill: parent
                                    HoverHandler {
                                        id: bannerHover
                                    }
                                    PopupToolTip {
                                        extraVisibleCondition: bannerHover.hovered
                                        text: hostBanner.modelData.tooltip
                                    }
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: M3Tokens.spacing.large

                    // Interim route-title shim for any legacy page without NexusPageBase.
                    Item {
                        Layout.fillWidth: true
                        visible: !root.pageRendersTitle
                        implicitHeight: root.pageRendersTitle ? 0 : routeTitle.implicitHeight

                        DragHandler {
                            target: null
                            acceptedButtons: Qt.LeftButton
                            onActiveChanged: {
                                if (active)
                                    WindowCompat.startSystemMove(root);
                            }
                        }

                        StyledText {
                            id: routeTitle

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.pages && root.pages[root.currentPage] ? root.pages[root.currentPage].title : ""
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
                            font.weight: M3Tokens.type.emphasized.titleLarge.weight
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Item {
                            id: pageContainer

                            anchors.fill: parent
                            transform: Translate {
                                id: pageSlideTranslate
                                y: 0
                            }

                            SettingsPageHost {
                                id: pageLoader

                                anchors.fill: parent
                                animationsEnabled: false
                                asynchronous: true

                                property var parentModal: root

                                presentationActive: root.visible
                                onLoaded: {
                                    if (item && "parentModal" in item)
                                        item.parentModal = parentModal;

                                    const page = item;
                                    if (page && "presentationActive" in page)
                                        page.presentationActive = Qt.binding(function () {
                                            return root.visible && pageLoader.item === page;
                                        });
                                    if (page && "showCompactBack" in page)
                                        page.showCompactBack = Qt.binding(function () {
                                            return root.isSinglePane && root.compactShowDetail;
                                        });

                                    root.applyPendingPageSection();
                                    SettingsSearch.retrySearch();
                                    root._maybeStartFadeIn();
                                }
                            }

                            Connections {
                                function onNavigateRequested(pageId) {
                                    root.openPage(pageId);
                                }

                                function onCompactBackRequested() {
                                    if (root.isSinglePane)
                                        root._setCompactDetail(false, true);
                                }

                                target: pageLoader.item
                                ignoreUnknownSignals: true
                            }
                        }
                    }
                }
            }
        }
    }

    M3.EffectsAnim {
        id: paneSlideAnim
        speed: M3Motion.fast
        target: root
        property: "_detailProgress"
    }

    M3.EffectsAnim {
        id: fadeOutAnim
        speed: M3Motion.fast
        target: pageContainer
        property: "opacity"
        to: 0
        onFinished: {
            pageLoader.holdPresentation = false;
            root.updatePageSource();
            root._maybeStartFadeIn();
        }
    }

    ParallelAnimation {
        id: switchAnim

        M3.EffectsAnim {
            speed: M3Motion.fast
            target: pageContainer
            property: "opacity"
            to: 1
        }

        M3.SpatialAnim {
            schemeOverride: "standard"
            speed: M3Motion.fast
            target: pageSlideTranslate
            property: "y"
            to: 0
        }
    }
}
