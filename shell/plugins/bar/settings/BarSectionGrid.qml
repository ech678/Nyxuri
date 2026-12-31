// Fork & Trim: references/noctalia/src/shell/settings/bar_widget_editor.cpp
// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// High-intuition 3-column lane & capsule-group board (Noctalia bar_widget_editor
// workflow on pure M3 Expressive tokens):
// - Wide viewports (>= 720dp) display Left | Center | Right side-by-side;
//   narrow viewports reflow to 1 column.
// - Dragging onto the top/bottom 30% of a card shows a 2dp m3primary insertion
//   line for reordering or moving across lanes/groups.
// - Dragging a loose widget onto the middle 40% of another loose widget
//   highlights it as a combine target and merges both into a capsule group.
// - Checkboxes enable multi-select grouping via a contextual primaryContainer toolbar.
Item {
    id: root

    required property var widgetCatalog
    property var dragCoordinator: null
    property var selectedUids: []

    signal addRequested(string zone, string targetGroupUid)
    signal configureRequested(string uid)
    signal groupEditorRequested(string groupUid)

    readonly property bool horizontalBar: PersonalizationConfig.barPosition === "top" || PersonalizationConfig.barPosition === "bottom"
    readonly property bool threeColumn: root.width === 0 || root.width >= M3Tokens.dp(720)

    readonly property var selectionMeta: {
        const uids = Array.isArray(root.selectedUids) ? root.selectedUids : [];
        if (uids.length === 0)
            return { count: 0, zone: "", sameZone: true, canGroup: false };
        let firstZone = "";
        let sameZone = true;
        const alive = [];
        for (let i = 0; i < uids.length; ++i) {
            const uid = String(uids[i]);
            const entry = PersonalizationConfig.barEntryByUid(uid);
            if (!entry || entry.widgetId === "capsuleGroup" || entry.widgetId === "island")
                continue;
            const zone = PersonalizationConfig.barEntryZone(uid);
            if (!zone)
                continue;
            alive.push(uid);
            if (firstZone === "")
                firstZone = zone;
            else if (firstZone !== zone)
                sameZone = false;
        }
        return {
            count: alive.length,
            zone: firstZone,
            sameZone: sameZone,
            canGroup: alive.length >= 2 && sameZone
        };
    }

    function isSelected(uid): bool {
        return Array.isArray(root.selectedUids) && root.selectedUids.indexOf(String(uid)) !== -1;
    }

    function toggleSelect(uid): void {
        const key = String(uid);
        const cur = Array.isArray(root.selectedUids) ? root.selectedUids.slice() : [];
        const at = cur.indexOf(key);
        if (at !== -1)
            cur.splice(at, 1);
        else
            cur.push(key);
        root.selectedUids = cur;
    }

    function clearSelection(): void {
        root.selectedUids = [];
    }

    function groupSelected(): void {
        const meta = root.selectionMeta;
        if (!meta.canGroup)
            return;
        const uids = root.selectedUids.slice();
        root.selectedUids = [];
        const grpUid = PersonalizationConfig.groupBarEntriesInZone(meta.zone, uids);
        if (grpUid)
            root.groupEditorRequested(grpUid);
    }

    // Resolve capsuleGroup color token to M3Tokens (zero Appearance.m3colors).
    function resolveGroupColor(raw): color {
        const token = String(raw || "");
        if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(token))
            return Qt.color(token);
        switch (token) {
        case "primaryContainer":
            return M3Tokens.color.m3primaryContainer;
        case "secondaryContainer":
            return M3Tokens.color.m3secondaryContainer;
        case "tertiaryContainer":
            return M3Tokens.color.m3tertiaryContainer;
        case "surfaceContainerLowest":
            return M3Tokens.color.m3surfaceContainerLowest;
        case "surfaceContainerLow":
            return M3Tokens.color.m3surfaceContainerLow;
        case "surfaceContainer":
            return M3Tokens.color.m3surfaceContainer;
        case "surfaceContainerHigh":
            return M3Tokens.color.m3surfaceContainerHigh;
        case "surfaceContainerHighest":
            return M3Tokens.color.m3surfaceContainerHighest;
        case "layer0":
            return M3Tokens.color.m3surface;
        case "layer1":
            return M3Tokens.color.m3surfaceContainer;
        case "outline":
            return M3Tokens.color.m3outline;
        case "outlineVariant":
            return M3Tokens.color.m3outlineVariant;
        case "transparent":
            return "transparent";
        default:
            return M3Tokens.color.m3primary;
        }
    }

    function hasDistinctGroupColor(raw): bool {
        const token = String(raw || "");
        return token !== "" && token !== "surfaceContainer" && token !== "layer1";
    }

    function dropTargetAt(overlay, overlayX, overlayY, draggingWidgetId, draggingUid): var {
        const canGroup = draggingWidgetId !== "capsuleGroup" && draggingWidgetId !== "island";
        for (let i = 0; i < zoneBoxesRepeater.count; i += 1) {
            const box = zoneBoxesRepeater.itemAt(i);
            if (!box)
                continue;
            const pt = box.mapFromItem(overlay, overlayX, overlayY);
            if (pt.x < 0 || pt.x > box.width || pt.y < 0 || pt.y > box.height)
                continue;
            if (canGroup) {
                const grpHit = box.groupDropAt(overlay, overlayX, overlayY);
                if (grpHit)
                    return grpHit;
                const combineHit = box.combineTargetAt(overlay, overlayX, overlayY, draggingUid);
                if (combineHit)
                    return combineHit;
            }
            return {
                zone: box.zoneName,
                index: box.zoneDropIndex(overlay, overlayX, overlayY),
                groupUid: "",
                combineUid: "",
                combineLabel: ""
            };
        }
        return null;
    }

    Connections {
        target: PersonalizationConfig
        function onSelectedBarIdChanged() {
            root.clearSelection();
        }
    }

    implicitHeight: boardColumn.implicitHeight

    ColumnLayout {
        id: boardColumn

        width: parent.width
        spacing: M3Tokens.spacing.small

        // Contextual multi-select grouping toolbar (Noctalia addLaneSelectionToolbar).
        M3.Surface {
            visible: root.selectionMeta.count > 0
            Layout.fillWidth: true
            implicitHeight: selBar.implicitHeight + M3Tokens.padding.small * 2
            radius: M3Tokens.shape.large
            surfaceColor: M3Tokens.color.m3primaryContainer
            animateRadius: false

            RowLayout {
                id: selBar

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.medium
                anchors.rightMargin: M3Tokens.padding.medium
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "workspaces"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: M3Tokens.color.m3onPrimaryContainer
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    emphasized: true
                    color: M3Tokens.color.m3onPrimaryContainer
                    text: !root.selectionMeta.sameZone
                        ? I18n.tr("Select widgets from one lane to group")
                        : root.selectionMeta.count === 1
                            ? I18n.tr("1 selected — pick another widget to group")
                            : I18n.tr("%1 selected").arg(root.selectionMeta.count)
                    elide: Text.ElideRight
                }

                M3.Button {
                    visible: root.selectionMeta.canGroup
                    size: "xs"
                    variant: "filled"
                    icon: "workspaces"
                    text: I18n.tr("Group into capsule")
                    onClicked: root.groupSelected()
                }

                M3.Button {
                    size: "xs"
                    variant: "text"
                    text: I18n.tr("Clear")
                    onClicked: root.clearSelection()
                }
            }
        }

        // Responsive 3-column lane board (Left | Center | Right).
        GridLayout {
            id: lanesGrid

            Layout.fillWidth: true
            columns: root.threeColumn ? 3 : 1
            columnSpacing: M3Tokens.spacing.small
            rowSpacing: M3Tokens.spacing.small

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

                delegate: M3.Surface {
                    id: zoneBox

                    required property var modelData
                    readonly property string zoneName: modelData.zone
                    readonly property var zoneEntries: modelData.entries || []
                    readonly property string overflowMode: String(modelData.overflowAxis || "auto")
                    readonly property bool dragHover: !!(root.dragCoordinator
                        && root.dragCoordinator.active
                        && root.dragCoordinator.targetZone === zoneBox.zoneName
                        && root.dragCoordinator.targetGroupUid === ""
                        && root.dragCoordinator.combineTargetUid === "")

                    function zoneDropIndex(overlay, overlayX, overlayY): int {
                        for (let k = 0; k < entriesRepeater.count; k += 1) {
                            const item = entriesRepeater.itemAt(k);
                            if (!item)
                                continue;
                            const center = item.mapToItem(overlay, item.width / 2, item.height / 2);
                            if (overlayY < center.y)
                                return k;
                        }
                        return zoneEntries.length;
                    }

                    // Middle 40% band of a loose non-singleton widget triggers combine-to-group.
                    function combineTargetAt(overlay, overlayX, overlayY, draggingUid): var {
                        for (let k = 0; k < entriesRepeater.count; k += 1) {
                            const item = entriesRepeater.itemAt(k);
                            if (!item || item.isCapsuleGroup || item.entryWidgetId === "island" || item.entryUid === draggingUid)
                                continue;
                            const pt = item.mapFromItem(overlay, overlayX, overlayY);
                            if (pt.x >= 0 && pt.x <= item.width && pt.y >= 0 && pt.y <= item.height) {
                                const rel = item.height > 0 ? pt.y / item.height : 0;
                                if (rel > 0.3 && rel < 0.7) {
                                    return {
                                        zone: zoneBox.zoneName,
                                        index: k,
                                        groupUid: "",
                                        combineUid: item.entryUid,
                                        combineLabel: root.widgetCatalog.displayName(item.meta)
                                    };
                                }
                            }
                        }
                        return null;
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
                                    groupUid: item.entryUid,
                                    combineUid: "",
                                    combineLabel: ""
                                };
                        }
                        return null;
                    }

                    Layout.fillWidth: true
                    Layout.fillHeight: root.threeColumn
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: root.threeColumn ? 1 : -1
                    implicitHeight: zoneInnerCol.implicitHeight + M3Tokens.padding.medium * 2
                    radius: M3Tokens.shape.largeIncreased
                    surfaceColor: zoneBox.dragHover
                        ? Qt.alpha(M3Tokens.color.m3primary, 0.06)
                        : M3Tokens.color.m3surfaceContainerLow
                    border.width: zoneBox.dragHover ? M3Tokens.dp(2) : M3Tokens.size.divider
                    border.color: zoneBox.dragHover ? M3Tokens.color.m3primary : M3Tokens.color.m3outlineVariant
                    animateRadius: false

                    ColumnLayout {
                        id: zoneInnerCol

                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.small
                        anchors.topMargin: M3Tokens.padding.medium
                        anchors.bottomMargin: M3Tokens.padding.medium
                        spacing: M3Tokens.spacing.small

                        // Compact lane header.
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: M3Tokens.padding.extraSmall
                            Layout.rightMargin: M3Tokens.padding.extraSmall
                            spacing: M3Tokens.spacing.extraSmall

                            MaterialSymbol {
                                text: zoneBox.modelData.icon
                                iconSize: M3Tokens.size.iconS
                                fill: 1
                                color: M3Tokens.color.m3primary
                            }

                            M3.Label {
                                Layout.fillWidth: true
                                role: "titleSmall"
                                emphasized: true
                                color: M3Tokens.color.m3onSurface
                                text: zoneBox.modelData.title
                                elide: Text.ElideRight
                            }

                            M3.Surface {
                                implicitWidth: countLbl.implicitWidth + M3Tokens.padding.small * 2
                                implicitHeight: M3Tokens.dp(20)
                                radius: M3Tokens.shape.full
                                surfaceColor: M3Tokens.color.m3surfaceContainerHigh
                                animateRadius: false

                                M3.Label {
                                    id: countLbl

                                    anchors.centerIn: parent
                                    role: "labelSmall"
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    text: String(zoneBox.zoneEntries.length)
                                }
                            }

                            M3.IconButton {
                                id: newGrpBtn

                                size: "xs"
                                widthVariant: "narrow"
                                variant: "standard"
                                icon: "workspaces"
                                accessibleName: I18n.tr("New capsule group")
                                onClicked: {
                                    const grpUid = PersonalizationConfig.createBarCapsuleGroup(zoneBox.zoneName, zoneBox.zoneEntries.length, []);
                                    if (grpUid)
                                        root.groupEditorRequested(grpUid);
                                }

                                PopupToolTip {
                                    extraVisibleCondition: newGrpBtn.hovered
                                    text: newGrpBtn.accessibleName
                                }
                            }
                        }

                        // Vertical entry stack (mirrors bar order cleanly inside each lane column).
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.extraSmall

                            Repeater {
                                id: entriesRepeater

                                model: zoneBox.zoneEntries

                                delegate: Item {
                                    id: slotWrapper

                                    required property var modelData
                                    required property int index

                                    readonly property string entryUid: modelData.uid
                                    readonly property string entryWidgetId: String(modelData.widgetId || "")
                                    readonly property bool isCapsuleGroup: entryWidgetId === "capsuleGroup"
                                    readonly property bool isSingleton: entryWidgetId === "island"
                                    readonly property var groupMembers: isCapsuleGroup ? PersonalizationConfig.capsuleMembers(modelData) : []
                                    readonly property var meta: !isCapsuleGroup ? root.widgetCatalog.byId(entryWidgetId) : null
                                    readonly property bool enabledEntry: modelData.enabled !== false
                                    readonly property bool unsupportedOnRail: !root.horizontalBar && !isCapsuleGroup && !root.widgetCatalog.supportsVertical(entryWidgetId)
                                    readonly property bool entrySelected: !isCapsuleGroup && !isSingleton && root.isSelected(entryUid)
                                    readonly property bool isCombineTarget: !!(root.dragCoordinator
                                        && root.dragCoordinator.active
                                        && root.dragCoordinator.combineTargetUid === slotWrapper.entryUid)
                                    readonly property bool showInsertBefore: !!(root.dragCoordinator
                                        && root.dragCoordinator.active
                                        && root.dragCoordinator.targetZone === zoneBox.zoneName
                                        && root.dragCoordinator.targetGroupUid === ""
                                        && root.dragCoordinator.combineTargetUid === ""
                                        && root.dragCoordinator.targetIndex === slotWrapper.index)
                                    readonly property bool showInsertAfter: !!(root.dragCoordinator
                                        && root.dragCoordinator.active
                                        && root.dragCoordinator.targetZone === zoneBox.zoneName
                                        && root.dragCoordinator.targetGroupUid === ""
                                        && root.dragCoordinator.combineTargetUid === ""
                                        && slotWrapper.index === zoneBox.zoneEntries.length - 1
                                        && root.dragCoordinator.targetIndex === zoneBox.zoneEntries.length)

                                    function groupMemberDropIndex(overlay, overlayX, overlayY): int {
                                        for (let k = 0; k < groupMembersRepeater.count; k += 1) {
                                            const chip = groupMembersRepeater.itemAt(k);
                                            if (!chip)
                                                continue;
                                            const center = chip.mapToItem(overlay, chip.width / 2, chip.height / 2);
                                            if (overlayY < center.y)
                                                return k;
                                        }
                                        return groupMembers.length;
                                    }

                                    Layout.fillWidth: true
                                    implicitHeight: slotWrapper.isCapsuleGroup ? groupCard.implicitHeight : singleChip.implicitHeight

                                    // Drop insertion indicator line (before).
                                    Rectangle {
                                        visible: slotWrapper.showInsertBefore
                                        x: M3Tokens.padding.extraSmall
                                        y: -M3Tokens.dp(3)
                                        width: parent.width - M3Tokens.padding.extraSmall * 2
                                        height: M3Tokens.dp(2)
                                        radius: M3Tokens.dp(1)
                                        color: M3Tokens.color.m3primary
                                        z: 20
                                    }

                                    // Capsule Group nested card (color-tinted swatch + member stack).
                                    M3.Surface {
                                        id: groupCard

                                        readonly property string rawGroupColor: String(slotWrapper.modelData.overrides?.color ?? "")
                                        readonly property string groupName: String(slotWrapper.modelData.overrides?.name || "") || I18n.tr("Capsule group")
                                        readonly property bool distinctColor: root.hasDistinctGroupColor(rawGroupColor)
                                        readonly property color resolvedColor: root.resolveGroupColor(rawGroupColor)
                                        readonly property bool groupDragHover: !!(root.dragCoordinator
                                            && root.dragCoordinator.active
                                            && root.dragCoordinator.targetGroupUid === slotWrapper.entryUid)

                                        visible: slotWrapper.isCapsuleGroup
                                        width: parent.width
                                        implicitHeight: groupInnerCol.implicitHeight + M3Tokens.padding.small * 2
                                        radius: M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.small)
                                        surfaceColor: groupDragHover
                                            ? Qt.alpha(M3Tokens.color.m3primary, 0.12)
                                            : (distinctColor && rawGroupColor !== "transparent" ? Qt.alpha(resolvedColor, 0.16) : M3Tokens.color.m3surfaceContainer)
                                        opacity: slotWrapper.enabledEntry ? 1.0 : 0.45
                                        border.width: groupDragHover ? M3Tokens.dp(2) : M3Tokens.size.divider
                                        border.color: groupDragHover
                                            ? M3Tokens.color.m3primary
                                            : (distinctColor && rawGroupColor !== "transparent" ? Qt.alpha(resolvedColor, 0.7) : M3Tokens.color.m3outlineVariant)
                                        animateRadius: false

                                        ColumnLayout {
                                            id: groupInnerCol

                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: M3Tokens.padding.small
                                            spacing: M3Tokens.spacing.extraSmall

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 0

                                                // Drag handle.
                                                Item {
                                                    Layout.preferredWidth: M3Tokens.dp(16)
                                                    Layout.preferredHeight: M3Tokens.dp(28)

                                                    MaterialSymbol {
                                                        anchors.centerIn: parent
                                                        text: "drag_indicator"
                                                        iconSize: M3Tokens.dp(14)
                                                        color: M3Tokens.color.m3onSurfaceVariant
                                                        opacity: 0.7
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.OpenHandCursor
                                                        preventStealing: true
                                                        onPressed: mouse => {
                                                            if (!root.dragCoordinator)
                                                                return;
                                                            root.clearSelection();
                                                            const pt = mapToItem(null, mouse.x, mouse.y);
                                                            root.dragCoordinator.beginDrag(slotWrapper.entryUid, "capsuleGroup", groupCard.groupName, "workspaces", zoneBox.zoneName, slotWrapper.index, pt, "");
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

                                                // Group fill swatch dot (or workspaces icon if default fill).
                                                Rectangle {
                                                    visible: groupCard.distinctColor && groupCard.rawGroupColor !== "transparent"
                                                    Layout.preferredWidth: M3Tokens.dp(10)
                                                    Layout.preferredHeight: M3Tokens.dp(10)
                                                    Layout.leftMargin: M3Tokens.dp(2)
                                                    Layout.rightMargin: M3Tokens.dp(2)
                                                    radius: M3Tokens.shape.full
                                                    color: groupCard.resolvedColor
                                                    border.width: M3Tokens.size.divider
                                                    border.color: M3Tokens.color.m3outlineVariant
                                                }

                                                MaterialSymbol {
                                                    visible: !groupCard.distinctColor || groupCard.rawGroupColor === "transparent"
                                                    text: "workspaces"
                                                    iconSize: M3Tokens.size.iconS
                                                    fill: 1
                                                    color: M3Tokens.color.m3primary
                                                }

                                                M3.Label {
                                                    Layout.fillWidth: true
                                                    Layout.leftMargin: M3Tokens.dp(3)
                                                    role: "labelMedium"
                                                    emphasized: true
                                                    color: M3Tokens.color.m3onSurface
                                                    text: groupCard.groupName
                                                    elide: Text.ElideRight

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.groupEditorRequested(slotWrapper.entryUid)
                                                    }
                                                }

                                                M3.IconButton {
                                                    id: grpAddBtn
                                                    size: "xs"
                                                    widthVariant: "narrow"
                                                    variant: "standard"
                                                    icon: "add"
                                                    accessibleName: I18n.tr("Add widget to group")
                                                    onClicked: root.addRequested(zoneBox.zoneName, slotWrapper.entryUid)

                                                    PopupToolTip {
                                                        extraVisibleCondition: grpAddBtn.hovered
                                                        text: grpAddBtn.accessibleName
                                                    }
                                                }

                                                M3.IconButton {
                                                    id: grpEditBtn
                                                    size: "xs"
                                                    widthVariant: "narrow"
                                                    variant: "standard"
                                                    icon: "tune"
                                                    accessibleName: I18n.tr("Edit capsule group")
                                                    onClicked: root.groupEditorRequested(slotWrapper.entryUid)

                                                    PopupToolTip {
                                                        extraVisibleCondition: grpEditBtn.hovered
                                                        text: grpEditBtn.accessibleName
                                                    }
                                                }

                                                M3.IconButton {
                                                    id: grpUngroupBtn
                                                    size: "xs"
                                                    widthVariant: "narrow"
                                                    variant: "standard"
                                                    icon: "call_split"
                                                    accessibleName: I18n.tr("Ungroup capsule")
                                                    onClicked: PersonalizationConfig.ungroupBarCapsuleGroup(slotWrapper.entryUid)

                                                    PopupToolTip {
                                                        extraVisibleCondition: grpUngroupBtn.hovered
                                                        text: grpUngroupBtn.accessibleName
                                                    }
                                                }

                                                M3.IconButton {
                                                    id: grpCloseBtn
                                                    size: "xs"
                                                    widthVariant: "narrow"
                                                    variant: "standard"
                                                    tone: "error"
                                                    icon: "close"
                                                    accessibleName: I18n.tr("Remove capsule group")
                                                    onClicked: PersonalizationConfig.removeBarEntry(slotWrapper.entryUid)

                                                    PopupToolTip {
                                                        extraVisibleCondition: grpCloseBtn.hovered
                                                        text: grpCloseBtn.accessibleName
                                                    }
                                                }
                                            }

                                            // Nested members list.
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: M3Tokens.spacing.extraSmall

                                                Repeater {
                                                    id: groupMembersRepeater

                                                    model: slotWrapper.groupMembers

                                                    delegate: M3.Surface {
                                                        id: memberChip

                                                        required property var modelData
                                                        required property int index

                                                        readonly property var mMeta: root.widgetCatalog.byId(modelData.widgetId)
                                                        readonly property bool mEnabled: modelData.enabled !== false
                                                        readonly property bool mUnsupportedOnRail: !root.horizontalBar && !root.widgetCatalog.supportsVertical(modelData.widgetId)
                                                        readonly property bool showMemberInsertBefore: !!(root.dragCoordinator
                                                            && root.dragCoordinator.active
                                                            && root.dragCoordinator.targetGroupUid === slotWrapper.entryUid
                                                            && root.dragCoordinator.targetIndex === memberChip.index)
                                                        readonly property bool showMemberInsertAfter: !!(root.dragCoordinator
                                                            && root.dragCoordinator.active
                                                            && root.dragCoordinator.targetGroupUid === slotWrapper.entryUid
                                                            && memberChip.index === slotWrapper.groupMembers.length - 1
                                                            && root.dragCoordinator.targetIndex === slotWrapper.groupMembers.length)

                                                        Layout.fillWidth: true
                                                        implicitHeight: M3Tokens.dp(34)
                                                        radius: M3Tokens.innerRadius(groupCard.radius, M3Tokens.padding.small)
                                                        surfaceColor: memberChip.mEnabled ? M3Tokens.color.m3surfaceContainerHighest : M3Tokens.color.m3surfaceContainerLow
                                                        opacity: memberChip.mEnabled ? 1.0 : 0.45
                                                        animateRadius: false

                                                        Rectangle {
                                                            visible: memberChip.showMemberInsertBefore
                                                            x: M3Tokens.dp(2)
                                                            y: -M3Tokens.dp(3)
                                                            width: parent.width - M3Tokens.dp(4)
                                                            height: M3Tokens.dp(2)
                                                            radius: M3Tokens.dp(1)
                                                            color: M3Tokens.color.m3primary
                                                            z: 20
                                                        }

                                                        M3.StateLayer {
                                                            id: memberState
                                                            anchors.fill: parent
                                                            color: M3Tokens.color.m3onSurface
                                                            hovered: memberMouse.containsMouse
                                                            pressed: memberMouse.pressed
                                                        }

                                                        MouseArea {
                                                            id: memberMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onPressed: mouse => memberState.startRipple(mouse.x, mouse.y)
                                                            onReleased: memberState.finishRipple()
                                                            onCanceled: memberState.clearRipple()
                                                            onClicked: root.configureRequested(memberChip.modelData.uid)
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: M3Tokens.dp(4)
                                                            anchors.rightMargin: M3Tokens.dp(2)
                                                            spacing: M3Tokens.dp(2)

                                                            Item {
                                                                Layout.preferredWidth: M3Tokens.dp(18)
                                                                Layout.preferredHeight: M3Tokens.dp(28)

                                                                MaterialSymbol {
                                                                    anchors.centerIn: parent
                                                                    text: "drag_indicator"
                                                                    iconSize: M3Tokens.dp(15)
                                                                    color: M3Tokens.color.m3onSurfaceVariant
                                                                    opacity: 0.7
                                                                }

                                                                MouseArea {
                                                                    anchors.fill: parent
                                                                    cursorShape: Qt.OpenHandCursor
                                                                    preventStealing: true
                                                                    onPressed: mouse => {
                                                                        if (!root.dragCoordinator)
                                                                            return;
                                                                        root.clearSelection();
                                                                        const pt = mapToItem(null, mouse.x, mouse.y);
                                                                        root.dragCoordinator.beginDrag(memberChip.modelData.uid, memberChip.modelData.widgetId, root.widgetCatalog.displayName(memberChip.mMeta), memberChip.mMeta ? (memberChip.mMeta.icon || "widgets") : "widgets", zoneBox.zoneName, memberChip.index, pt, slotWrapper.entryUid);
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
                                                                iconSize: M3Tokens.dp(16)
                                                                fill: 1
                                                                color: memberChip.mEnabled ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                                                            }

                                                            M3.Label {
                                                                Layout.fillWidth: true
                                                                role: "bodySmall"
                                                                color: M3Tokens.color.m3onSurface
                                                                text: root.widgetCatalog.displayName(memberChip.mMeta)
                                                                elide: Text.ElideRight
                                                            }

                                                            MaterialSymbol {
                                                                id: memberRailWarn
                                                                visible: memberChip.mUnsupportedOnRail
                                                                text: "warning"
                                                                iconSize: M3Tokens.dp(14)
                                                                color: M3Tokens.color.m3error

                                                                PopupToolTip {
                                                                    extraVisibleCondition: memberRailHover.hovered
                                                                    text: I18n.tr("Not available on a vertical bar")
                                                                }

                                                                HoverHandler {
                                                                    id: memberRailHover
                                                                }
                                                            }

                                                            M3.IconButton {
                                                                id: ejectBtn
                                                                size: "xs"
                                                                widthVariant: "narrow"
                                                                variant: "standard"
                                                                icon: "open_in_full"
                                                                accessibleName: I18n.tr("Move out of capsule group")
                                                                onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(memberChip.modelData.uid)

                                                                PopupToolTip {
                                                                    extraVisibleCondition: ejectBtn.hovered
                                                                    text: ejectBtn.accessibleName
                                                                }
                                                            }

                                                            M3.IconButton {
                                                                id: memRemoveBtn
                                                                size: "xs"
                                                                widthVariant: "narrow"
                                                                variant: "standard"
                                                                icon: "close"
                                                                accessibleName: I18n.tr("Remove widget")
                                                                onClicked: PersonalizationConfig.removeBarEntry(memberChip.modelData.uid)

                                                                PopupToolTip {
                                                                    extraVisibleCondition: memRemoveBtn.hovered
                                                                    text: memRemoveBtn.accessibleName
                                                                }
                                                            }
                                                        }

                                                        Rectangle {
                                                            visible: memberChip.showMemberInsertAfter
                                                            x: M3Tokens.dp(2)
                                                            y: parent.height + M3Tokens.dp(1)
                                                            width: parent.width - M3Tokens.dp(4)
                                                            height: M3Tokens.dp(2)
                                                            radius: M3Tokens.dp(1)
                                                            color: M3Tokens.color.m3primary
                                                            z: 20
                                                        }
                                                    }
                                                }
                                            }

                                            M3.Label {
                                                visible: slotWrapper.groupMembers.length === 0
                                                Layout.fillWidth: true
                                                Layout.topMargin: M3Tokens.padding.extraSmall
                                                Layout.bottomMargin: M3Tokens.padding.extraSmall
                                                role: "labelSmall"
                                                color: M3Tokens.color.m3onSurfaceVariant
                                                text: I18n.tr("Drop widgets here or click +")
                                                horizontalAlignment: Text.AlignHCenter
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    // Top-level atomic widget card (drag middle to combine, click to configure).
                                    M3.Surface {
                                        id: singleChip

                                        visible: !slotWrapper.isCapsuleGroup
                                        width: parent.width
                                        implicitHeight: M3Tokens.dp(38)
                                        radius: M3Tokens.shape.medium
                                        surfaceColor: slotWrapper.isCombineTarget
                                            ? Qt.alpha(M3Tokens.color.m3primary, 0.14)
                                            : (slotWrapper.entrySelected
                                                ? M3Tokens.color.m3secondaryContainer
                                                : (slotWrapper.enabledEntry ? M3Tokens.color.m3surfaceContainerHigh : M3Tokens.color.m3surfaceContainer))
                                        opacity: slotWrapper.enabledEntry ? 1.0 : 0.45
                                        border.width: (slotWrapper.isCombineTarget || slotWrapper.entrySelected) ? M3Tokens.dp(2) : 0
                                        border.color: M3Tokens.color.m3primary
                                        animateRadius: false

                                        M3.StateLayer {
                                            id: chipState
                                            anchors.fill: parent
                                            color: slotWrapper.entrySelected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                            hovered: chipMouse.containsMouse
                                            pressed: chipMouse.pressed
                                        }

                                        MouseArea {
                                            id: chipMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: mouse => chipState.startRipple(mouse.x, mouse.y)
                                            onReleased: chipState.finishRipple()
                                            onCanceled: chipState.clearRipple()
                                            onClicked: root.configureRequested(slotWrapper.entryUid)
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: M3Tokens.dp(4)
                                            anchors.rightMargin: M3Tokens.dp(2)
                                            spacing: M3Tokens.dp(2)

                                            // Multi-select checkbox (loose non-singleton widgets only).
                                            Item {
                                                visible: !slotWrapper.isSingleton
                                                Layout.preferredWidth: M3Tokens.dp(20)
                                                Layout.preferredHeight: M3Tokens.dp(28)

                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    width: M3Tokens.dp(16)
                                                    height: M3Tokens.dp(16)
                                                    radius: M3Tokens.dp(4)
                                                    color: slotWrapper.entrySelected ? M3Tokens.color.m3primary : "transparent"
                                                    border.width: M3Tokens.dp(1.5)
                                                    border.color: slotWrapper.entrySelected ? M3Tokens.color.m3primary : M3Tokens.color.m3outline

                                                    MaterialSymbol {
                                                        visible: slotWrapper.entrySelected
                                                        anchors.centerIn: parent
                                                        text: "check"
                                                        iconSize: M3Tokens.dp(12)
                                                        color: M3Tokens.color.m3onPrimary
                                                    }
                                                }

                                                MouseArea {
                                                    id: checkHit
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.toggleSelect(slotWrapper.entryUid)

                                                    PopupToolTip {
                                                        extraVisibleCondition: checkHit.containsMouse
                                                        text: slotWrapper.entrySelected ? I18n.tr("Deselect") : I18n.tr("Select to group")
                                                    }
                                                }
                                            }

                                            // Drag handle.
                                            Item {
                                                Layout.preferredWidth: M3Tokens.dp(16)
                                                Layout.preferredHeight: M3Tokens.dp(28)

                                                MaterialSymbol {
                                                    anchors.centerIn: parent
                                                    text: "drag_indicator"
                                                    iconSize: M3Tokens.dp(15)
                                                    color: M3Tokens.color.m3onSurfaceVariant
                                                    opacity: 0.7
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.OpenHandCursor
                                                    preventStealing: true
                                                    onPressed: mouse => {
                                                        if (!root.dragCoordinator)
                                                            return;
                                                        root.clearSelection();
                                                        const pt = mapToItem(null, mouse.x, mouse.y);
                                                        root.dragCoordinator.beginDrag(slotWrapper.entryUid, slotWrapper.entryWidgetId, root.widgetCatalog.displayName(slotWrapper.meta), slotWrapper.meta ? (slotWrapper.meta.icon || "widgets") : "widgets", zoneBox.zoneName, slotWrapper.index, pt, "");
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
                                                iconSize: M3Tokens.dp(16)
                                                fill: 1
                                                color: slotWrapper.entrySelected
                                                    ? M3Tokens.color.m3onSecondaryContainer
                                                    : (slotWrapper.enabledEntry ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant)
                                            }

                                            M3.Label {
                                                Layout.fillWidth: true
                                                role: "bodySmall"
                                                emphasized: slotWrapper.entrySelected
                                                color: slotWrapper.entrySelected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                                                text: root.widgetCatalog.displayName(slotWrapper.meta)
                                                elide: Text.ElideRight
                                            }

                                            MaterialSymbol {
                                                visible: slotWrapper.unsupportedOnRail
                                                text: "warning"
                                                iconSize: M3Tokens.dp(14)
                                                color: M3Tokens.color.m3error

                                                PopupToolTip {
                                                    extraVisibleCondition: railHover.hovered
                                                    text: I18n.tr("Not available on a vertical bar")
                                                }

                                                HoverHandler {
                                                    id: railHover
                                                }
                                            }

                                            M3.IconButton {
                                                id: visBtn
                                                size: "xs"
                                                widthVariant: "narrow"
                                                variant: "standard"
                                                icon: slotWrapper.enabledEntry ? "visibility" : "visibility_off"
                                                accessibleName: slotWrapper.enabledEntry ? I18n.tr("Hide in bar") : I18n.tr("Show in bar")
                                                onClicked: PersonalizationConfig.toggleBarEntryEnabled(slotWrapper.entryUid)

                                                PopupToolTip {
                                                    extraVisibleCondition: visBtn.hovered
                                                    text: visBtn.accessibleName
                                                }
                                            }

                                            M3.IconButton {
                                                id: removeBtn
                                                size: "xs"
                                                widthVariant: "narrow"
                                                variant: "standard"
                                                icon: "close"
                                                accessibleName: I18n.tr("Remove widget")
                                                onClicked: {
                                                    if (root.isSelected(slotWrapper.entryUid))
                                                        root.toggleSelect(slotWrapper.entryUid);
                                                    PersonalizationConfig.removeBarEntry(slotWrapper.entryUid);
                                                }

                                                PopupToolTip {
                                                    extraVisibleCondition: removeBtn.hovered
                                                    text: removeBtn.accessibleName
                                                }
                                            }
                                        }
                                    }

                                    // Drop insertion indicator line (after last item).
                                    Rectangle {
                                        visible: slotWrapper.showInsertAfter
                                        x: M3Tokens.padding.extraSmall
                                        y: parent.height + M3Tokens.dp(1)
                                        width: parent.width - M3Tokens.padding.extraSmall * 2
                                        height: M3Tokens.dp(2)
                                        radius: M3Tokens.dp(1)
                                        color: M3Tokens.color.m3primary
                                        z: 20
                                    }
                                }
                            }
                        }

                        // Empty state inside a lane.
                        M3.Surface {
                            visible: zoneBox.zoneEntries.length === 0
                            Layout.fillWidth: true
                            implicitHeight: emptyLaneCol.implicitHeight + M3Tokens.padding.medium * 2
                            radius: M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.small)
                            surfaceColor: M3Tokens.color.m3surfaceContainer
                            border.width: M3Tokens.size.divider
                            border.color: M3Tokens.color.m3outlineVariant
                            animateRadius: false

                            ColumnLayout {
                                id: emptyLaneCol
                                anchors.centerIn: parent
                                width: parent.width - M3Tokens.padding.medium * 2
                                spacing: M3Tokens.dp(2)

                                M3.Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    role: "labelMedium"
                                    emphasized: true
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    text: I18n.tr("Empty")
                                }

                                M3.Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    role: "labelSmall"
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    text: I18n.tr("Drop a widget here or click Add")
                                    wrapMode: Text.Wrap
                                }
                            }
                        }

                        Item {
                            Layout.fillHeight: true
                        }

                        // Bottom lane actions: Add widget + explicit overflow toggle with clear state & feedback.
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.spacing.extraSmall

                            M3.Button {
                                Layout.fillWidth: true
                                size: "xs"
                                variant: "text"
                                icon: "add"
                                text: I18n.tr("Add widget")
                                onClicked: root.addRequested(zoneBox.zoneName, "")
                            }

                            M3.Button {
                                id: overflowToggleBtn

                                Layout.fillWidth: true
                                size: "xs"
                                variant: zoneBox.overflowMode === "bar" ? "tonal" : "outlined"
                                toggleable: true
                                autoToggle: false
                                checked: zoneBox.overflowMode === "bar"
                                icon: zoneBox.overflowMode === "bar" ? "push_pin" : "more_horiz"
                                text: zoneBox.overflowMode === "bar" ? I18n.tr("Pinned on bar") : I18n.tr("Auto-collapse")
                                accessibleName: overflowToggleBtn.text
                                onClicked: PersonalizationConfig.setBarLaneOverflowMode(zoneBox.zoneName, zoneBox.overflowMode === "bar" ? "auto" : "bar")

                                PopupToolTip {
                                    extraVisibleCondition: overflowToggleBtn.hovered
                                    text: zoneBox.overflowMode === "bar"
                                        ? I18n.tr("Widgets stay on the bar when space is tight. Click to allow auto-collapse.")
                                        : I18n.tr("Extra widgets collapse into an overflow menu when space is tight. Click to pin.")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
