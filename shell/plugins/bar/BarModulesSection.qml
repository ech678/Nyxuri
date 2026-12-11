import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Modules tab for Bar settings: single unified 3-column chip grid supporting
// reversible capsuleGroups, drag reordering across lanes & groups, plus
// Quick Settings and Island shortcuts.
Item {
    id: root

    signal islandRequested
    signal widgetEditorRequested(string entryUid)
    signal groupEditorRequested(string groupUid)

    property string pickerTargetGroupUid: ""

    BarWidgetCatalog {
        id: widgetCatalog
    }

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
            const gridHit = sectionGrid.dropTargetAt(root, pointerX, pointerY, dragId);
            if (gridHit) {
                targetZone = gridHit.zone;
                targetIndex = gridHit.index;
                targetGroupUid = gridHit.groupUid ? String(gridHit.groupUid) : "";
                return;
            }
            targetZone = "";
            targetGroupUid = "";
            targetIndex = -1;
        }

        function finishDrag(): void {
            const wasActive = active;
            const uid = dragUid;
            const zone = targetZone;
            const groupUid = targetGroupUid;
            let index = targetIndex;
            const srcZone = sourceZone;
            const srcGroup = sourceGroupUid;
            const srcIdx = sourceIndex;
            cancelDrag();
            if (!wasActive || !uid || !zone || index < 0)
                return;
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
        spacing: NexusStyle.padding.small

        PreferenceHeader {
            first: true
            text: I18n.tr("Lanes & capsule groups")
            showReset: true
            resetText: I18n.tr("Reset widgets to default")
            onResetRequested: PersonalizationConfig.resetBarLanes()
        }

        StyledText {
            id: componentsHint

            Layout.fillWidth: true
            Layout.leftMargin: NexusStyle.padding.extraSmall
            Layout.bottomMargin: NexusStyle.padding.small
            text: I18n.tr("Drag widgets between Left, Center, Right sections or into Capsule Groups. Click any chip or right-click a bar capsule to customize.")
            color: Appearance.m3colors.m3onSurfaceVariant
            font.pixelSize: NexusStyle.font.bodySmall
            wrapMode: Text.Wrap

            SettingsSearchAnchor {
                target: componentsHint
                anchorId: "bar.modules.components"
            }
        }

        BarSectionGrid {
            id: sectionGrid

            Layout.fillWidth: true
            widgetCatalog: widgetCatalog
            dragCoordinator: listDrag
            onAddRequested: (zone, groupUid) => root.openPickerFor(zone, groupUid)
            onConfigureRequested: uid => root.widgetEditorRequested(uid)
            onGroupEditorRequested: groupUid => root.groupEditorRequested(groupUid)
        }

        QuickSettingsListCard {
            Layout.topMargin: NexusStyle.padding.small
        }

        PreferenceHeader {
            text: I18n.tr("Island")
        }

        PreferenceGroup {
            PreferenceAction {
                icon: "toggle_off"
                text: I18n.tr("Island settings")
                subtext: I18n.tr("Visibility, satellite, indicators, and clock")
                onClicked: root.islandRequested()
            }
        }
    }

    // Floating drag preview ghost above all lane cards.
    ConnectedRect {
        visible: listDrag.active
        first: true
        last: true
        x: Math.max(0, Math.min(root.width - width, listDrag.pointerX - width / 2))
        y: listDrag.pointerY - height / 2
        width: Math.min(260, root.width * 0.7)
        implicitHeight: ghostRow.implicitHeight + NexusStyle.padding.small * 2
        height: implicitHeight
        color: Appearance.m3colors.m3secondaryContainer
        opacity: 0.92
        z: 1000

        RowLayout {
            id: ghostRow

            anchors.fill: parent
            anchors.leftMargin: NexusStyle.padding.medium
            anchors.rightMargin: NexusStyle.padding.medium
            spacing: NexusStyle.padding.small

            MaterialSymbol {
                text: listDrag.dragIcon
                iconSize: NexusStyle.icon.medium
                fill: 1
                color: Appearance.m3colors.m3onSecondaryContainer
            }

            StyledText {
                Layout.fillWidth: true
                text: listDrag.dragLabel
                color: Appearance.m3colors.m3onSecondaryContainer
                font.pixelSize: NexusStyle.font.bodyMedium
                elide: Text.ElideRight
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
