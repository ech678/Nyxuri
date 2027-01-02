pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Widgets tab for Bar settings: high-intuition 3-column Noctalia lane board
// supporting drag-to-reorder, drag-to-combine into capsule groups, multi-select
// grouping, and a live Island status shortcut.
Item {
    id: root

    signal islandRequested
    signal widgetEditorRequested(string entryUid)
    signal groupEditorRequested(string groupUid)

    property string pickerTargetGroupUid: ""

    QtObject {
        id: listDrag

        property bool active: false
        property string dragUid: ""
        property string dragId: ""
        property string dragLabel: ""
        property string dragIcon: "widgets"
        property string sourceZone: ""
        property string sourceGroupUid: ""
        property int sourceIndex: -1
        property string targetZone: ""
        property string targetGroupUid: ""
        property int targetIndex: -1
        property string combineTargetUid: ""
        property string combineTargetLabel: ""
        property real pointerX: 0
        property real pointerY: 0

        function beginDrag(uid, widgetId, label, icon, zone, index, globalPoint, groupUid): void {
            active = true;
            dragUid = uid;
            dragId = widgetId;
            dragLabel = label;
            dragIcon = icon || "widgets";
            sourceZone = zone;
            sourceGroupUid = groupUid ? String(groupUid) : "";
            sourceIndex = index;
            targetZone = zone;
            targetGroupUid = sourceGroupUid;
            targetIndex = index;
            combineTargetUid = "";
            combineTargetLabel = "";
            const local = root.mapFromItem(null, globalPoint.x, globalPoint.y);
            pointerX = local.x;
            pointerY = local.y;
        }

        function updateDrag(globalPoint): void {
            if (!active)
                return;
            const local = root.mapFromItem(null, globalPoint.x, globalPoint.y);
            pointerX = local.x;
            pointerY = local.y;
            const gridHit = sectionGrid.dropTargetAt(root, pointerX, pointerY, dragId, dragUid);
            if (gridHit) {
                targetZone = gridHit.zone;
                targetIndex = gridHit.index;
                targetGroupUid = gridHit.groupUid ? String(gridHit.groupUid) : "";
                combineTargetUid = gridHit.combineUid ? String(gridHit.combineUid) : "";
                combineTargetLabel = gridHit.combineLabel ? String(gridHit.combineLabel) : "";
                return;
            }
            targetZone = "";
            targetGroupUid = "";
            targetIndex = -1;
            combineTargetUid = "";
            combineTargetLabel = "";
        }

        function finishDrag(): void {
            const wasActive = active;
            const uid = dragUid;
            const zone = targetZone;
            const groupUid = targetGroupUid;
            const combineUid = combineTargetUid;
            let index = targetIndex;
            const srcZone = sourceZone;
            const srcGroup = sourceGroupUid;
            const srcIdx = sourceIndex;
            cancelDrag();
            if (!wasActive || !uid || !zone || index < 0)
                return;
            if (combineUid) {
                const grpUid = PersonalizationConfig.createBarCapsuleGroup(zone, index, [combineUid, uid]);
                if (grpUid)
                    root.groupEditorRequested(grpUid);
                return;
            }
            if (zone === srcZone && groupUid === srcGroup && srcIdx >= 0 && index > srcIdx)
                index -= 1;
            PersonalizationConfig.moveBarEntry(uid, zone, index, groupUid);
        }

        function cancelDrag(): void {
            active = false;
            dragUid = "";
            dragId = "";
            dragLabel = "";
            sourceZone = "";
            sourceGroupUid = "";
            sourceIndex = -1;
            targetZone = "";
            targetGroupUid = "";
            targetIndex = -1;
            combineTargetUid = "";
            combineTargetLabel = "";
        }
    }

    function openPickerFor(zone, targetGroupUid): void {
        root.pickerTargetGroupUid = targetGroupUid ? String(targetGroupUid) : "";
        widgetPicker.targetZone = zone;
        widgetPicker.open();
    }

    z: 1
    implicitHeight: modulesColumn.implicitHeight

    ColumnLayout {
        id: modulesColumn

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: parent.width
        spacing: M3Tokens.dp(2)

        PreferenceHeader {
            first: true
            text: I18n.tr("Lanes & capsule groups")
            showReset: true
            resetText: PersonalizationConfig.selectedMonitorMatch !== "" ? I18n.tr("Inherit base lanes") : I18n.tr("Reset widgets to default")
            onResetRequested: PersonalizationConfig.resetBarLanes()
        }

        M3.Surface {
            visible: PersonalizationConfig.selectedMonitorMatch !== ""
            Layout.fillWidth: true
            Layout.bottomMargin: M3Tokens.spacing.small
            implicitHeight: monBannerRow.implicitHeight + M3Tokens.padding.small * 2
            radius: M3Tokens.shape.medium
            surfaceColor: PersonalizationConfig.selectedMonitorHasLanesOverride()
                ? M3Tokens.color.m3primaryContainer
                : M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerHigh, "high")
            animateRadius: false

            RowLayout {
                id: monBannerRow
                anchors.fill: parent
                anchors.margins: M3Tokens.padding.small
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "monitor"
                    iconSize: M3Tokens.size.iconS
                    color: PersonalizationConfig.selectedMonitorHasLanesOverride() ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                }

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodySmall"
                    color: PersonalizationConfig.selectedMonitorHasLanesOverride() ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                    text: PersonalizationConfig.selectedMonitorHasLanesOverride()
                        ? I18n.tr("Custom widget layout for %1").arg(PersonalizationConfig.selectedMonitorMatch)
                        : I18n.tr("Inheriting base bar layout on %1 — edit any widget to fork").arg(PersonalizationConfig.selectedMonitorMatch)
                }

                M3.Button {
                    visible: PersonalizationConfig.selectedMonitorHasLanesOverride()
                    size: "xs"
                    variant: "text"
                    text: I18n.tr("Restore inherit")
                    onClicked: PersonalizationConfig.clearBarMonitorLanes()
                }
            }
        }

        M3.Label {
            id: componentsHint

            Layout.fillWidth: true
            Layout.leftMargin: M3Tokens.padding.extraSmall
            Layout.bottomMargin: M3Tokens.spacing.small
            role: "bodySmall"
            color: M3Tokens.color.m3onSurfaceVariant
            text: I18n.tr("Drag onto a card edge to reorder, or onto its center to merge into a capsule group. Click any card to customize.")
            wrapMode: Text.Wrap

            SettingsSearchAnchor {
                target: componentsHint
                anchorId: "bar.modules.components"
            }
        }

        BarSectionGrid {
            id: sectionGrid

            Layout.fillWidth: true
            widgetCatalog: BarWidgetRegistry
            dragCoordinator: listDrag
            onAddRequested: (zone, groupUid) => root.openPickerFor(zone, groupUid)
            onConfigureRequested: uid => root.widgetEditorRequested(uid)
            onGroupEditorRequested: groupUid => root.groupEditorRequested(groupUid)
        }

        PreferenceHeader {
            text: I18n.tr("Indicators & recording")
        }

        PreferenceGroup {
            PreferenceAction {
                icon: "tune"
                text: I18n.tr("Keyboard indicators, clock & recording")
                subtext: I18n.tr("Popups, horizontal clock style, and recording folders")
                onClicked: root.islandRequested()
            }
        }
    }

    // Floating drag preview ghost above all lane cards (elevation 3 transient overlay).
    M3.Surface {
        visible: listDrag.active
        x: Math.max(0, Math.min(root.width - width, listDrag.pointerX - width / 2))
        y: listDrag.pointerY - height / 2
        width: Math.min(M3Tokens.dp(260), root.width * 0.7)
        implicitHeight: ghostRow.implicitHeight + M3Tokens.padding.small * 2
        height: implicitHeight
        radius: M3Tokens.shape.medium
        elevation: 3
        surfaceColor: listDrag.combineTargetUid !== "" ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3secondaryContainer
        opacity: 0.96
        z: 1000
        animateRadius: false

        RowLayout {
            id: ghostRow

            anchors.fill: parent
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: listDrag.combineTargetUid !== "" ? "workspaces" : listDrag.dragIcon
                iconSize: M3Tokens.size.iconS
                fill: 1
                color: listDrag.combineTargetUid !== "" ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSecondaryContainer
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                M3.Label {
                    Layout.fillWidth: true
                    role: "labelLarge"
                    emphasized: true
                    color: listDrag.combineTargetUid !== "" ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSecondaryContainer
                    text: listDrag.dragLabel
                    elide: Text.ElideRight
                }

                M3.Label {
                    visible: listDrag.combineTargetUid !== ""
                    Layout.fillWidth: true
                    role: "labelSmall"
                    color: M3Tokens.color.m3onPrimaryContainer
                    text: I18n.tr("Drop to group with %1").arg(listDrag.combineTargetLabel)
                    elide: Text.ElideRight
                }
            }
        }
    }

    BarWidgetPickerPopup {
        id: widgetPicker

        onWidgetSelected: (widgetId, targetZone) => {
            if (root.pickerTargetGroupUid) {
                if (widgetId !== "island" && widgetId !== "capsuleGroup")
                    PersonalizationConfig.addBarEntryToGroup(root.pickerTargetGroupUid, widgetId, -1);
                root.pickerTargetGroupUid = "";
            } else {
                PersonalizationConfig.addBarEntry(targetZone, widgetId);
            }
        }
    }
}
