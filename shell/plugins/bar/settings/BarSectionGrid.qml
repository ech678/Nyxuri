// Fork & Trim: noctalia-legacy-v4 Widgets/NSectionEditor.qml
// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences
import qs.ui.legacy

// 3-section module editor supporting top-level atomic widgets and 1-level
// reversible capsuleGroups. No legacy "Split all" banner.
Item {
    id: root

    required property var widgetCatalog
    property var dragCoordinator: null

    signal addRequested(string zone, string targetGroupUid)
    signal configureRequested(string uid)
    signal groupEditorRequested(string groupUid)

    readonly property bool horizontalBar: PersonalizationConfig.barPosition === "top" || PersonalizationConfig.barPosition === "bottom"

    function dropTargetAt(overlay, overlayX, overlayY, draggingWidgetId): var {
        const allowGroupDrop = draggingWidgetId !== "capsuleGroup" && draggingWidgetId !== "island";
        for (let i = 0; i < zoneBoxesRepeater.count; i += 1) {
            const box = zoneBoxesRepeater.itemAt(i);
            if (!box)
                continue;
            if (allowGroupDrop) {
                const grpHit = box.groupDropAt(overlay, overlayX, overlayY);
                if (grpHit)
                    return grpHit;
            }
            const pt = box.mapFromItem(overlay, overlayX, overlayY);
            if (pt.x >= 0 && pt.x <= box.width && pt.y >= 0 && pt.y <= box.height)
                return {
                    zone: box.zoneName,
                    index: box.zoneDropIndex(overlay, overlayX, overlayY),
                    groupUid: ""
                };
        }
        return null;
    }

    implicitHeight: gridColumn.implicitHeight

    ColumnLayout {
        id: gridColumn
        width: parent.width
        spacing: NexusStyle.padding.small

        Repeater {
            id: zoneBoxesRepeater
            model: [
                {
                    zone: "left",
                    icon: root.horizontalBar ? "align_horizontal_left" : "align_vertical_top",
                    title: root.horizontalBar ? I18n.tr("Left section") : I18n.tr("Top section"),
                    entries: PersonalizationConfig.barLayoutEntriesLeft,
                    overflowAxis: PersonalizationConfig.barAxes.leftOverflowMode
                },
                {
                    zone: "middle",
                    icon: "align_horizontal_center",
                    title: I18n.tr("Center section"),
                    entries: PersonalizationConfig.barLayoutEntriesMiddle,
                    overflowAxis: PersonalizationConfig.barAxes.middleOverflowMode
                },
                {
                    zone: "right",
                    icon: root.horizontalBar ? "align_horizontal_right" : "align_vertical_bottom",
                    title: root.horizontalBar ? I18n.tr("Right section") : I18n.tr("Bottom section"),
                    entries: PersonalizationConfig.barLayoutEntriesRight,
                    overflowAxis: PersonalizationConfig.barAxes.rightOverflowMode
                }
            ]

            delegate: ConnectedRect {
                id: zoneBox
                required property var modelData
                readonly property string zoneName: modelData.zone
                readonly property var zoneEntries: modelData.entries || []
                readonly property bool dragHover: !!(root.dragCoordinator && root.dragCoordinator.active && root.dragCoordinator.targetZone === zoneBox.zoneName && root.dragCoordinator.targetGroupUid === "")
                readonly property string overflowMode: String(modelData.overflowAxis || "auto")

                function zoneDropIndex(overlay, overlayX, overlayY): int {
                    let index = zoneEntries.length;
                    let best = Infinity;
                    for (let k = 0; k < entriesRepeater.count; k += 1) {
                        const item = entriesRepeater.itemAt(k);
                        if (!item)
                            continue;
                        const center = item.mapToItem(overlay, item.width / 2, item.height / 2);
                        const dx = overlayX - center.x;
                        const dy = overlayY - center.y;
                        const dist = dx * dx + dy * dy;
                        if (dist < best) {
                            best = dist;
                            const before = overlayY < center.y - item.height / 2 + 4 || (overlayY <= center.y + item.height / 2 && overlayX < center.x);
                            index = before ? k : k + 1;
                        }
                    }
                    return index;
                }

                function groupDropAt(overlay, overlayX, overlayY): var {
                    for (let k = 0; k < entriesRepeater.count; k += 1) {
                        const item = entriesRepeater.itemAt(k);
                        if (!item || !item.isCapsuleGroup)
                            continue;
                        const pt = item.mapFromItem(overlay, overlayX, overlayY);
                        if (pt.x >= 0 && pt.x <= item.width && pt.y >= 0 && pt.y <= item.height)
                            return {
                                zone: zoneBox.zoneName,
                                index: item.groupMemberDropIndex(overlay, overlayX, overlayY),
                                groupUid: item.entryUid
                            };
                    }
                    return null;
                }

                first: true
                last: true
                Layout.fillWidth: true
                implicitHeight: zoneInnerCol.implicitHeight + NexusStyle.padding.medium * 2
                height: implicitHeight
                color: dragHover ? Qt.alpha(Appearance.colors.colPrimary, 0.08) : Appearance.m3colors.m3surfaceContainerLow
                border.width: dragHover ? 1.5 : 1
                border.color: dragHover ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.45)

                ColumnLayout {
                    id: zoneInnerCol
                    anchors.fill: parent
                    anchors.margins: NexusStyle.padding.medium
                    spacing: NexusStyle.padding.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        MaterialSymbol {
                            text: zoneBox.modelData.icon
                            iconSize: NexusStyle.icon.small
                            color: Appearance.colors.colPrimary
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: zoneBox.modelData.title
                            color: Appearance.m3colors.m3onSurface
                            font.pixelSize: NexusStyle.font.titleSmall
                            font.weight: Font.DemiBold
                        }

                        IconButton {
                            iconName: zoneBox.overflowMode === "bar" ? "push_pin" : "more_horiz"
                            selected: zoneBox.overflowMode === "bar"
                            accessibleName: zoneBox.overflowMode === "bar" ? I18n.tr("Keep widgets pinned in bar") : I18n.tr("Allow overflow menu")
                            tooltipText: accessibleName
                            onClicked: PersonalizationConfig.setBarLaneOverflowMode(zoneBox.zoneName, zoneBox.overflowMode === "bar" ? "auto" : "bar")
                        }

                        IconButton {
                            iconName: "workspaces"
                            accessibleName: I18n.tr("New capsule group")
                            tooltipText: accessibleName
                            onClicked: {
                                const grpUid = PersonalizationConfig.createBarCapsuleGroup(zoneBox.zoneName, zoneBox.zoneEntries.length, []);
                                if (grpUid)
                                    root.groupEditorRequested(grpUid);
                            }
                        }

                        IconButton {
                            iconName: "add"
                            accessibleName: I18n.tr("Add widget")
                            tooltipText: accessibleName
                            onClicked: root.addRequested(zoneBox.zoneName, "")
                        }
                    }

                    GridLayout {
                        id: chipGrid
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: NexusStyle.padding.small
                        rowSpacing: NexusStyle.padding.small

                        Repeater {
                            id: entriesRepeater
                            model: zoneBox.zoneEntries

                            delegate: Item {
                                id: slotWrapper
                                required property var modelData
                                required property int index

                                readonly property string entryUid: modelData.uid
                                readonly property bool isCapsuleGroup: modelData.widgetId === "capsuleGroup"
                                readonly property var groupMembers: isCapsuleGroup ? PersonalizationConfig.capsuleMembers(modelData) : []
                                readonly property var meta: !isCapsuleGroup ? root.widgetCatalog.byId(modelData.widgetId) : null
                                readonly property bool enabledEntry: modelData.enabled !== false

                                function groupMemberDropIndex(overlay, overlayX, overlayY): int {
                                    let index = groupMembers.length;
                                    let best = Infinity;
                                    for (let k = 0; k < groupMembersRepeater.count; k += 1) {
                                        const chip = groupMembersRepeater.itemAt(k);
                                        if (!chip)
                                            continue;
                                        const center = chip.mapToItem(overlay, chip.width / 2, chip.height / 2);
                                        const dx = overlayX - center.x;
                                        const dy = overlayY - center.y;
                                        const dist = dx * dx + dy * dy;
                                        if (dist < best) {
                                            best = dist;
                                            const before = overlayY < center.y - chip.height / 2 + 4 || (overlayY <= center.y + chip.height / 2 && overlayX < center.x);
                                            index = before ? k : k + 1;
                                        }
                                    }
                                    return index;
                                }

                                Layout.fillWidth: true
                                Layout.columnSpan: slotWrapper.isCapsuleGroup ? 3 : 1
                                Layout.preferredWidth: slotWrapper.isCapsuleGroup ? -1 : 1
                                implicitHeight: slotWrapper.isCapsuleGroup ? groupCard.implicitHeight : singleChip.implicitHeight

                                // Capsule Group card (spanning 3 columns, reversible ungroup, editable members).
                                Rectangle {
                                    id: groupCard
                                    visible: slotWrapper.isCapsuleGroup
                                    width: parent.width
                                    implicitHeight: groupInnerCol.implicitHeight + NexusStyle.padding.small * 2
                                    radius: Appearance.rounding.normal
                                    readonly property bool groupDragHover: !!(root.dragCoordinator && root.dragCoordinator.active && root.dragCoordinator.targetGroupUid === slotWrapper.entryUid)
                                    color: groupDragHover ? Qt.alpha(Appearance.colors.colPrimary, 0.14) : Appearance.m3colors.m3surfaceContainer
                                    opacity: slotWrapper.enabledEntry ? 1.0 : 0.6
                                    border.width: groupDragHover ? 1.5 : 1
                                    border.color: groupDragHover ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.55)

                                    ColumnLayout {
                                        id: groupInnerCol
                                        anchors.fill: parent
                                        anchors.margins: NexusStyle.padding.small
                                        spacing: NexusStyle.padding.extraSmall

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            MaterialSymbol {
                                                text: "drag_indicator"
                                                iconSize: 15
                                                color: Appearance.m3colors.m3onSurfaceVariant
                                                opacity: 0.7

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.OpenHandCursor
                                                    preventStealing: true
                                                    onPressed: mouse => {
                                                        if (!root.dragCoordinator)
                                                            return;
                                                        const pt = mapToItem(null, mouse.x, mouse.y);
                                                        const gLabel = String(slotWrapper.modelData.overrides?.name || "") || I18n.tr("Capsule group");
                                                        root.dragCoordinator.beginDrag(slotWrapper.entryUid, "capsuleGroup", gLabel, "workspaces", zoneBox.zoneName, slotWrapper.index, pt, "");
                                                    }
                                                    onPositionChanged: mouse => {
                                                        if (root.dragCoordinator && root.dragCoordinator.active)
                                                            root.dragCoordinator.updateDrag(mapToItem(null, mouse.x, mouse.y));
                                                    }
                                                    onReleased: if (root.dragCoordinator)
                                                        root.dragCoordinator.finishDrag()
                                                    onCanceled: if (root.dragCoordinator)
                                                        root.dragCoordinator.cancelDrag()
                                                }
                                            }

                                            MaterialSymbol {
                                                text: "workspaces"
                                                iconSize: 16
                                                color: Appearance.colors.colPrimary
                                            }

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: (String(slotWrapper.modelData.overrides?.name || "") || I18n.tr("Capsule group")) + ` (${slotWrapper.groupMembers.length})`
                                                font.pixelSize: NexusStyle.font.bodySmall
                                                font.weight: Font.DemiBold
                                                color: Appearance.m3colors.m3onSurface
                                                elide: Text.ElideRight

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.groupEditorRequested(slotWrapper.entryUid)
                                                }
                                            }

                                            IconButton {
                                                iconName: "add"
                                                accessibleName: I18n.tr("Add widget to group")
                                                tooltipText: accessibleName
                                                onClicked: root.addRequested(zoneBox.zoneName, slotWrapper.entryUid)
                                            }

                                            IconButton {
                                                iconName: "call_split"
                                                accessibleName: I18n.tr("Ungroup capsule")
                                                tooltipText: accessibleName
                                                onClicked: PersonalizationConfig.ungroupBarCapsuleGroup(slotWrapper.entryUid)
                                            }

                                            IconButton {
                                                iconName: "tune"
                                                accessibleName: I18n.tr("Edit capsule group")
                                                tooltipText: accessibleName
                                                onClicked: root.groupEditorRequested(slotWrapper.entryUid)
                                            }

                                            IconButton {
                                                iconName: "close"
                                                accessibleName: I18n.tr("Remove capsule group")
                                                tooltipText: accessibleName
                                                onClicked: PersonalizationConfig.removeBarEntry(slotWrapper.entryUid)
                                            }
                                        }

                                        GridLayout {
                                            Layout.fillWidth: true
                                            columns: 3
                                            columnSpacing: NexusStyle.padding.small
                                            rowSpacing: NexusStyle.padding.small

                                            Repeater {
                                                id: groupMembersRepeater
                                                model: slotWrapper.groupMembers

                                                delegate: Rectangle {
                                                    id: memberChip
                                                    required property var modelData
                                                    required property int index

                                                    readonly property var mMeta: root.widgetCatalog.byId(modelData.widgetId)
                                                    readonly property bool mEnabled: modelData.enabled !== false

                                                    Layout.fillWidth: true
                                                    Layout.preferredWidth: 1
                                                    implicitHeight: 36
                                                    radius: Appearance.rounding.small
                                                    color: memberChip.mEnabled ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.m3colors.m3surfaceContainerLow
                                                    opacity: memberChip.mEnabled ? 1.0 : 0.6
                                                    border.width: memberMouse.containsMouse ? 1.5 : 1
                                                    border.color: memberMouse.containsMouse ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.35)

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 6
                                                        anchors.rightMargin: 4
                                                        spacing: 4

                                                        MaterialSymbol {
                                                            text: "drag_indicator"
                                                            iconSize: 14
                                                            color: Appearance.m3colors.m3onSurfaceVariant
                                                            opacity: 0.7

                                                            MouseArea {
                                                                anchors.fill: parent
                                                                cursorShape: Qt.OpenHandCursor
                                                                preventStealing: true
                                                                onPressed: mouse => {
                                                                    if (!root.dragCoordinator)
                                                                        return;
                                                                    const pt = mapToItem(null, mouse.x, mouse.y);
                                                                    root.dragCoordinator.beginDrag(memberChip.modelData.uid, memberChip.modelData.widgetId, root.widgetCatalog.displayName(memberChip.mMeta), memberChip.mMeta.icon || "widgets", zoneBox.zoneName, memberChip.index, pt, slotWrapper.entryUid);
                                                                }
                                                                onPositionChanged: mouse => {
                                                                    if (root.dragCoordinator && root.dragCoordinator.active)
                                                                        root.dragCoordinator.updateDrag(mapToItem(null, mouse.x, mouse.y));
                                                                }
                                                                onReleased: if (root.dragCoordinator)
                                                                    root.dragCoordinator.finishDrag()
                                                                onCanceled: if (root.dragCoordinator)
                                                                    root.dragCoordinator.cancelDrag()
                                                            }
                                                        }

                                                        MaterialSymbol {
                                                            text: memberChip.mMeta ? (memberChip.mMeta.icon || "widgets") : "widgets"
                                                            iconSize: 15
                                                            color: memberChip.mEnabled ? Appearance.colors.colPrimary : Appearance.m3colors.m3onSurfaceVariant
                                                        }

                                                        StyledText {
                                                            Layout.fillWidth: true
                                                            text: root.widgetCatalog.displayName(memberChip.mMeta)
                                                            font.pixelSize: NexusStyle.font.bodySmall
                                                            color: Appearance.m3colors.m3onSurface
                                                            elide: Text.ElideRight
                                                        }

                                                        IconButton {
                                                            iconName: "open_in_full"
                                                            accessibleName: I18n.tr("Move out of capsule group")
                                                            tooltipText: accessibleName
                                                            onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(memberChip.modelData.uid)
                                                        }

                                                        IconButton {
                                                            iconName: "close"
                                                            accessibleName: I18n.tr("Remove widget")
                                                            tooltipText: accessibleName
                                                            onClicked: PersonalizationConfig.removeBarEntry(memberChip.modelData.uid)
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: memberMouse
                                                        anchors.fill: parent
                                                        z: -1
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.configureRequested(memberChip.modelData.uid)
                                                    }
                                                }
                                            }
                                        }

                                        StyledText {
                                            visible: slotWrapper.groupMembers.length === 0
                                            Layout.fillWidth: true
                                            text: I18n.tr("Empty capsule group — click + or drag widgets here")
                                            color: Appearance.m3colors.m3onSurfaceVariant
                                            font.pixelSize: NexusStyle.font.labelSmall
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }

                                // Top-level atomic widget chip.
                                Rectangle {
                                    id: singleChip
                                    visible: !slotWrapper.isCapsuleGroup
                                    width: parent.width
                                    implicitHeight: 40
                                    radius: Appearance.rounding.normal
                                    color: slotWrapper.enabledEntry ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.m3colors.m3surfaceContainer
                                    opacity: slotWrapper.enabledEntry ? 1.0 : 0.6
                                    border.width: chipMouse.containsMouse ? 1.5 : 1
                                    border.color: chipMouse.containsMouse ? Appearance.colors.colPrimary : Qt.alpha(Appearance.m3colors.m3outlineVariant, 0.45)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 6
                                        spacing: 4

                                        MaterialSymbol {
                                            text: "drag_indicator"
                                            iconSize: 15
                                            color: Appearance.m3colors.m3onSurfaceVariant
                                            opacity: 0.7

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.OpenHandCursor
                                                preventStealing: true
                                                onPressed: mouse => {
                                                    if (!root.dragCoordinator)
                                                        return;
                                                    const pt = mapToItem(null, mouse.x, mouse.y);
                                                    root.dragCoordinator.beginDrag(slotWrapper.entryUid, slotWrapper.modelData.widgetId, root.widgetCatalog.displayName(slotWrapper.meta), slotWrapper.meta.icon || "widgets", zoneBox.zoneName, slotWrapper.index, pt, "");
                                                }
                                                onPositionChanged: mouse => {
                                                    if (root.dragCoordinator && root.dragCoordinator.active)
                                                        root.dragCoordinator.updateDrag(mapToItem(null, mouse.x, mouse.y));
                                                }
                                                onReleased: if (root.dragCoordinator)
                                                    root.dragCoordinator.finishDrag()
                                                onCanceled: if (root.dragCoordinator)
                                                    root.dragCoordinator.cancelDrag()
                                            }
                                        }

                                        MaterialSymbol {
                                            text: slotWrapper.meta ? (slotWrapper.meta.icon || "widgets") : "widgets"
                                            iconSize: 16
                                            color: slotWrapper.enabledEntry ? Appearance.colors.colPrimary : Appearance.m3colors.m3onSurfaceVariant
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: root.widgetCatalog.displayName(slotWrapper.meta)
                                            font.pixelSize: NexusStyle.font.bodySmall
                                            color: Appearance.m3colors.m3onSurface
                                            elide: Text.ElideRight
                                        }

                                        IconButton {
                                            iconName: slotWrapper.enabledEntry ? "visibility" : "visibility_off"
                                            accessibleName: slotWrapper.enabledEntry ? I18n.tr("Hide in bar") : I18n.tr("Show in bar")
                                            tooltipText: accessibleName
                                            onClicked: PersonalizationConfig.toggleBarEntryEnabled(slotWrapper.entryUid)
                                        }

                                        IconButton {
                                            iconName: "close"
                                            accessibleName: I18n.tr("Remove widget")
                                            tooltipText: accessibleName
                                            onClicked: PersonalizationConfig.removeBarEntry(slotWrapper.entryUid)
                                        }
                                    }

                                    MouseArea {
                                        id: chipMouse
                                        anchors.fill: parent
                                        z: -1
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.configureRequested(slotWrapper.entryUid)
                                    }
                                }
                            }
                        }
                    }

                    StyledText {
                        visible: zoneBox.zoneEntries.length === 0
                        Layout.fillWidth: true
                        text: I18n.tr("No widgets in this section — click + to add")
                        color: Appearance.m3colors.m3onSurfaceVariant
                        font.pixelSize: NexusStyle.font.bodySmall
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }
}
