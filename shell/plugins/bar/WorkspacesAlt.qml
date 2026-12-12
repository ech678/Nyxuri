pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.commons
import qs.ui
import qs.services
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Alternate indicator renderers for Workspaces:
// - pills (Noctalia v5 expandable active pill + circular inactive badges)
// - gnome / dots / ticks (compact indicators)
Item {
    id: root

    required property var host
    required property var model

    readonly property string style: root.host.style
    readonly property bool isPills: root.style === "pills"
    readonly property bool vertical: root.host.vertical
    readonly property real slot: root.host.slotLength
    readonly property int count: root.model.shownCount
    readonly property bool hovering: root.host.containsMouse
    readonly property color activeColor: root.host.activeIndicatorColor
    readonly property color occupiedColor: {
        if (root.host.occupiedColorMode === "none")
            return "transparent";
        if (root.host.occupiedColorMode === "custom")
            return BarWidgetDefaults.option("workspaces", root.host.widgetEntry, "occupiedCustomColor");
        if (root.host.occupiedColorMode === "secondary")
            return Appearance.m3colors.m3secondary;
        if (root.host.occupiedColorMode === "secondaryContainer")
            return Appearance.m3colors.m3secondaryContainer;
        return root.isPills ? Appearance.colors.colLayer2 : (root.host.contentColorOverridden ? root.host.contentColor : Appearance.colors.colOnLayer1);
    }
    readonly property color emptyColor: {
        if (root.host.emptyColorMode === "none")
            return "transparent";
        if (root.host.emptyColorMode === "custom")
            return root.host.emptyCustomColor;
        if (root.host.emptyColorMode === "secondary")
            return ColorUtils.transparentize(Appearance.m3colors.m3secondary, 0.45);
        if (root.host.emptyColorMode === "secondaryContainer")
            return ColorUtils.transparentize(Appearance.m3colors.m3secondaryContainer, 0.45);
        return root.isPills ? ColorUtils.transparentize(Appearance.colors.colLayer2, 0.55) : (root.host.contentColorOverridden ? Qt.alpha(root.host.contentColor, 0.35) : Appearance.colors.colOnLayer1Inactive);
    }

    readonly property real gnomeExtra: root.style === "gnome" ? 16 : 0
    readonly property real pillBaseSize: Math.max(12, Math.round(root.host.barCapsuleCross * root.host.pillSize))
    readonly property real pillSpacing: 4

    implicitWidth: {
        if (root.isPills)
            return root.vertical ? root.host.barCapsuleCross : Math.max(0, pillsRow.implicitWidth);
        return root.vertical ? root.host.barCapsuleCross : root.count * root.slot + root.gnomeExtra;
    }
    implicitHeight: {
        if (root.isPills)
            return root.vertical ? Math.max(0, pillsRow.implicitHeight) : root.host.barCapsuleCross;
        return root.vertical ? root.count * root.slot + root.gnomeExtra : root.host.barCapsuleCross;
    }

    function indexAt(position) {
        if (root.isPills) {
            let cursor = 0;
            for (let i = 0; i < pillsRepeater.count; i += 1) {
                const item = pillsRepeater.itemAt(i);
                const len = item ? (root.vertical ? item.height : item.width) : root.pillBaseSize;
                if (position <= cursor + len + root.pillSpacing * 0.5)
                    return i;
                cursor += len + root.pillSpacing;
            }
            return Math.max(0, pillsRepeater.count - 1);
        }
        if (root.gnomeExtra === 0)
            return Math.floor(position / root.slot);
        const active = root.host.workspaceIndexInGroup;
        const activeEnd = (active + 1) * root.slot + root.gnomeExtra;
        if (position < active * root.slot)
            return Math.floor(position / root.slot);
        if (position < activeEnd)
            return active;
        return active + 1 + Math.floor((position - activeEnd) / root.slot);
    }

    function occupied(index) {
        return root.model.occupied[index] && root.model.getWorkspaceIdAt(index) !== root.model.fakeWorkspace;
    }

    // Noctalia v5 Pills renderer: active elongated pill + circular/rounded slots.
    GridLayout {
        id: pillsRow
        visible: root.isPills
        anchors.centerIn: parent
        columns: root.vertical ? 1 : Math.max(1, root.count)
        rows: root.vertical ? Math.max(1, root.count) : 1
        flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        columnSpacing: root.pillSpacing
        rowSpacing: root.pillSpacing

        Repeater {
            id: pillsRepeater
            model: root.isPills ? root.count : 0

            delegate: Rectangle {
                id: wsPill
                required property int index

                readonly property int wsId: root.model.getWorkspaceIdAt(index)
                readonly property var wsObj: root.model.workspaceForNumber(wsId)
                readonly property bool isActive: index === root.host.workspaceIndexInGroup
                readonly property bool isOccupied: root.occupied(index)
                readonly property bool isHovered: root.hovering && root.host.hoverIndex === index
                readonly property string numStr: String(root.host.numberMap[wsId - 1] || wsId)
                readonly property var bigWin: root.model.biggestWindow[index] ?? null
                readonly property string appIconSource: (root.host.showAppIcons && bigWin) ? ApplicationService.iconSource(bigWin.appId ?? bigWin.app_id ?? "") : ""
                readonly property string displayText: {
                    const lm = root.host.labelMode;
                    if (lm === "none")
                        return "";
                    if (root.host.labelsOnlyWhenOccupied && !isOccupied && !isActive)
                        return "";
                    if (lm === "name")
                        return (wsObj && wsObj.name) ? String(wsObj.name) : numStr;
                    if (lm === "index+name")
                        return (wsObj && wsObj.name) ? (numStr + " " + String(wsObj.name)) : numStr;
                    return numStr;
                }
                readonly property real iconPx: Math.max(10, Math.round(root.pillBaseSize * root.host.configuredIconScale * BarScale.iconFor(root.host.widgetBar, root.host.widgetEntry)))
                readonly property real contentLen: pillInner.implicitWidth + (displayText !== "" || appIconSource !== "" ? 10 : 0)
                readonly property real targetLen: isActive ? Math.max(Math.round(root.pillBaseSize * root.host.activePillSize), contentLen) : Math.max(Math.round(root.pillBaseSize * root.host.inactivePillSize), (root.host.labelMode !== "index" && displayText !== "") || appIconSource !== "" ? contentLen : 0)

                readonly property color baseFill: isActive ? root.activeColor : (isOccupied ? root.occupiedColor : root.emptyColor)
                color: isHovered && !isActive ? ColorUtils.mix(baseFill === "transparent" ? Appearance.colors.colLayer2 : baseFill, Appearance.colors.colPrimary, 0.25) : baseFill
                border.width: (!isActive && root.occupiedColor === "transparent" && isOccupied) ? 1 : 0
                border.color: Appearance.colors.colOutlineVariant
                radius: Math.min(width, height) / 2

                implicitWidth: root.vertical ? root.pillBaseSize : Math.max(root.pillBaseSize, targetLen)
                implicitHeight: root.vertical ? Math.max(root.pillBaseSize, targetLen) : root.pillBaseSize

                Behavior on implicitWidth {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }
                Behavior on implicitHeight {
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                    }
                }

                Row {
                    id: pillInner
                    anchors.centerIn: parent
                    spacing: 4

                    StyledText {
                        visible: wsPill.displayText !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: wsPill.displayText
                        font.pixelSize: Math.max(9, Math.round(root.pillBaseSize * 0.58 * BarScale.fontFor(root.host.widgetBar, root.host.widgetEntry)))
                        font.family: BarScale.fontFamilyFor(root.host.widgetBar, root.host.widgetEntry)
                        font.weight: BarScale.fontWeightFor(root.host.widgetBar, root.host.widgetEntry, wsPill.isActive ? Font.DemiBold : Font.Medium)
                        color: {
                            const refBg = wsPill.baseFill === "transparent" ? Appearance.colors.colLayer1 : wsPill.baseFill;
                            const prefInk = wsPill.isActive ? Appearance.m3colors.m3onPrimary : (root.host.occupiedColorMode === "secondary" && wsPill.isOccupied ? Appearance.m3colors.m3onSecondary : Appearance.colors.colOnLayer1);
                            return ColorUtils.ensureReadable(prefInk, refBg, 4.5);
                        }
                    }

                    IconImage {
                        id: pillAppIcon
                        visible: wsPill.appIconSource !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: wsPill.iconPx
                        source: wsPill.appIconSource
                    }
                }
            }
        }
    }

    // Legacy compact modes: gnome / dots / ticks.
    Repeater {
        model: root.isPills ? 0 : root.count

        delegate: Item {
            id: cell

            required property int index
            readonly property bool active: cell.index === root.host.workspaceIndexInGroup
            readonly property bool isOccupied: root.occupied(cell.index)
            readonly property bool hovered: root.hovering && root.host.hoverIndex === cell.index
            readonly property color tone: cell.active ? root.activeColor : (cell.isOccupied ? root.occupiedColor : root.emptyColor)

            property real cellStart: cell.index * root.slot + (cell.index > root.host.workspaceIndexInGroup ? root.gnomeExtra : 0)
            property real cellLength: root.slot + (cell.active ? root.gnomeExtra : 0)

            Behavior on cellStart {
                enabled: root.style === "gnome"
                NumberAnimation {
                    duration: 340
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.8
                }
            }
            Behavior on cellLength {
                enabled: root.style === "gnome"
                NumberAnimation {
                    duration: 340
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.8
                }
            }

            x: root.vertical ? 0 : cell.cellStart
            y: root.vertical ? cell.cellStart : 0
            width: root.vertical ? root.host.barCapsuleCross : cell.cellLength
            height: root.vertical ? cell.cellLength : root.host.barCapsuleCross

            // gnome
            Rectangle {
                visible: root.style === "gnome"
                anchors.centerIn: parent
                width: root.vertical ? 10 : Math.max(10, cell.width - 6)
                height: root.vertical ? Math.max(10, cell.height - 6) : 10
                radius: 5
                color: cell.tone
                opacity: cell.active ? 1 : (cell.isOccupied ? 0.72 : (cell.hovered ? 0.65 : 0.4))

                Behavior on color {
                    ColorAnimation {
                        duration: 180
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 150
                    }
                }
            }

            // ticks
            Rectangle {
                visible: root.style === "ticks"
                anchors.centerIn: parent

                readonly property real longSide: (cell.active ? 22 : cell.isOccupied ? 14 : 8) + (cell.hovered ? 4 : 0)

                width: root.vertical ? longSide : (cell.active ? 4 : 3)
                height: root.vertical ? (cell.active ? 4 : 3) : longSide
                radius: Math.min(width, height) / 2
                color: cell.tone
                opacity: cell.active ? 1 : (cell.isOccupied ? 0.75 : (cell.hovered ? 0.7 : 0.42))

                Behavior on width {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: 160
                    }
                }
            }

            // dots fallback
            Circle {
                visible: root.style === "dots"
                anchors.centerIn: parent
                property real popScale: cell.hovered && !cell.active ? 1.4 : 1
                diameter: (cell.active ? 10 : (cell.isOccupied ? 7 : 5)) * popScale
                color: cell.active ? "transparent" : cell.tone
                opacity: cell.active ? 0 : (cell.isOccupied ? 0.8 : (cell.hovered ? 0.85 : 0.45))

                Behavior on popScale {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on diameter {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    Loader {
        active: root.style === "dots"
        anchors.fill: parent

        sourceComponent: Item {
            id: blobLayer
            readonly property real blobSize: 12
            property real pop: 1
            property var pair: AnimatedTabIndexPair {
                index: root.host.workspaceIndexInGroup
            }
            readonly property real start: Math.min(pair.idx1, pair.idx2)
            readonly property real span: Math.abs(pair.idx1 - pair.idx2)
            readonly property real squash: 1 - 0.3 * Math.min(1, blobLayer.span / 1.5)

            onSpanChanged: {
                if (blobLayer.span > 0.01) {
                    blobLayer.pop = 1.16;
                    popBack.restart();
                }
            }

            Timer {
                id: popBack
                interval: 180
                onTriggered: blobLayer.pop = 1
            }

            Behavior on pop {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                readonly property real length: (blobLayer.span * root.slot + blobLayer.blobSize) * (blobLayer.span > 0.05 ? 1 : blobLayer.pop)
                readonly property real thickness: blobLayer.blobSize * blobLayer.squash * (blobLayer.span > 0.05 ? 1 : blobLayer.pop)
                readonly property real offset: blobLayer.start * root.slot + (root.slot - blobLayer.blobSize) / 2 - (length - (blobLayer.span * root.slot + blobLayer.blobSize)) / 2

                x: root.vertical ? (blobLayer.width - thickness) / 2 : offset
                y: root.vertical ? offset : (blobLayer.height - thickness) / 2
                width: root.vertical ? thickness : length
                height: root.vertical ? length : thickness
                radius: Math.min(width, height) / 2
                color: root.activeColor
            }
        }
    }
}
