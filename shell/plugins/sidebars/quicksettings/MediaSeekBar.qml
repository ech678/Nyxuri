// Adapted from QmlMaterial (MIT) example/compositions/MediaSeekBar.qml.
import QtQuick
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

FocusScope {
    id: root

    property bool playing: false
    property bool indeterminate: false
    property bool animationsEnabled: Appearance.animationsEnabled
    property bool seekAvailable: true
    property bool listening: true
    property real from: 0
    property real to: 1
    property real playbackPosition: 0
    property color accentColor: Appearance.colors.colPrimary

    readonly property bool seeking: pointerArea.pressed && !pointerArea.canceled
    property bool keyboardFocus: false
    property real _dragPosition: 0
    readonly property real previewPosition: seeking ? _dragPosition : _clampedValue(playbackPosition)
    readonly property real span: Math.max(0.0001, to - from)
    readonly property real normalizedProgress: Math.max(0, Math.min(1, (previewPosition - from) / span))

    signal seekRequested(real position)

    implicitWidth: 180
    implicitHeight: 48
    enabled: seekAvailable
    activeFocusOnTab: seekAvailable
    Accessible.role: Accessible.Slider
    Accessible.name: I18n.tr("Playback position")

    function _clampedValue(val) {
        const num = Number(val);
        if (!Number.isFinite(num))
            return from;
        return Math.max(from, Math.min(to, num));
    }

    function _positionFromX(x) {
        if (width <= 0)
            return from;
        const ratio = Math.max(0, Math.min(1, x / width));
        return _clampedValue(from + ratio * (to - from));
    }

    function cancelSeek() {
        if (!seeking)
            return;
        pointerArea.canceled = true;
        _dragPosition = _clampedValue(playbackPosition);
    }

    onActiveFocusChanged: {
        keyboardFocus = activeFocus && !pointerArea.pressed && !pointerArea.containsMouse;
    }

    Keys.onLeftPressed: event => {
        if (!seekAvailable)
            return;
        event.accepted = true;
        seekRequested(_clampedValue(playbackPosition - 1));
    }

    Keys.onRightPressed: event => {
        if (!seekAvailable)
            return;
        event.accepted = true;
        seekRequested(_clampedValue(playbackPosition + 1));
    }

    Keys.onEscapePressed: event => {
        if (seeking) {
            event.accepted = true;
            cancelSeek();
        }
    }

    MouseArea {
        id: pointerArea

        property bool canceled: false

        anchors.fill: parent
        enabled: root.seekAvailable
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        preventStealing: true

        onPressed: mouse => {
            canceled = false;
            root.keyboardFocus = false;
            root._dragPosition = root._positionFromX(mouse.x);
        }

        onPositionChanged: mouse => {
            if (pressed && !canceled)
                root._dragPosition = root._positionFromX(mouse.x);
        }

        onReleased: mouse => {
            if (canceled) {
                canceled = false;
                return;
            }
            const target = root._positionFromX(mouse.x);
            root._dragPosition = target;
            root.seekRequested(target);
        }

        onCanceled: {
            canceled = false;
            root._dragPosition = root._clampedValue(root.playbackPosition);
        }
    }

    SquigglyProgress {
        id: wave

        anchors.fill: parent
        progress: root.normalizedProgress
        indeterminate: root.indeterminate
        animate: root.playing && !root.seeking && root.listening
        animationsEnabled: root.animationsEnabled
        color: root.accentColor
        trackColor: Appearance.applyAlpha(root.accentColor, 0.30)
        handleGap: root.seekAvailable && !root.indeterminate ? (handle.width * 0.5 + 3) : 0
        stopSize: root.indeterminate ? 0 : 4
    }

    Rectangle {
        id: handle

        readonly property real pad: Math.max(wave.strokeWidth, wave.trackStrokeWidth) * 0.5
        readonly property real centerX: pad + root.normalizedProgress * Math.max(0, root.width - 2 * pad)

        width: 4
        height: (pointerArea.pressed || pointerArea.containsMouse) ? 18 : 16
        radius: width * 0.5
        antialiasing: true
        color: root.accentColor
        visible: root.seekAvailable && !root.indeterminate
        x: Math.max(0, Math.min(parent.width - width, centerX - width * 0.5))
        y: (parent.height - height) * 0.5

        Behavior on height {
            enabled: root.animationsEnabled
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: M3Tokens.padding.extraSmall
        radius: M3Tokens.shape.small
        antialiasing: true
        color: "transparent"
        border.width: 2
        border.color: root.accentColor
        visible: root.activeFocus && root.keyboardFocus && !root.seeking
        opacity: 0.7
    }
}
