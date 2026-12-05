// Adapted from QmlMaterial (MIT) example/compositions/MediaSeekBar.qml.
import QtQuick
import qs.commons
import qs.commons.i18n

FocusScope {
    id: root

    property bool playing: false
    property bool animationsEnabled: Appearance.animationsEnabled
    property bool seekAvailable: true
    property bool listening: true
    property real from: 0
    property real to: 1
    property real playbackPosition: 0
    property color accentColor: Appearance.colors.colPrimary

    readonly property bool seeking: pointerArea.pressed && !pointerArea.canceled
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
            root.forceActiveFocus();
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
        animate: root.playing && !root.seeking && root.listening
        animationsEnabled: root.animationsEnabled
        transitionEnabled: !root.seekAvailable
        color: root.accentColor
    }

    Rectangle {
        id: handle

        width: 4
        height: 16
        radius: width * 0.5
        color: root.accentColor
        visible: root.seekAvailable
        x: Math.max(0, Math.min(parent.width - width, root.normalizedProgress * (parent.width - width)))
        y: (parent.height - height) * 0.5
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: Appearance.rounding.small
        color: "transparent"
        border.width: 2
        border.color: root.accentColor
        visible: root.activeFocus && !root.seeking
        opacity: 0.7
    }
}
