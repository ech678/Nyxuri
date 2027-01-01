pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers

// 2. List / Split Details View
RowLayout {
    id: root

    property var entries: []
    property int currentIndex: -1
    property bool notesMode: false
    property bool detailsMode: false
    property bool available: true
    property string selectedEntryId: ""
    property bool keyboardNavActive: false
    property bool altHeld: false
    property bool actionRunning: false
    property string actionEntryId: ""
    property string actionState: "idle"
    property bool canPaste: true
    property bool canRestore: true
    property string actionError: ""
    property real _lastListPointerX: -1
    property real _lastListPointerY: -1
    readonly property real viewportMaskRadius: M3Tokens.shape.large
    readonly property real bottomSpacer: M3Tokens.shape.large + M3Tokens.spacing.small

    signal selectRequested(int idx)
    signal activateRequested(int idx, bool keepOpen, bool plainText, bool autoPaste)
    signal pinRequested(int idx)
    signal deleteRequested(int idx)
    signal contextMenuRequested(int idx, real sceneX, real sceneY)
    signal hoverIndexRequested(int idx)
    signal pointerMoved
    signal copyTextRequested(string value)
    signal routedKey(var event)

    function setCurrentIndex(idx: int): void {
        listView.currentIndex = idx;
    }

    function positionViewAtBeginning(): void {
        listView.positionViewAtBeginning();
    }

    anchors.fill: parent
    visible: !root.notesMode && root.available && root.entries.length > 0
    spacing: M3Tokens.spacing.medium

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: root.detailsMode ? 1 : 2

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
            spacing: M3Tokens.spacing.extraSmall
            model: root.entries
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 0
            preferredHighlightEnd: height
            footer: Item {
                width: listView.width
                height: root.bottomSpacer
            }

            ScrollBar.vertical: StyledScrollBar {}
            WheelScrollController {
                flickable: listView
            }

            highlight: Rectangle {
                radius: M3Tokens.shape.large
                color: M3Tokens.color.m3secondaryContainer
                y: listView.currentItem ? listView.currentItem.y : 0
                width: listView.width
                height: listView.currentItem ? listView.currentItem.height : 0
                visible: listView.currentItem !== null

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

            delegate: ClipboardItemCard {
                required property var modelData
                width: listView.width
                entry: modelData
                selected: ListView.isCurrentItem
                quickIndex: index + 1
                altHeld: root.altHeld
                compactMode: !root.detailsMode
                hoverEnabled: !root.keyboardNavActive
                actionRunning: root.actionRunning
                actionForThis: root.actionEntryId !== "" && root.actionEntryId === String(modelData?.id || "")
                actionState: root.actionState
                canPaste: root.canPaste
                onHoveredIndex: idx => root.hoverIndexRequested(idx)
                onClicked: keepOpen => {
                    root.selectRequested(index);
                    if (!root.detailsMode)
                        root.activateRequested(index, keepOpen, false, !keepOpen);
                }
                onDoubleClicked: keepOpen => {
                    root.selectRequested(index);
                    root.activateRequested(index, keepOpen, false, !keepOpen);
                }
                onPinClicked: root.pinRequested(index)
                onPasteClicked: {
                    root.selectRequested(index);
                    root.activateRequested(index, false, false, true);
                }
                onCopyClicked: {
                    root.selectRequested(index);
                    root.activateRequested(index, false, false, false);
                }
                onDeleteClicked: root.deleteRequested(index)
                onContextMenuRequested: (sx, sy) => root.contextMenuRequested(index, sx, sy)
            }
        }

        HoverHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onPointChanged: {
                const p = point.position;
                if (Math.abs(p.x - root._lastListPointerX) > 1.5 || Math.abs(p.y - root._lastListPointerY) > 1.5) {
                    root._lastListPointerX = p.x;
                    root._lastListPointerY = p.y;
                    root.pointerMoved();
                }
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1.25
        visible: root.detailsMode && root.available && root.entries.length > 0
        active: visible

        sourceComponent: ClipboardPreviewPane {
            entryId: root.selectedEntryId
            canRestore: root.canRestore
            canPaste: root.canPaste
            actionRunning: root.actionRunning
            actionError: root.actionError || (ClipboardService.lastActionError ? ClipboardService.lastActionError.message : "")
            onPasteRequested: plainText => root.activateRequested(root.currentIndex, false, plainText, true)
            onRestoreRequested: plainText => root.activateRequested(root.currentIndex, false, plainText, false)
            onPinRequested: root.pinRequested(root.currentIndex)
            onCopyTextRequested: value => root.copyTextRequested(value)
            onRoutedKey: event => root.routedKey(event)
        }
    }
}
