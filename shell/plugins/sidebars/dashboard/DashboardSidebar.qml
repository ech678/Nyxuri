import QtQuick
import "../../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../common"
import "./notifications"
import "./infotools"

Item {
    id: root

    signal presentationClosed

    property var panelScreen: null
    property bool presentationAllowed: true
    property var weatherSourceOverride: null
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded

    readonly property bool requestedOpen: WidgetState.dashboardSidebarOpen
    readonly property bool onLeft: PersonalizationConfig.dashboardSidebarSide === "left"
    readonly property string activeView: WidgetState.dashboardSidebarView
    readonly property bool isInfoView: activeView !== "weather"

    // ScreenBarLayout avoidance insets
    readonly property real railInset: ScreenBarLayout.reservation(panelScreen, root.onLeft ? "left" : "right")
    readonly property real topInset: ScreenBarLayout.reservation(panelScreen, "top")
    readonly property real bottomInset: ScreenBarLayout.reservation(panelScreen, "bottom")
    readonly property real outerMargin: Metrics.popupMargin
    readonly property real topClearance: outerMargin + topInset
    readonly property real bottomClearance: outerMargin + bottomInset
    readonly property real leftClearance: outerMargin + (root.onLeft ? railInset : 0)
    readonly property real rightClearance: outerMargin + (root.onLeft ? 0 : railInset)

    readonly property real layoutHeight: height > 0 ? height : (panelScreen ? panelScreen.height : 0)
    readonly property real uiScale: layoutHeight > 0 ? Math.max(0.75, Math.min(1.0, layoutHeight / 1300)) : 1.0
    readonly property real configuredBaseWidth: PersonalizationConfig.sidebarWidth === 420 ? Metrics.sidebarWidthComfortable : PersonalizationConfig.sidebarWidth
    readonly property real sidebarWidth: Math.round(Math.min(configuredBaseWidth, Math.max(0, width - leftClearance - rightClearance)))
    readonly property real cardGap: Math.round(NexusStyle.spacing.medium * uiScale)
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

    // Independent floating card geometry: primarySurface -> notificationSurface -> drawerSurface
    readonly property real cardPad: Math.round(NexusStyle.padding.large * uiScale)
    readonly property real targetDrawerHeight: isInfoView ? Math.ceil((infoDrawer.implicitHeight > 0 ? infoDrawer.implicitHeight : 64) * uiScale + cardPad * 2) : 0
    readonly property bool notificationsCollapsed: NotificationService.list.length === 0 && PersonalizationConfig.collapseEmptyNotifications
    readonly property real minNotificationHeight: isInfoView ? (notificationsCollapsed ? Math.ceil(notificationList.implicitHeight * uiScale + cardPad * 2) : Math.ceil(160 * uiScale)) : 0
    readonly property real primaryNaturalHeight: Math.ceil((sidebarContentLoader.item ? sidebarContentLoader.item.desiredPrimaryHeight : (isInfoView ? 300 : 620)) * uiScale + cardPad * 2)
    readonly property real maxPrimaryHeight: isInfoView ? Math.max(0, availableTotalHeight - targetDrawerHeight - minNotificationHeight - cardGap * 2) : availableTotalHeight
    readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, maxPrimaryHeight))
    readonly property real drawerTopY: Math.round(Math.max(root.topClearance, root.height - root.bottomClearance - targetDrawerHeight))
    readonly property real notificationTopY: Math.round(root.topClearance + targetPrimaryHeight + cardGap)
    readonly property real maxNotificationHeight: isInfoView ? Math.max(0, drawerTopY - cardGap - notificationTopY) : 0
    readonly property real naturalNotificationHeight: Math.ceil(notificationList.desiredContentHeight * uiScale + cardPad * 2)
    readonly property real targetNotificationHeight: isInfoView ? Math.round(Math.min(maxNotificationHeight, Math.max(Math.min(minNotificationHeight, maxNotificationHeight), naturalNotificationHeight))) : 0

    property real primaryHeight: targetPrimaryHeight
    property real notificationHeight: targetNotificationHeight
    property real drawerHeight: targetDrawerHeight

    Behavior on primaryHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.standardDecel
        }
    }

    Behavior on notificationHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.standardDecel
        }
    }

    Behavior on drawerHeight {
        enabled: root.panelPresented && root.revealProgress >= 0.99
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.standardDecel
        }
    }

    readonly property alias blurBackgroundItem: primarySurface.surfaceItem
    readonly property var blurBackgroundItems: [primarySurface.surfaceItem, notificationSurface.surfaceItem, drawerSurface.surfaceItem]

    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    property real revealProgress: 0
    readonly property bool contentReady: sidebarContentLoader.status === Loader.Ready && sidebarContentLoader.item !== null && sidebarContentLoader.item.readyForPresentation
    readonly property bool contentOperational: panelPresented
    readonly property int instantiatedViewCount: sidebarContentLoader.item ? sidebarContentLoader.item.instantiatedViewCount : 0
    readonly property var weatherView: sidebarContentLoader.item ? sidebarContentLoader.item.weatherView : null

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

    function containsPoint(hostX, hostY) {
        if (!root.panelPresented)
            return false;
        return primarySurface.containsPoint(root, hostX, hostY) || notificationSurface.containsPoint(root, hostX, hostY) || drawerSurface.containsPoint(root, hostX, hostY);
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

    // 1. Detached Primary card (Tabs + ProfileHeaderCard / WeatherView)
    FloatingCardSurface {
        id: primarySurface

        active: root.panelPresented
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.topClearance
        width: root.sidebarWidth
        height: root.primaryHeight

        Loader {
            id: sidebarContentLoader

            anchors.fill: parent
            anchors.margins: NexusStyle.padding.large
            active: root.contentRetained
            asynchronous: true
            sourceComponent: dashboardSidebarContentComponent
        }
    }

    // 2. Detached Notifications card
    FloatingCardSurface {
        id: notificationSurface

        active: root.panelPresented && root.isInfoView && root.notificationHeight > 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.notificationTopY
        width: root.sidebarWidth
        height: root.notificationHeight

        NotificationList {
            id: notificationList

            anchors.fill: parent
            anchors.margins: NexusStyle.padding.large
            collapsed: root.notificationsCollapsed
        }
    }

    // 3. Detached Info Tool Drawer card
    FloatingCardSurface {
        id: drawerSurface

        active: root.panelPresented && root.isInfoView && root.drawerHeight > 0
        onLeft: root.onLeft
        slideFromBelow: root.bottomInset > 0
        revealProgress: root.revealProgress
        uiScale: root.uiScale
        x: root.cardX
        y: root.drawerTopY
        width: root.sidebarWidth
        height: root.drawerHeight

        InfoToolDrawer {
            id: infoDrawer

            anchors.fill: parent
            anchors.margins: NexusStyle.padding.large
            active: root.contentOperational && root.isInfoView
        }
    }

    // Keep file selection alive when the sidebar content is unloaded.
    FilePickerWindow {
        id: profileImagePicker

        property bool forAvatar: true

        dialogTitle: forAvatar ? I18n.tr("Choose avatar", "AccountPage") : I18n.tr("Choose banner image", "AccountProfileHeader")
        description: forAvatar ? I18n.tr("Choose an image for your user avatar", "FilePickerWindow") : ""
        selectionPrompt: forAvatar ? I18n.tr("Choose an image", "FilePickerWindow") : dialogTitle
        windowIconName: forAvatar ? "add_photo_alternate" : "wallpaper"

        function chooseImage(avatar) {
            forAvatar = avatar;
            targetScreen = root.panelScreen;
            WidgetState.closeAllPopups();
            const banner = PersonalizationConfig.bannerSource || (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "");
            const parentFolder = banner.substring(0, banner.lastIndexOf("/"));
            openAt(avatar ? picturesDir : (WallpaperSource.isImage(banner) ? parentFolder : PersonalizationConfig.wallpaperFolder));
        }

        onAccepted: (path, isDirectory) => {
            if (isDirectory)
                return;
            if (forAvatar)
                AvatarService.setAvatar(path);
            else
                PersonalizationConfig.setBannerSource(path);
        }
    }

    Loader {
        id: bannerColorPickerLoader
        active: StateProjection.isEnabled("wallpaper")
        source: Qt.resolvedUrl("../../wallpaper/WallpaperColorPicker.qml")
        onLoaded: {
            if (item)
                item.requiresParentWindow = false;
        }
    }

    Component {
        id: dashboardSidebarContentComponent

        DashboardSidebarContent {
            anchors.fill: parent
            screenName: root.panelScreen ? root.panelScreen.name : ""
            onImageSelectionRequested: forAvatar => profileImagePicker.chooseImage(forAvatar)
            onBannerColorRequested: {
                WidgetState.closeAllPopups();
                if (bannerColorPickerLoader.item)
                    bannerColorPickerLoader.item.showFor("banner", "");
            }
            weatherSourceOverride: root.weatherSourceOverride
            foreground: root.contentOperational
            presentationActive: root.contentOperational
        }
    }
}
