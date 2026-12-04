import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Scope {
    id: root

    property bool osdVisible: false
    property bool appsExpanded: false
    property bool tabActive: false
    property int selectedIndex: -1
    property real lastVolume: -1
    property bool ready: false
    readonly property color tabHighlightColor: PersonalizationConfig.themeMode === "dark" ? "#ffffff" : "#000000"

    signal lockShakeRequested

    function triggerLockShake() {
        lockShakeRequested();
        WidgetState.soundLockShakeRequested();
    }

    function selectedAppNode() {
        if (!root.tabActive || root.selectedIndex <= 0)
            return null;
        const streams = VolumeService.playbackStreams;
        const idx = root.selectedIndex - 1;
        return (idx >= 0 && idx < streams.length) ? streams[idx] : null;
    }

    IpcHandler {
        target: "volume-osd"

        function adjust(delta: real): void {
            const appNode = root.selectedAppNode();
            if (appNode) {
                VolumeService.setNodeVolume(appNode, VolumeService.nodeVolume(appNode) + delta);
                root.triggerOsd();
                return;
            }
            if (WidgetState.volumeLocked) {
                root.triggerOsd();
                root.triggerLockShake();
                return;
            }
            VolumeService.setSinkVolume(VolumeService.sinkVolume + delta);
            root.triggerOsd();
        }

        function toggleMute(): void {
            const appNode = root.selectedAppNode();
            if (appNode) {
                VolumeService.toggleNodeMute(appNode);
                root.triggerOsd();
                return;
            }
            if (WidgetState.volumeLocked) {
                root.triggerOsd();
                root.triggerLockShake();
                return;
            }
            VolumeService.toggleSinkMute();
            root.triggerOsd();
        }
    }

    Timer {
        id: hideTimer
        interval: 2200
        repeat: false
        onTriggered: {
            root.osdVisible = false;
            root.appsExpanded = false;
            root.tabActive = false;
            root.selectedIndex = -1;
        }
    }

    function triggerOsd() {
        if (!root.ready || WidgetState.quickSettingsOpen)
            return;
        root.osdVisible = true;
        if (!root.appsExpanded || root.tabActive)
            hideTimer.restart();
    }

    Connections {
        target: WidgetState

        function onQuickSettingsOpenChanged() {
            if (WidgetState.quickSettingsOpen) {
                hideTimer.stop();
                root.osdVisible = false;
                root.appsExpanded = false;
                root.tabActive = false;
                root.selectedIndex = -1;
            }
        }
    }

    Component.onCompleted: {
        Qt.callLater(() => {
            root.lastVolume = VolumeService.sinkVolume;
            root.ready = true;
        });
    }

    Connections {
        target: VolumeService

        function onSinkVolumeChanged() {
            if (!root.ready)
                return;
            if (WidgetState.volumeLocked && WidgetState.lockedSinkVolume >= 0
                    && Math.abs(VolumeService.sinkVolume - WidgetState.lockedSinkVolume) >= 0.0001) {
                VolumeService.setNodeVolume(VolumeService.sink, WidgetState.lockedSinkVolume);
                root.lastVolume = WidgetState.lockedSinkVolume;
                root.triggerOsd();
                root.triggerLockShake();
                return;
            }
            if (root.lastVolume >= 0 && Math.abs(VolumeService.sinkVolume - root.lastVolume) < 0.0001)
                return;
            root.lastVolume = VolumeService.sinkVolume;
            root.triggerOsd();
        }

        function onSinkMutedChanged() {
            if (!root.ready)
                return;
            if (WidgetState.volumeLocked)
                root.triggerLockShake();
            root.triggerOsd();
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: osdWindow

            required property var modelData

            readonly property real colWidth: 46
            readonly property real colGap: 10
            readonly property int streamCount: VolumeService.playbackStreams.length
            readonly property real expandedStreamsWidth: streamCount > 0 ? streamCount * (colWidth + colGap) : 0
            readonly property real totalWidth: 64 + expandedStreamsWidth
            readonly property real totalHeight: streamCount > 0 ? 330 : 276

            onStreamCountChanged: {
                if (streamCount === 0 && root.appsExpanded)
                    root.appsExpanded = false;
                if (root.selectedIndex > streamCount)
                    root.selectedIndex = 0;
            }

            screen: modelData
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.namespace: "nyxuri-shell-volume-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: root.osdVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            visible: root.osdVisible || contentItem.opacity > 0.01

            mask: Region {
                item: root.osdVisible ? capsuleColumn : null

                Region {
                    item: root.osdVisible && root.appsExpanded && osdWindow.streamCount > 0 ? appsRow : null
                }
            }

            anchors {
                top: true
                right: true
            }

            implicitWidth: totalWidth
            implicitHeight: totalHeight

            margins {
                top: Math.round(((osdWindow.screen?.height ?? 1080) - totalHeight) / 2)
                right: 20
            }

            Item {
                id: contentItem
                anchors.fill: parent
                focus: root.osdVisible

                Keys.onPressed: event => {
                    if (!root.osdVisible)
                        return;
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        const totalBars = 1 + osdWindow.streamCount;
                        if (!root.tabActive) {
                            root.tabActive = true;
                            if (osdWindow.streamCount > 0 && !root.appsExpanded)
                                root.appsExpanded = true;
                            root.selectedIndex = 0;
                        } else {
                            const step = event.key === Qt.Key_Backtab ? -1 : 1;
                            root.selectedIndex = (root.selectedIndex + step + totalBars) % totalBars;
                        }
                        hideTimer.restart();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        const delta = event.key === Qt.Key_Up ? 0.05 : -0.05;
                        const appNode = root.selectedAppNode();
                        if (appNode) {
                            VolumeService.setNodeVolume(appNode, VolumeService.nodeVolume(appNode) + delta);
                        } else if (WidgetState.volumeLocked) {
                            root.triggerLockShake();
                        } else {
                            VolumeService.setSinkVolume(VolumeService.sinkVolume + delta);
                        }
                        hideTimer.restart();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        hideTimer.stop();
                        root.osdVisible = false;
                        root.appsExpanded = false;
                        root.tabActive = false;
                        root.selectedIndex = -1;
                        event.accepted = true;
                    }
                }

                x: root.osdVisible ? 0 : 48
                opacity: root.osdVisible ? 1.0 : 0.0

                Behavior on x {
                    NumberAnimation {
                        duration: 260
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: hideTimer.stop()
                    onExited: {
                        if (root.osdVisible)
                            hideTimer.restart();
                    }
                }

                // Parallel vertical capsules for active audio-playing apps
                Row {
                    id: appsRow
                    visible: opacity > 0.01 && osdWindow.streamCount > 0
                    anchors.right: capsuleColumn.left
                    anchors.rightMargin: osdWindow.colGap
                    anchors.top: capsuleColumn.top
                    spacing: osdWindow.colGap
                    opacity: root.appsExpanded ? 1.0 : 0.0
                    transform: Translate {
                        x: root.appsExpanded ? 0 : 12

                        Behavior on x {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }

                    Repeater {
                        model: VolumeService.playbackStreams

                        Column {
                            id: appCol
                            required property var modelData
                            required property int index
                            spacing: 8
                            width: 46

                            readonly property bool isTabSelected: root.tabActive && root.selectedIndex === (index + 1)
                            readonly property bool appMuted: VolumeService.nodeMuted(appCol.modelData)
                            readonly property real appVol: appMuted ? 0 : Math.max(0, Math.min(1, VolumeService.nodeVolume(appCol.modelData)))
                            readonly property string appIcon: VolumeService.applicationIconSource(appCol.modelData)
                            readonly property string appName: VolumeService.applicationDisplayName(appCol.modelData)

                            // 0. App volume percentage pill (parallel with master)
                            Rectangle {
                                width: 46
                                height: 24
                                radius: 12
                                color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                                border.color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    text: appCol.appMuted ? "0%" : Math.round(VolumeService.nodeVolume(appCol.modelData) * 100) + "%"
                                    font.family: Fonts.numeric
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Appearance.m3colors.m3onSurface
                                }
                            }

                            // 1. App vertical capsule slider (identical style & parallel)
                            Rectangle {
                                id: appTrack
                                width: 46
                                height: 160
                                radius: 23
                                color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                                border.color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                                border.width: appCol.isTabSelected ? 0 : 1

                                RectangularShadow {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    blur: 14
                                    spread: 1.5
                                    offset: Qt.vector2d(0, 0)
                                    color: ColorUtils.transparentize(root.tabHighlightColor, 0.35)
                                    visible: appCol.isTabSelected
                                    z: -1
                                }

                                readonly property real fillH: Math.round(appCol.appVol * height)

                                Rectangle {
                                    id: appTrackMask
                                    anchors.fill: parent
                                    radius: 23
                                    color: "white"
                                    visible: false
                                    layer.enabled: true
                                }

                                Item {
                                    anchors.fill: parent
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        maskEnabled: true
                                        maskSource: appTrackMask
                                    }

                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: appTrack.fillH
                                        visible: height > 0
                                        color: appCol.appMuted ? Appearance.m3colors.m3outline : Appearance.m3colors.m3primary

                                        Behavior on height {
                                            NumberAnimation {
                                                duration: 100
                                                easing.type: Easing.OutQuad
                                            }
                                        }
                                    }
                                }

                                // App icon (or music_note fallback) at bottom of capsule
                                Image {
                                    id: appIconImg
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 13
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 22
                                    height: 22
                                    source: appCol.appIcon
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectFit
                                    visible: appCol.appIcon.length > 0 && status === Image.Ready && !appCol.appMuted
                                }

                                MaterialSymbol {
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 14
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: !appIconImg.visible
                                    text: appCol.appMuted ? "volume_off" : "music_note"
                                    iconSize: 22
                                    fill: 1
                                    color: (appTrack.fillH > 38 && !appCol.appMuted)
                                           ? Appearance.m3colors.m3onPrimary
                                           : Appearance.m3colors.m3onSurfaceVariant
                                }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.AllButtons
                                        preventStealing: true
                                        cursorShape: Qt.PointingHandCursor
                                        function updateFromPos(mouseY) {
                                            let ratio = 1.0 - (mouseY / appTrack.height);
                                            ratio = Math.max(0, Math.min(1, ratio));
                                            VolumeService.setNodeVolume(appCol.modelData, ratio);
                                            root.triggerOsd();
                                        }

                                        onPressed: mouse => {
                                            if (mouse.button === Qt.RightButton) {
                                                VolumeService.setNodeVolume(appCol.modelData, 1.0);
                                                root.triggerOsd();
                                                return;
                                            }
                                            updateFromPos(mouse.y);
                                        }
                                        onPositionChanged: mouse => {
                                            if (pressed && (mouse.buttons & Qt.LeftButton))
                                                updateFromPos(mouse.y);
                                        }
                                        onWheel: wheel => {
                                            let step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                            VolumeService.setNodeVolume(appCol.modelData,
                                                                        VolumeService.nodeVolume(appCol.modelData) + step);
                                            root.triggerOsd();
                                        }
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: parent.radius
                                        color: "transparent"
                                        border.width: 1.5
                                        border.color: ColorUtils.transparentize(root.tabHighlightColor, 0.15)
                                        visible: appCol.isTabSelected
                                        z: 5
                                    }
                                }

                            // 2. App mute button (parallel with master bell circle)
                            Rectangle {
                                width: 46
                                height: 46
                                radius: 23
                                color: appCol.appMuted
                                       ? Appearance.m3colors.m3primary
                                       : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                                border.color: appCol.appMuted
                                              ? Appearance.m3colors.m3primary
                                              : ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                                border.width: 1

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: appCol.appMuted ? "volume_off" : "volume_up"
                                    iconSize: 20
                                    fill: 1
                                    color: appCol.appMuted
                                           ? Appearance.m3colors.m3onPrimary
                                           : Appearance.m3colors.m3onSurface
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.AllButtons
                                    preventStealing: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        VolumeService.toggleNodeMute(appCol.modelData);
                                        root.triggerOsd();
                                    }
                                }
                            }

                            // 3. Compact app name label below
                            Text {
                                width: 46
                                horizontalAlignment: Text.AlignHCenter
                                text: appCol.appName
                                font.family: Fonts.ui
                                font.pixelSize: 10
                                color: Appearance.m3colors.m3onSurfaceVariant
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Column {
                    id: capsuleColumn
                    anchors.right: parent.right
                    anchors.rightMargin: 9
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    spacing: 8
                    width: 46

                    // 0. Volume percentage label above capsule
                    Rectangle {
                        width: 46
                        height: 24
                        radius: 12
                        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                        border.color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: VolumeService.sinkMuted ? "0%" : Math.round(VolumeService.sinkVolume * 100) + "%"
                            font.family: Fonts.numeric
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: VolumeService.sinkVolume > 1.0 && !VolumeService.sinkMuted
                                   ? Appearance.m3colors.m3primary
                                   : Appearance.m3colors.m3onSurface
                        }
                    }

                    // 1. MIUI-style capsule slider
                    Rectangle {
                        id: sliderTrack
                        width: 46
                        height: 160
                        radius: 23
                        readonly property bool isTabSelected: root.tabActive && root.selectedIndex === 0
                        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                        border.color: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                        border.width: isTabSelected ? 0 : 1

                        RectangularShadow {
                            anchors.fill: parent
                            radius: parent.radius
                            blur: 14
                            spread: 1.5
                            offset: Qt.vector2d(0, 0)
                            color: ColorUtils.transparentize(root.tabHighlightColor, 0.35)
                            visible: sliderTrack.isTabSelected
                            z: -1
                        }

                        property real shakeOffset: 0
                        transform: Translate {
                            x: sliderTrack.shakeOffset
                        }

                        SequentialAnimation {
                            id: osdShakeAnim
                            NumberAnimation { target: sliderTrack; property: "shakeOffset"; to: -4; duration: 40; easing.type: Easing.OutQuad }
                            NumberAnimation { target: sliderTrack; property: "shakeOffset"; to: 4; duration: 50; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: sliderTrack; property: "shakeOffset"; to: -3; duration: 45; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: sliderTrack; property: "shakeOffset"; to: 2; duration: 40; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: sliderTrack; property: "shakeOffset"; to: 0; duration: 40; easing.type: Easing.OutQuad }
                        }

                        Connections {
                            target: root
                            function onLockShakeRequested() {
                                osdShakeAnim.restart();
                            }
                        }

                        readonly property real vol: VolumeService.sinkMuted ? 0 : Math.max(0, Math.min(1.5, VolumeService.sinkVolume))
                        readonly property real fillH: Math.round((vol / 1.5) * height)

                        // Mask that defines the exact capsule shape
                        Rectangle {
                            id: trackMask
                            anchors.fill: parent
                            radius: 23
                            color: "white"
                            visible: false
                            layer.enabled: true
                        }

                        // Layered container clipped to the capsule mask
                        Item {
                            id: fillViewport
                            anchors.fill: parent
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: trackMask
                            }

                            Rectangle {
                                id: sliderFill
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: sliderTrack.fillH
                                visible: height > 0
                                color: VolumeService.sinkMuted ? Appearance.m3colors.m3outline : Appearance.m3colors.m3primary

                                Behavior on height {
                                    NumberAnimation {
                                        duration: 100
                                        easing.type: Easing.OutQuad
                                    }
                                }

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 180
                                    }
                                }
                            }
                        }

                        // Music note icon inside capsule
                        MaterialSymbol {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 14
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: VolumeService.sinkMuted ? "volume_off" : "music_note"
                            iconSize: 22
                            fill: 1
                            color: (sliderTrack.fillH > 38 && !VolumeService.sinkMuted)
                                   ? Appearance.m3colors.m3onPrimary
                                   : Appearance.m3colors.m3onSurfaceVariant

                            Behavior on color {
                                ColorAnimation {
                                    duration: 150
                                }
                            }
                        }

                        // Interactive mouse drag / click / right-click reset / wheel
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.AllButtons
                            preventStealing: true
                            cursorShape: WidgetState.volumeLocked ? Qt.ForbiddenCursor : Qt.PointingHandCursor

                            function updateFromPos(mouseY) {
                                if (WidgetState.volumeLocked)
                                    return;
                                let ratio = 1.0 - (mouseY / sliderTrack.height);
                                ratio = Math.max(0, Math.min(1, ratio));
                                VolumeService.setSinkVolume(ratio * 1.5);
                                root.triggerOsd();
                            }

                            onPressed: mouse => {
                                if (WidgetState.volumeLocked) {
                                    osdShakeAnim.restart();
                                    root.triggerOsd();
                                    return;
                                }
                                if (mouse.button === Qt.RightButton) {
                                    VolumeService.setSinkVolume(1.0);
                                    root.triggerOsd();
                                    return;
                                }
                                updateFromPos(mouse.y);
                            }
                            onPositionChanged: mouse => {
                                if (pressed && (mouse.buttons & Qt.LeftButton))
                                    updateFromPos(mouse.y);
                            }
                            onWheel: wheel => {
                                if (WidgetState.volumeLocked) {
                                    osdShakeAnim.restart();
                                    root.triggerOsd();
                                    return;
                                }
                                let step = wheel.angleDelta.y > 0 ? 0.04 : -0.04;
                                VolumeService.setSinkVolume(VolumeService.sinkVolume + step);
                                root.triggerOsd();
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: 1.5
                            border.color: ColorUtils.transparentize(root.tabHighlightColor, 0.15)
                            visible: sliderTrack.isTabSelected
                            z: 5
                        }
                    }

                    // 2. Circular Mute / Lock button (centered bell or lock icon when volume is locked)
                    Rectangle {
                        id: muteBtn
                        width: 46
                        height: 46
                        radius: 23
                        color: WidgetState.volumeLocked
                               ? Appearance.m3colors.m3secondaryContainer
                               : (VolumeService.sinkMuted
                                  ? Appearance.m3colors.m3primary
                                  : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12))
                        border.color: WidgetState.volumeLocked
                                      ? ColorUtils.transparentize(Appearance.m3colors.m3secondary, 0.5)
                                      : (VolumeService.sinkMuted
                                         ? Appearance.m3colors.m3primary
                                         : ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4))
                        border.width: 1

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: WidgetState.volumeLocked
                                  ? "lock"
                                  : (VolumeService.sinkMuted ? "volume_off" : "volume_up")
                            iconSize: 20
                            fill: 1
                            color: WidgetState.volumeLocked
                                   ? Appearance.m3colors.m3onSecondaryContainer
                                   : (VolumeService.sinkMuted
                                      ? Appearance.m3colors.m3onPrimary
                                      : Appearance.m3colors.m3onSurface)
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.AllButtons
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (WidgetState.volumeLocked) {
                                    WidgetState.volumeLocked = false;
                                } else {
                                    VolumeService.toggleSinkMute();
                                }
                                root.triggerOsd();
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 180
                            }
                        }
                    }

                    // 3. Circular More button (visible only when apps hold output audio streams)
                    Rectangle {
                        id: moreBtn
                        visible: osdWindow.streamCount > 0
                        width: 46
                        height: 46
                        radius: 23
                        color: root.appsExpanded
                               ? Appearance.m3colors.m3primary
                               : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.12)
                        border.color: root.appsExpanded
                                      ? Appearance.m3colors.m3primary
                                      : ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.4)
                        border.width: 1

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "more_horiz"
                            iconSize: 22
                            color: root.appsExpanded
                                   ? Appearance.m3colors.m3onPrimary
                                   : Appearance.m3colors.m3onSurface
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.AllButtons
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.appsExpanded = !root.appsExpanded;
                                if (root.appsExpanded)
                                    hideTimer.stop();
                                else
                                    hideTimer.restart();
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 180
                            }
                        }
                    }
                }
            }
        }
    }
}
