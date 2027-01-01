pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import ".."
import qs.ui.m3 as M3
import qs.ui.containers

// Fork & Trim from references/caelestia/modules/launcher/AppList.qml
// Authentic Caelestia fluid tracking highlight (8% m3onSurface) + spring transitions + keyboard/mouse harmony.
Item {
    id: root

    required property var results
    required property int selectedIndex
    property string query: ""
    property bool fileMode: false
    property bool commandList: false
    property bool unifiedSearch: false
    property bool controlHeld: false
    property bool keyboardNavActive: false
    property bool _pointerSelecting: false
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0

    onSelectedIndexChanged: {
        if (!_pointerSelecting)
            keyboardNavActive = true;
    }

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)
    signal menuOpened
    signal menuClosed

    readonly property int count: listView.count

    ListView {
        id: listView
        anchors.fill: parent
        clip: true
        readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
        layer.enabled: root.visible && listView.maskRadius > 0
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: listView.width
                height: listView.height
                color: "white"
                antialiasing: true
                topLeftRadius: listView.maskRadius
                topRightRadius: listView.maskRadius
                bottomLeftRadius: listView.maskRadius
                bottomRightRadius: listView.maskRadius
            }
        }
        spacing: M3Tokens.spacing.small
        model: root.results
        currentIndex: root.selectedIndex
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        interactive: !LauncherState.externalDragActive
        preferredHighlightBegin: 0
        preferredHighlightEnd: height
        highlightRangeMode: ListView.ApplyRange
        highlightFollowsCurrentItem: false
        footer: Item {
            width: listView.width
            height: root.bottomSpacer
        }

        ScrollBar.vertical: StyledScrollBar {}
        WheelScrollController {
            flickable: listView
        }

        // Authentic Caelestia fluid tracking highlight (m3onSurface @ 8%)
        highlight: Rectangle {
            radius: root.viewportMaskRadius
            color: M3Tokens.color.m3onSurface
            opacity: M3Tokens.stateOpacity.hover
            y: listView.currentItem ? listView.currentItem.y : 0
            width: listView.width
            height: listView.currentItem ? listView.currentItem.height : 0
            visible: listView.currentItem !== null && root.selectedIndex >= 0

            Behavior on y {
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }

            Behavior on height {
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }
        }

        add: Transition {
            M3.EffectsAnim {
                speed: M3Motion.normal
                property: "opacity"
                from: 0
                to: 1
            }
        }

        displaced: Transition {
            M3.SpatialAnim {
                speed: M3Motion.fast
                property: "y"
            }
        }

        delegate: ExpressiveListItem {
            width: listView.width
            itemRadius: root.viewportMaskRadius
            selected: index === root.selectedIndex
            query: root.query
            fileMode: root.fileMode
            commandList: root.commandList
            unifiedSearch: root.unifiedSearch
            controlHeld: root.controlHeld
            hoverEnabled: !root.keyboardNavActive
            onSelectionRequested: idx => {
                root._pointerSelecting = true;
                root.keyboardNavActive = false;
                root.selectionRequested(idx);
                root._pointerSelecting = false;
            }
            onActivationRequested: idx => root.activationRequested(idx)
            onRevealRequested: idx => root.revealRequested(idx)
            onMenuOpened: root.menuOpened()
            onMenuClosed: root.menuClosed()
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: root.keyboardNavActive
        onPositionChanged: root.keyboardNavActive = false
    }
}
