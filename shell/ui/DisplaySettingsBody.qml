import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

// Shared display settings body used by both QuickSettings DisplayContent and
// the top-level Settings DisplayPage.
ColumnLayout {
    id: root

    property bool compact: false
    property var inputRegionService: PopupInputRegionService

    property var draftMonitors: []
    property int selectedIndex: 0
    property bool dirty: false

    readonly property var selectedMonitor: (selectedIndex >= 0 && selectedIndex < draftMonitors.length) ? draftMonitors[selectedIndex] : null
    readonly property int activeMonitorCount: {
        let count = 0;
        for (const m of draftMonitors) {
            if (m.active)
                count++;
        }
        return count;
    }

    function syncFromService() {
        root.draftMonitors = DisplayConfigService.cloneDraft();
        if (root.selectedIndex >= root.draftMonitors.length)
            root.selectedIndex = Math.max(0, root.draftMonitors.length - 1);
        root.dirty = false;
    }

    function _updateSelected(patchFn) {
        if (!root.selectedMonitor)
            return;
        const copy = JSON.parse(JSON.stringify(root.draftMonitors));
        patchFn(copy[root.selectedIndex], copy);
        root.draftMonitors = copy;
        root.dirty = true;
    }

    function _resolutionOptions(mon) {
        if (!mon || !Array.isArray(mon.resolutions))
            return [];
        return mon.resolutions.map(r => ({
            value: r.key,
            label: (!root.compact && r.preferred) ? `${r.key} (推荐)` : r.key
        }));
    }

    function _refreshOptions(mon) {
        if (!mon || !mon.modesByResolution)
            return [];
        const list = mon.modesByResolution[mon.resolutionKey] || [];
        return list.map(m => ({
            value: String(m.refreshMhz),
            label: (!root.compact && m.preferred) ? `${m.label} (推荐)` : m.label
        }));
    }

    function _placeRelative(direction) {
        if (root.draftMonitors.length < 2 || !root.selectedMonitor)
            return;
        const otherIdx = root.selectedIndex === 0 ? 1 : 0;
        _updateSelected((sel, all) => {
            const ref = all[otherIdx];
            const selW = Math.round(sel.width / Math.max(0.5, sel.scale || 1));
            const selH = Math.round(sel.height / Math.max(0.5, sel.scale || 1));
            const refW = Math.round(ref.width / Math.max(0.5, ref.scale || 1));
            const refH = Math.round(ref.height / Math.max(0.5, ref.scale || 1));
            if (direction === "left") {
                sel.x = ref.x - selW;
                sel.y = ref.y;
            } else if (direction === "right") {
                sel.x = ref.x + refW;
                sel.y = ref.y;
            } else if (direction === "above") {
                sel.x = ref.x;
                sel.y = ref.y - selH;
            } else if (direction === "below") {
                sel.x = ref.x;
                sel.y = ref.y + refH;
            }
            // Normalize so minimum x/y is >= 0
            let minX = 0;
            let minY = 0;
            for (const m of all) {
                if (m.x < minX) minX = m.x;
                if (m.y < minY) minY = m.y;
            }
            if (minX < 0 || minY < 0) {
                for (const m of all) {
                    m.x -= minX;
                    m.y -= minY;
                }
            }
        });
    }

    spacing: root.compact ? Metrics.spacingS : Metrics.spacingM

    Component.onCompleted: syncFromService()

    Connections {
        target: DisplayConfigService
        function onMonitorsRefreshed() {
            if (!root.dirty)
                root.syncFromService();
        }
        function onHotplugChanged(added, removed) {
            // Always re-sync on physical hotplug so newly connected or
            // disconnected displays appear immediately.
            root.syncFromService();
        }
    }

    // Status & error banners
    InlineStatusBanner {
        Layout.fillWidth: true
        visible: DisplayConfigService.lastError.length > 0
        tone: "error"
        message: DisplayConfigService.lastError
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: DisplayConfigService.statusMessage.length > 0 && !DisplayConfigService.confirmActive
        tone: "info"
        message: DisplayConfigService.statusMessage
    }

    // Inline countdown revert banner in the settings area
    Rectangle {
        Layout.fillWidth: true
        visible: DisplayConfigService.confirmActive
        implicitHeight: confirmCol.implicitHeight + 20
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3tertiaryContainer

        ColumnLayout {
            id: confirmCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Appearance.m3colors.m3onTertiaryContainer
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: Font.Medium
                text: `显示器配置已应用，将在 ${DisplayConfigService.confirmSecondsLeft} 秒后自动还原`
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                ActionButton {
                    text: "立即还原"
                    onClicked: DisplayConfigService.revertChanges()
                }

                ActionButton {
                    text: `保留更改 (${DisplayConfigService.confirmSecondsLeft}s)`
                    filled: true
                    onClicked: DisplayConfigService.confirmChanges()
                }
            }
        }
    }

    // Multi-monitor relative layout canvas (nwg-displays style, full Settings only)
    ConnectedRect {
        Layout.fillWidth: true
        visible: !root.compact && root.draftMonitors.length > 1
        implicitHeight: layoutColumn.implicitHeight + NexusStyle.padding.medium * 2
        color: Appearance.colors.colLayer1

        ColumnLayout {
            id: layoutColumn
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.medium
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    text: "显示器相对位置（点击选中，拖拽或使用下方快捷对齐）"
                    color: Appearance.colors.colOnLayer1
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                id: canvasBox
                Layout.fillWidth: true
                implicitHeight: root.compact ? 120 : 170
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer0
                clip: true

                readonly property real scaleFactor: {
                    let maxW = 1;
                    let maxH = 1;
                    for (const m of root.draftMonitors) {
                        const lw = Math.round(m.width / Math.max(0.5, m.scale || 1));
                        const lh = Math.round(m.height / Math.max(0.5, m.scale || 1));
                        maxW = Math.max(maxW, (m.x || 0) + lw);
                        maxH = Math.max(maxH, (m.y || 0) + lh);
                    }
                    const sx = (width - 24) / Math.max(800, maxW);
                    const sy = (height - 24) / Math.max(600, maxH);
                    return Math.min(sx, sy);
                }

                Repeater {
                    model: root.draftMonitors
                    delegate: Rectangle {
                        id: monBox
                        required property int index
                        required property var modelData

                        readonly property real lw: Math.round(modelData.width / Math.max(0.5, modelData.scale || 1))
                        readonly property real lh: Math.round(modelData.height / Math.max(0.5, modelData.scale || 1))
                        readonly property bool isSelected: index === root.selectedIndex

                        x: 12 + (modelData.x || 0) * canvasBox.scaleFactor
                        y: 12 + (modelData.y || 0) * canvasBox.scaleFactor
                        width: Math.max(44, lw * canvasBox.scaleFactor)
                        height: Math.max(30, lh * canvasBox.scaleFactor)
                        radius: 6
                        color: !modelData.active ? Appearance.colors.colLayer2 : (isSelected ? Appearance.m3colors.m3primaryContainer : Appearance.colors.colLayer1)
                        border.width: isSelected ? 2 : 1
                        border.color: isSelected ? Appearance.m3colors.m3primary : Appearance.colors.colOutlineVariant

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: parent.width - 6
                            spacing: 1
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.name
                                color: monBox.isSelected ? Appearance.m3colors.m3onPrimaryContainer : Appearance.colors.colOnLayer1
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.active ? `${modelData.width}×${modelData.height}` : "已关闭"
                                color: monBox.isSelected ? Appearance.m3colors.m3onPrimaryContainer : Appearance.colors.colSubtext
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            drag.target: parent
                            drag.axis: Drag.XAndYAxis
                            onPressed: root.selectedIndex = monBox.index
                            onReleased: {
                                const newX = Math.max(0, Math.round((monBox.x - 12) / canvasBox.scaleFactor));
                                const newY = Math.max(0, Math.round((monBox.y - 12) / canvasBox.scaleFactor));
                                root._updateSelected((sel) => {
                                    sel.x = newX;
                                    sel.y = newY;
                                });
                            }
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: root.compact ? 2 : 4
                columnSpacing: 6
                rowSpacing: 6
                ActionButton {
                    Layout.fillWidth: true
                    text: "置于左侧"
                    onClicked: root._placeRelative("left")
                }
                ActionButton {
                    Layout.fillWidth: true
                    text: "置于右侧"
                    onClicked: root._placeRelative("right")
                }
                ActionButton {
                    Layout.fillWidth: true
                    text: "置于上方"
                    onClicked: root._placeRelative("above")
                }
                ActionButton {
                    Layout.fillWidth: true
                    text: "置于下方"
                    onClicked: root._placeRelative("below")
                }
            }
        }
    }

    // Monitor selector pills (for quick switching)
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: root.draftMonitors
            delegate: ActionButton {
                required property int index
                required property var modelData
                Layout.fillWidth: true
                text: modelData.name + (modelData.active ? "" : " (关)")
                filled: index === root.selectedIndex
                onClicked: root.selectedIndex = index
            }
        }
    }

    // Selected monitor details
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.selectedMonitor !== null
        spacing: NexusStyle.padding.extraSmall / 2

        PreferenceToggle {
            first: true
            text: "开启此显示器"
            subtext: root.selectedMonitor ? (`${root.selectedMonitor.make} ${root.selectedMonitor.model}`.trim() || root.selectedMonitor.name) : ""
            checked: root.selectedMonitor ? root.selectedMonitor.active : true
            enabled: root.selectedMonitor ? (!root.selectedMonitor.active || root.activeMonitorCount > 1) : false
            onToggled: checked => {
                root._updateSelected(sel => {
                    sel.active = checked;
                });
            }
        }

        PreferenceSelect {
            label: "分辨率"
            inputRegionService: root.inputRegionService
            model: root._resolutionOptions(root.selectedMonitor)
            currentValue: root.selectedMonitor ? root.selectedMonitor.resolutionKey : ""
            enabled: root.selectedMonitor ? root.selectedMonitor.active : false
            onSelected: val => {
                root._updateSelected(sel => {
                    sel.resolutionKey = val;
                    const parts = val.split("x");
                    if (parts.length === 2) {
                        sel.width = Number(parts[0]);
                        sel.height = Number(parts[1]);
                    }
                    const avail = sel.modesByResolution[val] || [];
                    if (avail.length > 0) {
                        const pref = avail.find(m => m.preferred) || avail[0];
                        sel.refreshMhz = pref.refreshMhz;
                        sel.refreshLabel = pref.label;
                    }
                });
            }
        }

        PreferenceSelect {
            label: "刷新率"
            inputRegionService: root.inputRegionService
            model: root._refreshOptions(root.selectedMonitor)
            currentValue: root.selectedMonitor ? String(root.selectedMonitor.refreshMhz) : ""
            enabled: root.selectedMonitor ? root.selectedMonitor.active : false
            onSelected: val => {
                root._updateSelected(sel => {
                    sel.refreshMhz = Number(val);
                    sel.refreshLabel = `${(Number(val) / 1000.0).toFixed(2)} Hz`;
                });
            }
        }

        PreferenceSelect {
            label: "色深"
            subtext: root.compact ? "" : "Niri 暂不支持命令行独立切换 bpc，此处记录偏好"
            inputRegionService: root.inputRegionService
            model: [
                { value: "8bpc", label: root.compact ? "8 bpc" : "8 bpc (默认)" },
                { value: "10bpc", label: root.compact ? "10 bpc" : "10 bpc (广色深)" }
            ]
            currentValue: root.selectedMonitor ? (root.selectedMonitor.colorDepth || "8bpc") : "8bpc"
            enabled: root.selectedMonitor ? root.selectedMonitor.active : false
            onSelected: val => {
                root._updateSelected(sel => {
                    sel.colorDepth = val;
                });
            }
        }

        PreferenceSelect {
            label: "缩放比例"
            last: !(root.selectedMonitor && root.selectedMonitor.vrrSupported)
            inputRegionService: root.inputRegionService
            model: [
                { value: "1", label: root.compact ? "100%" : "100% (1.0x)" },
                { value: "1.25", label: root.compact ? "125%" : "125% (1.25x)" },
                { value: "1.5", label: root.compact ? "150%" : "150% (1.5x)" },
                { value: "1.75", label: root.compact ? "175%" : "175% (1.75x)" },
                { value: "2", label: root.compact ? "200%" : "200% (2.0x)" }
            ]
            currentValue: root.selectedMonitor ? String(root.selectedMonitor.scale) : "1"
            enabled: root.selectedMonitor ? root.selectedMonitor.active : false
            onSelected: val => {
                root._updateSelected(sel => {
                    sel.scale = Number(val);
                });
            }
        }

        PreferenceToggle {
            last: true
            visible: root.selectedMonitor ? root.selectedMonitor.vrrSupported : false
            text: "可变刷新率 (VRR)"
            checked: root.selectedMonitor ? root.selectedMonitor.vrrEnabled : false
            enabled: root.selectedMonitor ? root.selectedMonitor.active : false
            onToggled: checked => {
                root._updateSelected(sel => {
                    sel.vrrEnabled = checked;
                });
            }
        }
    }

    // Bottom action row
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        ActionButton {
            text: "重新检测"
            onClicked: DisplayConfigService.refresh()
        }

        Item { Layout.fillWidth: true }

        ActionButton {
            visible: root.dirty
            text: "重置"
            onClicked: root.syncFromService()
        }

        ActionButton {
            text: DisplayConfigService.busy ? "应用中..." : "应用"
            filled: root.dirty
            enabled: root.dirty && !DisplayConfigService.busy
            onClicked: DisplayConfigService.applyDraft(root.draftMonitors)
        }
    }

    // Confirmation popup dialog during 15s countdown
    MaterialDialog {
        visible: DisplayConfigService.confirmActive
        width: Math.min(340, root.width - 24)
        dialogTitle: "确认显示器设置"
        messageText: `新的显示器配置已生效。如果不确认，将在 ${DisplayConfigService.confirmSecondsLeft} 秒后自动还原为之前的配置。`

        actionsComponent: Component {
            RowLayout {
                spacing: 8
                ActionButton {
                    text: "立即还原"
                    onClicked: DisplayConfigService.revertChanges()
                }
                ActionButton {
                    text: `保留 (${DisplayConfigService.confirmSecondsLeft}s)`
                    filled: true
                    onClicked: DisplayConfigService.confirmChanges()
                }
            }
        }
    }
}
