import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.legacy

StyledFlickable {
    id: root

    property bool motionEnabled: true
    property bool refreshEnabled: false
    property bool refreshing: false
    property real refreshThreshold: 64
    property bool refreshTriggered: false
    property real manualPullDistance: 0
    property bool manualDragging: false
    readonly property bool gestureDragging: dragging || manualDragging
    readonly property real pullDistance: motionEnabled ? Math.max(0, -verticalOvershoot, manualPullDistance) : 0
    // Track the pointer directly through a resistance curve. Restarting a
    // NumberAnimation for every input sample can prevent it from advancing.
    // After release, ignore Flickable's own overshoot rebound and settle once.
    property real pullOffset: 0
    readonly property real sectionExpansion: pullOffset * 0.12
    readonly property real detailExpansion: pullOffset * 0.045
    property real refreshHeaderHeight: 0
    readonly property real refreshHeaderTarget: motionEnabled && (refreshEnabled || refreshing) ? 80 * indicatorProgress : 0
    readonly property real contentTopInset: refreshHeaderHeight + pullOffset * 0.25
    property real maskCornerRadius: 0
    property bool maskTopCorners: true
    property bool maskBottomCorners: true

    layer.enabled: root.maskCornerRadius > 0 && (root.maskTopCorners || root.maskBottomCorners)
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            color: "white"
            antialiasing: true
            topLeftRadius: root.maskTopCorners ? root.maskCornerRadius : 0
            topRightRadius: root.maskTopCorners ? root.maskCornerRadius : 0
            bottomLeftRadius: root.maskBottomCorners ? root.maskCornerRadius : 0
            bottomRightRadius: root.maskBottomCorners ? root.maskCornerRadius : 0
        }
    }

    function gapFor(order, strength = 1) {
        return sectionExpansion * strength * (1 + Math.min(12, Math.max(0, order)) * 0.16);
    }

    M3.SpatialAnim {
        id: pullReturn
        speed: M3Motion.fast
        target: root
        property: "pullOffset"
        to: 0
    }
    M3.SpatialAnim {
        id: headerReturn
        speed: M3Motion.normal
        target: root
        property: "refreshHeaderHeight"
    }
    onRefreshHeaderTargetChanged: {
        headerReturn.stop();
        if (gestureDragging) {
            refreshHeaderHeight = refreshHeaderTarget;
        } else {
            headerReturn.to = refreshHeaderTarget;
            headerReturn.start();
        }
    }
    readonly property real indicatorProgress: refreshing ? 1 : gestureDragging ? Math.min(1, pullDistance / refreshThreshold) : 0
    signal refreshRequested

    flickableDirection: Flickable.VerticalFlick
    boundsMovement: motionEnabled ? Flickable.StopAtBounds : Flickable.FollowBoundsBehavior

    // The gesture owns one request, even if a fast response arrives while the
    // pointer is still down. Wheel scrolling never requests a refresh.
    onGestureDraggingChanged: {
        if (gestureDragging) {
            refreshTriggered = false;
            pullReturn.stop();
            pullOffset = 104 * (1 - Math.exp(-pullDistance / 104));
        } else {
            pullReturn.restart();
        }
    }
    onPullDistanceChanged: {
        if (gestureDragging)
            pullOffset = 104 * (1 - Math.exp(-pullDistance / 104));
        if (gestureDragging && refreshEnabled && !refreshing && !refreshTriggered && pullDistance >= refreshThreshold) {
            refreshTriggered = true;
            refreshRequested();
        }
    }

    // This header lives in the scroll content. Consumers include contentTopInset
    // in both their content position and height, so it never covers a card.
    Item {
        width: root.width
        height: root.refreshHeaderHeight
        clip: true
        visible: height > 0

        MaterialLoadingIndicator {
            anchors.centerIn: parent
            scale: Math.min(1, parent.height / implicitHeight)
            opacity: scale
            running: root.refreshing && visible
            animationProgress: root.refreshing ? 0 : root.indicatorProgress * 0.25
            accessibleName: I18n.tr("Refreshing")
        }
    }
}
