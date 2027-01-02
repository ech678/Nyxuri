// Fork & Trim from:
//   - references/QmlMaterial/example/compositions/QuickTile.qml (MIT) — monolithic pill + inner icon box
//   - references/dux-shell/quickshell/Modules/ControlCenter/Widgets/CcTile.qml — settled first-frame morph guard
//   - references/end4-pC/modules/ii/sidebarRight/quickToggles/androidStyle/AndroidQuickToggleButton.qml — drag reorder & arc resize handle
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

Item {
    id: root

    readonly property bool materialQuickToggleButton: true
    property string toggleType: ""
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
    property bool frameless: false
    property real collapsedSize: M3Tokens.dp(68)
    property real expandedWidth: -1
    property real baseCellWidth: collapsedSize
    property real baseCellHeight: collapsedSize
    property real cellSpacing: M3Tokens.spacing.small
    property int cellSize: expanded ? 2 : 1
    property real padding: 0
    property var gridRef: null
    property var dropIndicatorRef: null

    property var parentGroup: root.parent
    readonly property int indexInParent: parentGroup && parentGroup.indexOfButton ? parentGroup.indexOfButton(root) : -1
    readonly property int clickIndex: parentGroup && parentGroup.clickIndex !== undefined ? parentGroup.clickIndex : -1
    readonly property bool isAtSide: indexInParent === 0 || (parentGroup && indexInParent === parentGroup.childrenCount - 1)
    readonly property bool dualTarget: root.expanded && root.hasAltAction && !root.editMode
    readonly property bool filledTile: root.toggled && !root.dualTarget && !root.isUnused
    readonly property bool effectiveAvailable: root.available || root.editMode

    property bool settled: false
    property bool down: false
    property bool suppressRelease: false
    property string _pressedArea: ""
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    property bool settlePending: false
    property point settleScenePos: Qt.point(0, 0)
    property bool isDragging: false

    readonly property real innerPad: M3Tokens.padding.small
    readonly property real iconBoxSize: Math.max(M3Tokens.dp(32), root.baseHeight - root.innerPad * 2)
    readonly property real baseWidth: (root.expanded && root.expandedWidth > 0) ? root.expandedWidth : (root.baseCellWidth * root.cellSize + root.cellSpacing * (root.cellSize - 1))
    readonly property real baseHeight: root.baseCellHeight
    readonly property real clickedWidth: root.baseWidth + (root.isAtSide ? M3Tokens.dp(8) : M3Tokens.dp(14))
    readonly property real clickedHeight: root.baseHeight
    readonly property bool morphs: root.settled && M3Motion.activeFor(root)

    // Strict M3E optical concentricity (inner = outer - innerPad):
    //   Dual-target 68dp/8dp pad: off 34/26 (pill/circle), on 24/16 (large+pad / large), body pressed 16/8.
    //   Single-target: off 34 (pill/circle), on 20 (largeIncreased), pressed 12 (medium).
    readonly property real bodyRestingRadius: {
        if (root.dualTarget)
            return root.toggled && root.available ? (M3Tokens.shape.large + root.innerPad) : (root.baseHeight / 2);
        return root.toggled && root.available && !root.isUnused ? M3Tokens.shape.largeIncreased : (root.baseHeight / 2);
    }
    readonly property real bodyPressedRadius: root.dualTarget ? M3Tokens.shape.large : M3Tokens.shape.medium
    readonly property real bodyRadius: (root.down && root._pressedArea === "main") ? root.bodyPressedRadius : root.bodyRestingRadius

    readonly property real iconBoxRestingRadius: {
        if (root.toggled && root.available)
            return M3Tokens.innerRadius(root.bodyRadius, root.innerPad);
        return root.iconBoxSize / 2;
    }
    readonly property real iconBoxRadius: (root.down && root._pressedArea === "icon") ? M3Tokens.shape.small : root.iconBoxRestingRadius

    // Official M3E color roles (From M3; no hardcoded alpha hover mixes)
    // Recessed well styling on frosted/tonal sheet (matches Android 16 Desktop ref):
    //   Inactive tiles sink gently into the sheet; active tiles pop in primary.
    readonly property bool darkMode: Appearance.m3colors.darkmode
    readonly property color bodyColor: {
        if (root.isUnused && root.editMode)
            return "transparent";
        if (!root.available && !root.editMode)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer);
        if (root.filledTile)
            return M3Tokens.color.m3primary;
        return root.darkMode ? Qt.alpha(M3Tokens.color.m3scrim, 0.30) : Qt.alpha(M3Tokens.color.m3onSurface, 0.05);
    }
    readonly property color iconBoxColor: {
        if (!root.available && !root.editMode)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContainer);
        if (root.toggled)
            return M3Tokens.color.m3primary;
        return root.darkMode ? Qt.alpha(M3Tokens.color.m3scrim, 0.24) : Qt.alpha(M3Tokens.color.m3onSurface, 0.06);
    }
    readonly property color contentColor: {
        if (!root.available && !root.editMode)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        return root.filledTile ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface;
    }
    readonly property color secondaryContentColor: {
        if (!root.available && !root.editMode)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        return root.filledTile ? Qt.alpha(M3Tokens.color.m3onPrimary, 0.85) : M3Tokens.color.m3onSurfaceVariant;
    }
    readonly property color iconColor: {
        if (!root.available && !root.editMode)
            return Qt.alpha(M3Tokens.color.m3onSurface, M3Tokens.stateOpacity.disabledContent);
        if (root.dualTarget)
            return root.toggled ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface;
        if (root.isUnused && root.editMode)
            return M3Tokens.color.m3primary;
        return root.contentColor;
    }

    signal triggered
    signal altTriggered
    signal toggleEnabledRequested
    signal wheelMoved(int delta)
    signal swapRequested(string fromType, string toType)
    signal sizeRequested(string type, int newSize)

    function setGroupClickIndex() {
        if (root.parentGroup && root.parentGroup.clickIndex !== undefined)
            root.parentGroup.clickIndex = root.indexInParent;
    }

    function setRowRaised(raised) {
        const row = root.parent && root.parent.parent ? root.parent.parent : null;
        if (row)
            row.z = raised ? 100 : 0;
    }

    function applySettle() {
        if (!root.settlePending)
            return;
        root.settlePending = false;
        const nowScene = root.mapToItem(null, 0, 0);
        const layoutX = nowScene.x - root.dragOffsetX;
        const layoutY = nowScene.y - root.dragOffsetY;
        root.dragOffsetX = root.settleScenePos.x - layoutX;
        root.dragOffsetY = root.settleScenePos.y - layoutY;
        settleAnim.restart();
    }

    Component.onCompleted: Qt.callLater(() => {
        root.settled = true;
    })
    onXChanged: root.applySettle()
    onYChanged: root.applySettle()

    Layout.fillWidth: !root.editMode && root.bounce && root.clickIndex >= 0 && root.indexInParent >= root.clickIndex - 1 && root.indexInParent <= root.clickIndex + 1
    Layout.fillHeight: !root.editMode && root.bounce && root.clickIndex >= 0 && root.indexInParent >= root.clickIndex - 1 && root.indexInParent <= root.clickIndex + 1
    implicitWidth: root.down && root.bounce && !root.editMode ? root.clickedWidth : root.baseWidth
    implicitHeight: root.down && root.bounce && !root.editMode ? root.clickedHeight : root.baseHeight
    enabled: root.effectiveAvailable
    z: root.isDragging ? 50 : 0
    Accessible.role: (root.dualTarget || root.isUnused) ? Accessible.Button : Accessible.CheckBox
    Accessible.checkable: !root.dualTarget && !root.isUnused
    Accessible.checked: root.toggled
    Accessible.name: root.title
    Accessible.description: root.subtitle

    transform: Translate {
        x: root.dragOffsetX
        y: root.dragOffsetY
    }

    ParallelAnimation {
        id: settleAnim

        M3.SpatialAnim {
            target: root
            property: "dragOffsetX"
            to: 0
            speed: M3Motion.fast
        }
        M3.SpatialAnim {
            target: root
            property: "dragOffsetY"
            to: 0
            speed: M3Motion.fast
        }
        onFinished: root.setRowRaised(false)
    }

    Timer {
        id: settleFallbackTimer

        interval: 60
        onTriggered: {
            if (root.settlePending) {
                root.settlePending = false;
                settleAnim.restart();
            }
        }
    }

    Behavior on implicitWidth {
        enabled: root.morphs && !root.editMode
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }
    Behavior on implicitHeight {
        enabled: root.morphs && !root.editMode
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    M3.Elevation {
        anchors.fill: tileSurface
        visible: root.frameless && !root.isUnused
        level: root.isDragging ? 3 : 1
        radius: tileSurface.radius
    }

    M3.Surface {
        id: tileSurface

        anchors.fill: parent
        radius: root.bodyRadius
        surfaceColor: root.bodyColor
        tonalElevation: 0
        animateRadius: root.morphs
        animateColor: root.morphs
        radiusAnimSpeed: M3Motion.fast
        colorAnimSpeed: M3Motion.fast
        border.width: root.isDragging ? 2 : (root.isUnused && root.editMode ? 1 : 0)
        border.color: root.isDragging ? M3Tokens.color.m3primary : (root.isUnused && root.editMode ? M3Tokens.color.m3outlineVariant : "transparent")
        antialiasing: true

        M3.StateLayer {
            anchors.fill: parent
            enabled: root.effectiveAvailable && !root.isDragging
            hovered: mainMouse.containsMouse && !root.isDragging
            pressed: root.down && root._pressedArea === "main"
            color: root.contentColor
            pressX: mainMouse.mouseX
            pressY: mainMouse.mouseY
        }

        // Body click / right-click / long-press handler
        MouseArea {
            id: mainMouse

            anchors.fill: parent
            z: 1
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: root.editMode && !root.isUnused ? (root.isDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor

            onPressed: mouse => {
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
                    if (root.isUnused)
                        root.toggleEnabledRequested();
                    return;
                }
                if (root.suppressRelease) {
                    root.suppressRelease = false;
                    return;
                }
                if (root.dualTarget)
                    root.altTriggered();
                else
                    root.triggered();
            }
            onCanceled: {
                if (root._pressedArea === "main")
                    root.down = false;
            }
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

        // Compact 1x1 icon
        MaterialSymbol {
            visible: !root.expanded
            z: 2
            anchors.centerIn: parent
            text: root.editMode && root.isUnused ? "add" : root.iconName
            iconSize: M3Tokens.size.iconM
            fill: root.toggled && root.available && !root.isUnused ? 1 : 0
            animateFill: true
            color: root.iconColor
        }

        // Expanded 2x1 layout (monolithic pill + embedded concentric iconBox for dual-target)
        Item {
            visible: root.expanded
            z: 2
            anchors.fill: parent
            anchors.margins: root.innerPad

            M3.Surface {
                id: iconBox

                visible: root.dualTarget
                width: root.iconBoxSize
                height: root.iconBoxSize
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                radius: root.iconBoxRadius
                surfaceColor: root.iconBoxColor
                tonalElevation: 0
                animateRadius: root.morphs
                animateColor: root.morphs
                radiusAnimSpeed: M3Motion.fast
                colorAnimSpeed: M3Motion.fast
                antialiasing: true

                M3.StateLayer {
                    anchors.fill: parent
                    hovered: iconMouse.containsMouse
                    pressed: root.down && root._pressedArea === "icon"
                    color: root.iconColor
                    pressX: iconMouse.mouseX
                    pressY: iconMouse.mouseY
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconName
                    iconSize: M3Tokens.size.iconM
                    fill: root.toggled && root.available ? 1 : 0
                    animateFill: true
                    color: root.iconColor
                }

                MouseArea {
                    id: iconMouse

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
                        root._pressedArea = "icon";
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
                        if (root._pressedArea === "icon")
                            root.down = false;
                    }
                    onPressAndHold: {
                        root.down = false;
                        root.suppressRelease = true;
                        root.altTriggered();
                    }
                }
            }

            // Single-target 2x1 bare icon (same optical slot as iconBox for horizontal rhythm)
            MaterialSymbol {
                visible: !root.dualTarget
                width: root.iconBoxSize
                height: root.iconBoxSize
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.iconName
                iconSize: M3Tokens.size.iconM
                fill: root.toggled && root.available ? 1 : 0
                animateFill: true
                color: root.iconColor
            }

            ColumnLayout {
                anchors.left: parent.left
                anchors.leftMargin: root.iconBoxSize + M3Tokens.spacing.small
                anchors.right: parent.right
                anchors.rightMargin: M3Tokens.padding.small
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "titleSmall"
                    emphasized: true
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
        }
    }

    // Edit mode drag-to-reorder (adapted from end4-pC AndroidQuickToggleButton)
    Item {
        id: editDragLayer

        visible: root.editMode && !root.isUnused
        z: 4
        anchors.fill: parent

        DragHandler {
            id: dragHandler

            target: null

            function collectSiblings() {
                const siblings = [];
                if (!root.gridRef)
                    return siblings;
                for (let r = 0; r < root.gridRef.children.length; r += 1) {
                    const row = root.gridRef.children[r];
                    if (!row || !row.visible || !row.children || row.children.length === 0)
                        continue;
                    const rowLayout = row.children[0];
                    if (!rowLayout || !rowLayout.children)
                        continue;
                    for (let c = 0; c < rowLayout.children.length; c += 1) {
                        const sib = rowLayout.children[c];
                        if (!sib || !sib.visible || !sib.materialQuickToggleButton || !sib.toggleType || sib.isUnused)
                            continue;
                        siblings.push(sib);
                    }
                }
                return siblings;
            }

            function findNearest(sceneX, sceneY) {
                const siblings = collectSiblings();
                let nearest = null;
                let minDist = Infinity;
                for (let i = 0; i < siblings.length; i += 1) {
                    const sib = siblings[i];
                    if (sib.toggleType === root.toggleType)
                        continue;
                    const center = sib.mapToItem(null, sib.width / 2, sib.height / 2);
                    const dx = sceneX - center.x;
                    const dy = sceneY - center.y;
                    const dist = Math.sqrt(dx * dx + dy * dy);
                    if (dist < minDist) {
                        minDist = dist;
                        nearest = sib;
                    }
                }
                return nearest;
            }

            onActiveChanged: {
                root.isDragging = active;
                if (active) {
                    settleAnim.stop();
                    root.settlePending = false;
                    root.setRowRaised(true);
                    return;
                }
                if (root.dropIndicatorRef)
                    root.dropIndicatorRef.visible = false;
                const nearest = findNearest(centroid.scenePosition.x, centroid.scenePosition.y);
                root.settleScenePos = root.mapToItem(null, 0, 0);
                root.settlePending = true;
                if (nearest)
                    root.swapRequested(root.toggleType, nearest.toggleType);
                settleFallbackTimer.restart();
            }

            onCentroidChanged: {
                if (!active)
                    return;
                root.dragOffsetX = centroid.scenePosition.x - centroid.scenePressPosition.x;
                root.dragOffsetY = centroid.scenePosition.y - centroid.scenePressPosition.y;
                if (!root.dropIndicatorRef || !root.dropIndicatorRef.parent)
                    return;
                const nearest = findNearest(centroid.scenePosition.x, centroid.scenePosition.y);
                if (nearest) {
                    const pos = nearest.mapToItem(root.dropIndicatorRef.parent, 0, 0);
                    root.dropIndicatorRef.x = pos.x;
                    root.dropIndicatorRef.y = pos.y;
                    root.dropIndicatorRef.width = nearest.width;
                    root.dropIndicatorRef.height = nearest.height;
                    root.dropIndicatorRef.radius = nearest.bodyRadius;
                    root.dropIndicatorRef.visible = true;
                } else {
                    root.dropIndicatorRef.visible = false;
                }
            }
        }
    }

    // Edit mode remove badge (top-right, optically nested inside pill/square corner)
    M3.Surface {
        id: removeBadge

        readonly property real badgeMargin: Math.max(M3Tokens.dp(4), Math.round(root.bodyRadius * 0.25))

        visible: root.editMode && !root.isUnused
        z: 10
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: removeBadge.badgeMargin
        anchors.rightMargin: removeBadge.badgeMargin
        width: M3Tokens.dp(20)
        height: width
        radius: width / 2
        surfaceColor: M3Tokens.color.m3primaryContainer
        animateRadius: false
        animateColor: false

        MaterialSymbol {
            anchors.centerIn: parent
            text: "remove"
            iconSize: M3Tokens.dp(12)
            fill: 1
            color: M3Tokens.color.m3onPrimaryContainer
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -M3Tokens.dp(4)
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggleEnabledRequested()
        }
    }

    // Edit mode curved corner resize handle (bottom-right, adapted from end4-pC)
    Item {
        id: resizeHandle

        visible: root.editMode && !root.isUnused
        z: 10
        width: M3Tokens.dp(28)
        height: M3Tokens.dp(28)

        readonly property real cornerR: Math.max(M3Tokens.dp(8), Math.min(root.bodyRadius, root.height / 2, root.width / 2))
        readonly property real arcR: cornerR + M3Tokens.dp(1.5)
        x: root.width - cornerR + arcR * 0.7071 - width / 2
        y: root.height - cornerR + arcR * 0.7071 - height / 2

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: M3Tokens.dp(2)
                strokeColor: (resizeMouse.pressed || resizeMouse.containsMouse) ? M3Tokens.color.m3primary : Qt.alpha(M3Tokens.color.m3onSurfaceVariant, 0.55)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: resizeHandle.width / 2 - resizeHandle.arcR * 0.7071
                    centerY: resizeHandle.height / 2 - resizeHandle.arcR * 0.7071
                    radiusX: resizeHandle.arcR
                    radiusY: resizeHandle.arcR
                    startAngle: 25
                    sweepAngle: 40
                }
            }
        }

        MouseArea {
            id: resizeMouse

            property real pressSceneX: 0
            property int pressSize: 1
            property bool dragged: false

            anchors.fill: parent
            anchors.margins: -M3Tokens.dp(4)
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor

            onPressed: event => {
                const scene = resizeHandle.mapToItem(null, event.x, event.y);
                pressSceneX = scene.x;
                pressSize = root.cellSize;
                dragged = false;
            }
            onPositionChanged: event => {
                if (!pressed)
                    return;
                const scene = resizeHandle.mapToItem(null, event.x, event.y);
                const dx = scene.x - pressSceneX;
                if (Math.abs(dx) > M3Tokens.dp(10))
                    dragged = true;
                const steps = Math.round(dx / Math.max(1, root.baseCellWidth));
                const nextSize = Math.max(1, Math.min(2, pressSize + steps));
                if (nextSize !== root.cellSize)
                    root.sizeRequested(root.toggleType, nextSize);
            }
            onReleased: {
                if (!dragged)
                    root.sizeRequested(root.toggleType, root.cellSize === 2 ? 1 : 2);
            }
        }
    }

    PopupToolTip {
        extraVisibleCondition: root.tooltipText.length > 0 && !root.isDragging && !root.expanded && (mainMouse.containsMouse || iconMouse.containsMouse)
        text: root.tooltipText
    }
}
