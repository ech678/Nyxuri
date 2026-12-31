import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

Item {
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
    property real padding: 0

    property var parentGroup: root.parent
    readonly property int indexInParent: parentGroup && parentGroup.indexOfButton ? parentGroup.indexOfButton(root) : -1
    readonly property int clickIndex: parentGroup && parentGroup.clickIndex !== undefined ? parentGroup.clickIndex : -1
    readonly property bool isAtSide: indexInParent === 0 || (parentGroup && indexInParent === parentGroup.childrenCount - 1)
    readonly property bool splitTile: root.expanded && root.hasAltAction && !root.editMode
    readonly property bool expandedAltAction: root.splitTile
    readonly property bool filledTile: root.toggled && !root.splitTile
    property bool down: false
    property bool suppressRelease: false
    property string _pressedArea: ""

    readonly property real baseWidth: (expanded && expandedWidth > 0) ? expandedWidth : baseCellWidth * cellSize + cellSpacing * (cellSize - 1)
    readonly property real baseHeight: baseCellHeight
    readonly property real clickedWidth: baseWidth + (isAtSide ? 8 : 14)
    readonly property real clickedHeight: baseHeight
    readonly property real restingRadius: toggled ? M3Tokens.shape.large : baseHeight / 2
    readonly property real pressedRadius: M3Tokens.shape.medium
    readonly property real splitSeamRadius: M3Tokens.shape.extraSmall
    readonly property real splitOuterRadius: root.down && root._pressedArea === "left" ? root.pressedRadius : root.restingRadius
    readonly property real splitRightOuterRadius: root.down && root._pressedArea === "right" ? root.pressedRadius : root.restingRadius
    readonly property real splitIconWidth: M3Tokens.dp(52)

    readonly property color activeContainerColor: M3Tokens.color.m3primary
    readonly property color activeContentColor: M3Tokens.color.m3onPrimary
    readonly property color idleContainerColor: M3Tokens.color.m3surfaceContainerHigh
    readonly property color idleContentColor: M3Tokens.color.m3onSurface
    readonly property color secondaryContentColor: root.filledTile ? Qt.alpha(root.activeContentColor, 0.86) : M3Tokens.color.m3onSurfaceVariant
    readonly property color contentColor: root.toggled ? root.activeContentColor : root.idleContentColor

    signal triggered()
    signal altTriggered()
    signal toggleEnabledRequested()
    signal wheelMoved(int delta)

    function setGroupClickIndex() {
        if (root.parentGroup && root.parentGroup.clickIndex !== undefined)
            root.parentGroup.clickIndex = root.indexInParent;
    }

    Layout.fillWidth: bounce && clickIndex >= 0 && indexInParent >= clickIndex - 1 && indexInParent <= clickIndex + 1
    Layout.fillHeight: bounce && clickIndex >= 0 && indexInParent >= clickIndex - 1 && indexInParent <= clickIndex + 1
    implicitWidth: down && bounce ? clickedWidth : baseWidth
    implicitHeight: down && bounce ? clickedHeight : baseHeight
    enabled: available || editMode
    opacity: (!available && !editMode) ? 0.45 : 1.0
    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.subtitle

    Behavior on implicitWidth {
        enabled: M3Motion.activeFor(root) && !root.editMode
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on implicitHeight {
        enabled: M3Motion.activeFor(root) && !root.editMode
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on opacity {
        enabled: M3Motion.activeFor(root)
        M3.EffectsAnim {
            speed: M3Motion.fast
        }
    }

    RowLayout {
        id: splitLayout

        anchors.fill: parent
        visible: root.splitTile
        spacing: M3Tokens.dp(2)

        M3.MorphSurface {
            id: leftSurface

            Layout.preferredWidth: root.splitIconWidth
            Layout.fillHeight: true
            topLeftRadius: root.splitOuterRadius
            bottomLeftRadius: root.splitOuterRadius
            topRightRadius: root.splitSeamRadius
            bottomRightRadius: root.splitSeamRadius
            surfaceColor: root.toggled ? root.activeContainerColor : root.idleContainerColor
            animateRadius: true
            animateColor: true
            radiusAnimSpeed: M3Motion.fast
            colorAnimSpeed: M3Motion.fast

            M3.StateLayer {
                anchors.fill: parent
                hovered: leftMouse.containsMouse
                pressed: root.down && root._pressedArea === "left"
                color: root.toggled ? root.activeContentColor : root.idleContentColor
                pressX: leftMouse.mouseX
                pressY: leftMouse.mouseY
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: root.iconName
                iconSize: M3Tokens.size.iconM
                fill: root.toggled ? 1 : 0
                animateFill: true
                color: root.toggled ? root.activeContentColor : root.idleContentColor
            }

            MouseArea {
                id: leftMouse

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        root.altTriggered();
                        return;
                    }
                    root.suppressRelease = false;
                    root.down = true;
                    root._pressedArea = "left";
                    root.setGroupClickIndex();
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        return;
                    root.down = false;
                    if (root.suppressRelease) {
                        root.suppressRelease = false;
                        return;
                    }
                    root.triggered();
                }
                onCanceled: {
                    if (root._pressedArea === "left")
                        root.down = false;
                }
                onPressAndHold: {
                    root.down = false;
                    root.suppressRelease = true;
                    root.altTriggered();
                }
            }
        }

        M3.MorphSurface {
            id: rightSurface

            Layout.fillWidth: true
            Layout.fillHeight: true
            topLeftRadius: root.splitSeamRadius
            bottomLeftRadius: root.splitSeamRadius
            topRightRadius: root.splitRightOuterRadius
            bottomRightRadius: root.splitRightOuterRadius
            surfaceColor: root.idleContainerColor
            animateRadius: true
            animateColor: true
            radiusAnimSpeed: M3Motion.fast
            colorAnimSpeed: M3Motion.fast

            M3.StateLayer {
                anchors.fill: parent
                hovered: rightMouse.containsMouse
                pressed: root.down && root._pressedArea === "right"
                color: root.idleContentColor
                pressX: rightMouse.mouseX
                pressY: rightMouse.mouseY
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: M3Tokens.padding.small
                anchors.rightMargin: M3Tokens.padding.extraSmall
                spacing: M3Tokens.spacing.extraSmall

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    M3.Label {
                        Layout.fillWidth: true
                        role: "labelLarge"
                        text: root.title
                        color: root.idleContentColor
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        role: "bodySmall"
                        text: root.subtitle
                        color: root.secondaryContentColor
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                MaterialSymbol {
                    text: "chevron_right"
                    iconSize: M3Tokens.size.iconS
                    color: M3Tokens.color.m3onSurfaceVariant
                }
            }

            MouseArea {
                id: rightMouse

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        root.altTriggered();
                        return;
                    }
                    root.suppressRelease = false;
                    root.down = true;
                    root._pressedArea = "right";
                    root.setGroupClickIndex();
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        return;
                    root.down = false;
                    if (root.suppressRelease) {
                        root.suppressRelease = false;
                        return;
                    }
                    root.altTriggered();
                }
                onCanceled: {
                    if (root._pressedArea === "right")
                        root.down = false;
                }
                onPressAndHold: {
                    root.down = false;
                    root.suppressRelease = true;
                    root.altTriggered();
                }
            }
        }
    }

    M3.Surface {
        id: tileSurface

        anchors.fill: parent
        visible: !root.splitTile
        radius: root.down && root._pressedArea === "main" ? root.pressedRadius : root.restingRadius
        surfaceColor: root.toggled ? root.activeContainerColor : root.idleContainerColor
        animateRadius: true
        animateColor: true
        radiusAnimSpeed: M3Motion.fast
        colorAnimSpeed: M3Motion.fast

        M3.StateLayer {
            anchors.fill: parent
            hovered: mainMouse.containsMouse
            pressed: root.down && root._pressedArea === "main"
            color: root.contentColor
            pressX: mainMouse.mouseX
            pressY: mainMouse.mouseY
        }

        MaterialSymbol {
            visible: !root.expanded
            anchors.centerIn: parent
            text: root.editMode && root.isUnused ? "add" : root.iconName
            iconSize: M3Tokens.size.iconM
            fill: root.toggled ? 1 : 0
            animateFill: true
            color: root.editMode && root.isUnused ? M3Tokens.color.m3primary : root.contentColor
        }

        RowLayout {
            visible: root.expanded
            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: root.editMode ? M3Tokens.padding.large : M3Tokens.padding.small
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: root.iconName
                iconSize: M3Tokens.size.iconM
                fill: root.toggled ? 1 : 0
                animateFill: true
                color: root.contentColor
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    text: root.title
                    color: root.contentColor
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                M3.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    role: "bodySmall"
                    text: root.subtitle
                    color: root.secondaryContentColor
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            MaterialSymbol {
                visible: root.hasAltAction && !root.editMode
                text: "chevron_right"
                iconSize: M3Tokens.size.iconS
                color: root.secondaryContentColor
                Layout.alignment: Qt.AlignVCenter
            }
        }

        MouseArea {
            id: mainMouse

            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onPressed: mouse => {
                if (root.isUnused)
                    return;
                if (mouse.button === Qt.RightButton) {
                    root.altTriggered();
                    return;
                }
                if (root.editMode)
                    return;
                root.suppressRelease = false;
                root.down = true;
                root._pressedArea = "main";
                root.setGroupClickIndex();
            }
            onReleased: mouse => {
                root.down = false;
                if (mouse.button !== Qt.LeftButton)
                    return;
                if (root.editMode) {
                    root.toggleEnabledRequested();
                    return;
                }
                if (root.isUnused)
                    return;
                if (root.suppressRelease) {
                    root.suppressRelease = false;
                    return;
                }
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
                if (wheel.accepted)
                    root.wheelMoved(wheel.angleDelta.y);
            }
        }
    }

    Rectangle {
        visible: root.editMode && !root.isUnused
        z: 6
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: M3Tokens.dp(6)
        width: M3Tokens.dp(18)
        height: width
        radius: width / 2
        color: M3Tokens.color.m3primaryContainer

        MaterialSymbol {
            anchors.centerIn: parent
            text: "remove"
            iconSize: M3Tokens.dp(12)
            fill: 1
            color: M3Tokens.color.m3onPrimaryContainer
        }
    }

    PopupToolTip {
        extraVisibleCondition: root.tooltipText.length > 0 && (leftMouse.containsMouse || rightMouse.containsMouse || mainMouse.containsMouse)
        text: root.tooltipText
    }
}
