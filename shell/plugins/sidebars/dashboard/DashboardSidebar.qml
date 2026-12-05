import QtQuick
import "../../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "./notifications"
import "./infotools"

Item {
    id: root

    signal presentationClosed

    property var panelScreen: null
    readonly property bool onLeft: PersonalizationConfig.dashboardSidebarSide === "left"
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
    readonly property real uiScale: height > 0 ? Math.max(0.75, Math.min(1.0, height / 1300)) : 1.0
    readonly property real cardGap: Math.round(Metrics.spacingM * uiScale)
    property real sidebarWidth: Math.round(Math.min(Metrics.sidebarWidthComfortable * uiScale,
                                                    Math.max(0, width - leftClearance - rightClearance)))
    readonly property real availableTotalHeight: Math.max(0, height - topClearance - bottomClearance)
    readonly property bool isInfoView: activeView !== "weather"

    readonly property real drawerPad: Math.round(12 * uiScale)
    readonly property real targetDrawerHeight: Math.round((infoDrawer.implicitHeight > 0 ? infoDrawer.implicitHeight : 64) * uiScale + drawerPad * 2)
    readonly property real minNotificationHeight: Math.round(160 * uiScale)
    readonly property real primaryNaturalHeight: Math.round((sidebarContentLoader.item
                                                             ? sidebarContentLoader.item.desiredPrimaryHeight
                                                             : (isInfoView ? 300 : 620)) * uiScale)
    readonly property real maxPrimaryHeight: Math.max(
                                                 0,
                                                 availableTotalHeight - targetDrawerHeight - minNotificationHeight - cardGap * 2)
    readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, maxPrimaryHeight))
    readonly property real drawerTopY: Math.round(Math.max(root.topClearance,
                                                           root.height - root.bottomClearance - targetDrawerHeight))
    readonly property real notificationTopY: Math.round(root.topClearance + targetPrimaryHeight + cardGap)
    readonly property real maxNotificationHeight: Math.max(0, drawerTopY - cardGap - notificationTopY)
    readonly property real notifPad: Math.round(12 * uiScale)
    readonly property real naturalNotificationHeight: Math.round(notificationList.desiredContentHeight * uiScale + notifPad * 2)
    readonly property real targetNotificationHeight: Math.round(
                                                         Math.min(maxNotificationHeight,
                                                                  Math.max(Math.min(minNotificationHeight, maxNotificationHeight),
                                                                           naturalNotificationHeight)))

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

    readonly property alias blurBackgroundItem: primarySurface
    readonly property var blurBackgroundItems: [primarySurface, notificationSurface, drawerSurface]
    readonly property bool requestedOpen: WidgetState.dashboardSidebarOpen
    property bool presentationAllowed: true
    property bool panelPresented: false
    property bool contentRetained: false
    property bool presentationOpen: false
    property real revealProgress: 0
    property bool keepLoaded: PersonalizationConfig.keepSidebarsLoaded
    property var weatherSourceOverride: null
    readonly property bool contentReady: sidebarContentLoader.status === Loader.Ready
                                         && sidebarContentLoader.item !== null
                                         && sidebarContentLoader.item.readyForPresentation
    // A presented surface is only created after contentReady. It remains
    // operational until the closing reveal has fully covered its contents.
    readonly property bool contentOperational: panelPresented
    readonly property string activeView: WidgetState.dashboardSidebarView
    readonly property int instantiatedViewCount: sidebarContentLoader.item
                                                 ? sidebarContentLoader.item.instantiatedViewCount : 0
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

    onKeepLoadedChanged: {
        if (!root.keepLoaded && !requestedOpen && !root.panelPresented) {
            root.contentRetained = false;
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
                || itemContainsHostPoint(notificationSurface, hostX, hostY)
                || itemContainsHostPoint(drawerSurface, hostX, hostY);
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
    readonly property real animTranslateY: (1 - animOpacity) * (root.barPosition === "bottom" ? 10 : -10)

    // 1. User / Tab switcher card (顶部独立圆角矩形)
    StyledRectangularShadow {
        target: primarySurface
        visible: primarySurface.visible
        opacity: primarySurface.opacity
    }

    Rectangle {
        id: primarySurface

        visible: root.panelPresented
        x: root.cardX
        y: root.topClearance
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
            id: sidebarContentLoader

            width: parent.width / root.uiScale
            height: parent.height / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
            active: root.contentRetained
            asynchronous: true
            sourceComponent: dashboardSidebarContentComponent
        }
    }

    // 2. Notification card (逻辑同二级目录：按内容自适应，超出边界滚动)
    StyledRectangularShadow {
        target: notificationSurface
        visible: notificationSurface.visible
        opacity: notificationSurface.opacity
    }

    Rectangle {
        id: notificationSurface

        visible: root.panelPresented && root.notificationHeight > 1
        x: root.cardX
        y: root.notificationTopY
        width: root.sidebarWidth
        height: root.notificationHeight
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

        NotificationList {
            id: notificationList

            x: root.notifPad
            y: root.notifPad
            width: Math.max(0, parent.width - root.notifPad * 2) / root.uiScale
            height: Math.max(0, parent.height - root.notifPad * 2) / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
        }
    }

    // 3. Todo / Tools drawer card (逻辑同播放器：固定放在屏幕最下方)
    StyledRectangularShadow {
        target: drawerSurface
        visible: drawerSurface.visible
        opacity: drawerSurface.opacity
    }

    Rectangle {
        id: drawerSurface

        visible: root.panelPresented && root.drawerHeight > 1
        x: root.cardX
        y: root.drawerTopY
        width: root.sidebarWidth
        height: root.drawerHeight
        radius: Appearance.rounding.extraLarge
        color: root.surfaceColor
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        clip: true
        opacity: root.animOpacity
        scale: root.animScale
        transform: Translate {
            y: (1 - root.animOpacity) * 10
        }
        transformOrigin: root.onLeft ? Item.BottomLeft : Item.BottomRight

        InfoToolDrawer {
            id: infoDrawer

            x: root.drawerPad
            y: root.drawerPad
            width: Math.max(0, parent.width - root.drawerPad * 2) / root.uiScale
            height: Math.max(0, parent.height - root.drawerPad * 2) / root.uiScale
            scale: root.uiScale
            transformOrigin: Item.TopLeft
            active: root.contentOperational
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
