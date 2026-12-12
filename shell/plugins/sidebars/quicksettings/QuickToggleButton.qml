// Adapted from references/iNiR/modules/ii/sidebarRight/quickToggles/androidStyle/AndroidQuickToggleButton.qml (Fork & Trim -> Material You / NexusStyle).
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

Rectangle {
    id: root

    readonly property bool materialQuickToggleButton: true
    property string iconName: "settings"
    property string title: ""
    property string subtitle: ""
    property string tooltipText: ""
    property bool toggled: false
    property bool expanded: false
    property bool editMode: false
    property bool isUnused: false
    property bool available: true
    property bool hasAltAction: false
    property bool bounce: true
    property real collapsedSize: 56
    property real expandedWidth: -1
    property real baseCellWidth: collapsedSize
    property real baseCellHeight: collapsedSize
    property real cellSpacing: 6
    property int cellSize: expanded ? 2 : 1
    property real padding: 6

    property var parentGroup: root.parent
    readonly property int indexInParent: parentGroup && parentGroup.indexOfButton ? parentGroup.indexOfButton(root) : -1
    readonly property int clickIndex: parentGroup && parentGroup.clickIndex !== undefined ? parentGroup.clickIndex : -1
    readonly property bool isAtSide: indexInParent === 0 || (parentGroup && indexInParent === parentGroup.childrenCount - 1)
    readonly property bool expandedSplitStyle: expanded
    readonly property bool expandedAltAction: expandedSplitStyle && hasAltAction && !editMode
    property bool down: false
    property bool suppressRelease: false
    property real baseWidth: (expanded && expandedWidth > 0) ? expandedWidth : baseCellWidth * cellSize + cellSpacing * (cellSize - 1)
    property real baseHeight: baseCellHeight
    property real clickedWidth: baseWidth + (isAtSide ? 8 : 14)
    property real clickedHeight: baseHeight
    readonly property real restingRadius: toggled ? NexusStyle.rounding.large : baseHeight / 2

    signal triggered
    signal altTriggered
    signal toggleEnabledRequested
    signal wheelMoved(int delta)

    Layout.fillWidth: bounce && clickIndex >= 0 && indexInParent >= clickIndex - 1 && indexInParent <= clickIndex + 1
    Layout.fillHeight: bounce && clickIndex >= 0 && indexInParent >= clickIndex - 1 && indexInParent <= clickIndex + 1

    implicitWidth: down && bounce ? clickedWidth : baseWidth
    implicitHeight: down && bounce ? clickedHeight : baseHeight
    radius: down ? NexusStyle.rounding.medium : restingRadius
    opacity: isUnused ? 0.85 : (available || editMode ? 1.0 : 0.45)
    clip: true
    enabled: available || editMode
    border.width: editMode ? 1 : 0
    border.color: editMode ? Appearance.applyAlpha(Appearance.m3colors.m3primary, isUnused ? 0.35 : 0.55) : "transparent"

    readonly property bool filledTile: toggled && (!expandedSplitStyle || !hasAltAction)
    readonly property color contentColor: {
        if (!root.enabled)
            return Appearance.applyAlpha(Appearance.m3colors.m3onSurface, 0.38);
        if (root.filledTile)
            return Appearance.m3colors.m3onPrimary;
        return Appearance.m3colors.m3onSurface;
    }
    readonly property color secondaryContentColor: {
        if (!root.enabled)
            return Appearance.applyAlpha(Appearance.m3colors.m3onSurface, 0.38);
        if (root.filledTile)
            return Appearance.applyAlpha(Appearance.m3colors.m3onPrimary, 0.85);
        return Appearance.m3colors.m3onSurfaceVariant;
    }
    readonly property color iconColor: {
        if (expanded)
            return toggled ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurfaceVariant;
        return contentColor;
    }
    readonly property color containerColor: {
        if (!root.enabled)
            return Appearance.applyAlpha(Appearance.m3colors.m3onSurface, 0.12);
        if (root.isUnused)
            return Appearance.m3colors.m3surfaceContainerHigh;
        if (root.filledTile)
            return Appearance.m3colors.m3primary;
        return Appearance.m3colors.m3surfaceContainerHigh;
    }

    color: containerColor

    Behavior on color {
        enabled: Appearance.animationsEnabled
        ColorAnimation {
            duration: Animations.durations.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastEffects
        }
    }
    Behavior on radius {
        enabled: Appearance.animationsEnabled
        NumberAnimation {
            duration: Animations.durations.expressiveFastSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastSpatial
        }
    }
    Behavior on implicitWidth {
        enabled: Appearance.animationsEnabled && !root.editMode
        NumberAnimation {
            duration: Animations.durations.small
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveFastSpatial
        }
    }
    Behavior on baseWidth {
        enabled: Appearance.animationsEnabled
        NumberAnimation {
            duration: Animations.durations.expressiveDefaultSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Animations.curves.expressiveDefaultSpatial
        }
    }
    Behavior on opacity {
        enabled: Appearance.animationsEnabled
        NumberAnimation {
            duration: Animations.durations.expressiveFastEffects
        }
    }

    StateLayer {
        anchors.fill: parent
        layerRadius: root.radius
        hovered: buttonMouse.containsMouse && !iconMouseArea.containsMouse
        pressed: root.down && !iconMouseArea.pressed
        color: root.contentColor
    }

    RowLayout {
        z: 1
        anchors.fill: parent
        anchors.leftMargin: root.expanded ? root.padding : 0
        anchors.rightMargin: root.expanded ? (root.padding + NexusStyle.spacing.extraSmall) : 0
        anchors.topMargin: root.expanded ? root.padding : 0
        anchors.bottomMargin: root.expanded ? root.padding : 0
        spacing: NexusStyle.spacing.small

        MouseArea {
            id: iconMouseArea

            Layout.preferredWidth: root.expanded ? height : root.width
            Layout.preferredHeight: root.expanded ? root.height - root.padding * 2 : root.height
            Layout.alignment: Qt.AlignVCenter
            acceptedButtons: root.expandedAltAction ? Qt.LeftButton : Qt.NoButton
            hoverEnabled: root.expandedAltAction
            cursorShape: root.expandedAltAction ? Qt.PointingHandCursor : Qt.ArrowCursor

            onClicked: root.triggered()

            Rectangle {
                id: iconBackground

                anchors.fill: parent
                radius: Math.max(0, root.radius - root.padding)
                color: root.expandedSplitStyle ? (root.toggled ? Appearance.m3colors.m3primary : Appearance.m3colors.m3surfaceContainerHighest) : "transparent"

                Behavior on radius {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Animations.durations.expressiveFastSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Animations.curves.expressiveFastSpatial
                    }
                }
                Behavior on color {
                    enabled: Appearance.animationsEnabled
                    ColorAnimation {
                        duration: Animations.durations.expressiveFastEffects
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Animations.curves.expressiveFastEffects
                    }
                }

                StateLayer {
                    anchors.fill: parent
                    visible: root.expandedAltAction
                    layerRadius: iconBackground.radius
                    hovered: iconMouseArea.containsMouse
                    pressed: iconMouseArea.pressed
                    color: root.iconColor
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconName
                    iconSize: root.expanded ? NexusStyle.icon.small : NexusStyle.icon.medium
                    fill: root.toggled ? 1 : 0
                    animateFill: true
                    color: root.iconColor

                    Behavior on color {
                        enabled: Appearance.animationsEnabled
                        ColorAnimation {
                            duration: Animations.durations.expressiveFastEffects
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0
            visible: root.expanded

            Text {
                Layout.fillWidth: true
                text: root.title
                renderType: Fonts.renderType !== undefined ? Fonts.renderType : Text.NativeRendering
                font.hintingPreference: Fonts.hintingPreference !== undefined ? Fonts.hintingPreference : Font.PreferDefaultHinting
                elide: Text.ElideRight
                color: root.contentColor
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelLarge
                font.weight: NexusStyle.font.labelLargeWeight
            }

            Text {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.subtitle
                renderType: Fonts.renderType !== undefined ? Fonts.renderType : Text.NativeRendering
                font.hintingPreference: Fonts.hintingPreference !== undefined ? Fonts.hintingPreference : Font.PreferDefaultHinting
                elide: Text.ElideRight
                color: root.secondaryContentColor
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodySmall
            }
        }

        MaterialSymbol {
            visible: root.expanded && root.hasAltAction && !root.editMode
            Layout.alignment: Qt.AlignVCenter
            text: "chevron_right"
            iconSize: NexusStyle.icon.small
            color: root.secondaryContentColor
        }

        MaterialSymbol {
            visible: root.editMode && root.isUnused
            Layout.alignment: Qt.AlignVCenter
            text: "add"
            iconSize: NexusStyle.icon.small
            color: Appearance.m3colors.m3primary
        }
    }

    MouseArea {
        id: buttonMouse
        z: 0
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function setGroupClickIndex() {
            if (root.parentGroup && root.parentGroup.clickIndex !== undefined)
                root.parentGroup.clickIndex = root.indexInParent;
        }

        onPressed: event => {
            if (root.isUnused)
                return;
            if (event.button === Qt.RightButton) {
                root.altTriggered();
                return;
            }
            if (root.editMode)
                return;
            root.suppressRelease = false;
            root.down = true;
            setGroupClickIndex();
        }

        onReleased: event => {
            root.down = false;
            if (event.button !== Qt.LeftButton)
                return;
            if (root.editMode) {
                root.toggleEnabledRequested();
                return;
            }
            if (root.suppressRelease) {
                root.suppressRelease = false;
                return;
            }

            if (root.expandedAltAction)
                root.altTriggered();
            else
                root.triggered();
        }
        onCanceled: root.down = false
        onPressAndHold: {
            if (root.editMode) {
                if (!root.isUnused)
                    root.altTriggered();
                return;
            }
            root.down = false;
            root.suppressRelease = true;
            root.altTriggered();
        }
        onWheel: wheel => {
            wheel.accepted = root.editMode && !root.isUnused;
            if (root.editMode && !root.isUnused)
                root.wheelMoved(wheel.angleDelta.y);
        }
    }

    PopupToolTip {
        extraVisibleCondition: root.tooltipText.length > 0 && (buttonMouse.containsMouse || iconMouseArea.containsMouse)
        text: root.tooltipText
    }
}
