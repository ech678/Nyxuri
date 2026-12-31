// Adapted from references/iNiR/modules/ii/sidebarRight/quickToggles/AndroidQuickPanel.qml (Fork & Trim -> Material You / NexusStyle).
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.media
import qs.services.net
import qs.services.system
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    signal subViewRequested(string view, bool openSidebar)

    property bool editMode: false
    property real pullExpansion: 0
    readonly property bool capturesWheel: editMode
    readonly property real panelPadding: 0
    readonly property real tileSpacing: M3Tokens.spacing.small
    readonly property real baseCellHeight: M3Tokens.dp(64)
    readonly property int toggleColumns: Math.max(2, Math.min(4, Math.floor((width - panelPadding * 2 + tileSpacing) / (baseCellHeight * 1.25 + tileSpacing))))
    readonly property real baseCellWidth: {
        const availableWidth = Math.max(0, width - panelPadding * 2 - tileSpacing * (toggleColumns - 1));
        return Math.max(baseCellHeight, availableWidth / toggleColumns);
    }

    function rowCellWidth(rowData) {
        if (!Array.isArray(rowData) || rowData.length === 0)
            return root.baseCellWidth;
        let units = 0;
        for (let i = 0; i < rowData.length; i += 1)
            units += Math.min(root.toggleColumns, Math.max(1, root.sizeForToggle(rowData[i])));
        const availableWidth = Math.max(0, root.width - root.panelPadding * 2 - root.tileSpacing * Math.max(0, units - 1));
        return units > 0 ? availableWidth / units : root.baseCellWidth;
    }

    readonly property var toggleRows: rowsForToggles(QuickToggleConfig.toggles)
    readonly property var toggleRowKeys: toggleRows.map((row, index) => index)
    readonly property var unusedToggles: {
        const used = QuickToggleConfig.toggles;
        return QuickToggleConfig.availableTypes.filter(type => !used.some(t => t && t.type === type)).map(type => ({
                    "type": type,
                    "size": 1
                }));
    }
    readonly property var unusedToggleRows: rowsForToggles(unusedToggles)
    readonly property var unusedRowKeys: unusedToggleRows.map((row, index) => index)

    function sizeForToggle(toggle) {
        return Number(toggle && toggle.size) === 2 ? 2 : 1;
    }

    function rowsForToggles(togglesList) {
        const rows = [];
        let row = [];
        let totalSize = 0;

        for (let i = 0; i < togglesList.length; i += 1) {
            const toggle = togglesList[i];
            if (!toggle)
                continue;

            const size = Math.min(root.toggleColumns, Math.max(1, root.sizeForToggle(toggle)));
            if (totalSize + size > root.toggleColumns && row.length > 0) {
                rows.push(row);
                row = [];
                totalSize = 0;
            }

            row.push(toggle);
            totalSize += size;
        }

        if (row.length > 0)
            rows.push(row);

        return rows;
    }

    function hasAltActionForType(type) {
        return type === "network" || type === "bluetooth" || type === "caffeine" || type === "audio" || type === "mic" || type === "night";
    }

    function titleForType(type) {
        switch (type) {
        case "night":
            return I18n.tr("Night Mode");
        case "network":
            return I18n.tr("Network");
        case "bluetooth":
            return I18n.tr("Bluetooth");
        case "caffeine":
            return I18n.tr("Caffeine");
        case "mic":
            return I18n.tr("Microphone");
        case "audio":
            return I18n.tr("Sound");
        case "theme":
            return I18n.tr("Appearance");
        case "dnd":
            return I18n.tr("Do not disturb");
        default:
            return type;
        }
    }

    function subtitleForType(type) {
        switch (type) {
        case "night":
            return !DisplayColor.available ? I18n.tr("Unavailable") : DisplayColor.preferences.nightEnabled ? I18n.tr("%1 K").arg(DisplayColor.schedule.temperature) : "";
        case "network":
            if (!NetworkService.available)
                return I18n.tr("Unavailable");
            if (!NetworkService.wifiAvailable)
                return I18n.tr("No Wi-Fi device");
            return NetworkService.wifiEnabled ? NetworkService.activeConnection : I18n.tr("Off");
        case "bluetooth":
            if (!BluetoothService.available)
                return I18n.tr("Unavailable");
            if (!BluetoothService.enabled)
                return I18n.tr("Off");
            return BluetoothService.connected ? (BluetoothService.connectedName || I18n.tr("Connected")) : I18n.tr("On");
        case "caffeine":
            return IdleInhibitorService.isInhibited ? I18n.tr("Keep awake") : I18n.tr("Normal sleep");
        case "mic":
            return VolumeService.sourceMuted ? I18n.tr("Muted") : I18n.tr("On");
        case "audio":
            return VolumeService.sinkMuted ? I18n.tr("Muted") : Math.round(VolumeService.sinkVolume * 100) + "%";
        case "theme":
            return PersonalizationConfig.themeMode === "dark" ? I18n.tr("Dark") : I18n.tr("Light");
        case "dnd":
            return UiPreferences.dndEnabled ? I18n.tr("On") : I18n.tr("Off");
        default:
            return "";
        }
    }

    function iconForType(type) {
        switch (type) {
        case "night":
            return "nightlight";
        case "network":
            return NetworkService.wifiMaterialSymbol;
        case "bluetooth":
            return BluetoothService.connected ? "bluetooth_connected" : BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled";
        case "caffeine":
            return "coffee";
        case "mic":
            return VolumeService.sourceMuted ? "mic_off" : "mic";
        case "audio":
            return VolumeService.sinkMuted || VolumeService.sinkVolume <= 0 ? "volume_off" : "volume_up";
        case "theme":
            return PersonalizationConfig.themeMode === "dark" ? "dark_mode" : "light_mode";
        case "dnd":
            return UiPreferences.dndEnabled ? "notifications_paused" : "notifications";
        default:
            return "toggle_off";
        }
    }

    function toggledForType(type) {
        switch (type) {
        case "night":
            return DisplayColor.preferences.nightEnabled;
        case "network":
            return NetworkService.wifiEnabled;
        case "bluetooth":
            return BluetoothService.enabled;
        case "caffeine":
            return IdleInhibitorService.isInhibited;
        case "mic":
            return !VolumeService.sourceMuted;
        case "audio":
            return !VolumeService.sinkMuted && VolumeService.sinkVolume > 0;
        case "theme":
            return PersonalizationConfig.themeMode === "dark";
        case "dnd":
            return UiPreferences.dndEnabled;
        default:
            return false;
        }
    }

    function availableForType(type) {
        switch (type) {
        case "night":
            return DisplayColor.ready && DisplayColor.available;
        case "network":
            return NetworkService.available && NetworkService.wifiAvailable;
        case "bluetooth":
            return BluetoothService.available;
        default:
            return true;
        }
    }

    function triggerType(type) {
        switch (type) {
        case "night":
            DisplayColor.setPreference("nightEnabled", !DisplayColor.preferences.nightEnabled);
            break;
        case "network":
            NetworkService.toggleWifi();
            break;
        case "bluetooth":
            BluetoothService.toggle();
            break;
        case "caffeine":
            IdleInhibitorService.manualToggle();
            break;
        case "mic":
            VolumeService.toggleSourceMute();
            break;
        case "audio":
            VolumeService.toggleSinkMute();
            break;
        case "theme":
            ThemeService.setThemeMode(PersonalizationConfig.themeMode === "dark" ? "light" : "dark");
            break;
        case "dnd":
            UiPreferences.toggleDnd();
            break;
        }
    }

    function altType(type) {
        let view = "";
        if (type === "network")
            view = "network";
        else if (type === "bluetooth")
            view = "bluetooth";
        else if (type === "caffeine")
            view = "idle";
        else if (type === "audio")
            view = "audio";
        else if (type === "mic")
            view = "microphone";
        else if (type === "night")
            view = "night";

        if (view.length === 0)
            return;
        root.subViewRequested(view, true);
    }

    function tooltipForType(type, unused) {
        if (unused)
            return titleForType(type) + I18n.tr("\nClick to add");
        const subtitle = subtitleForType(type);
        const base = titleForType(type) + (subtitle ? " · " + subtitle : "");
        if (root.editMode)
            return base + I18n.tr("\nClick to hide · Right-click to resize · Scroll to reorder");
        if (root.hasAltActionForType(type))
            return base + I18n.tr("\nRight-click to open the details panel");
        return base;
    }

    function capturesWheelAt(x, y) {
        if (!capturesWheel)
            return false;
        return x >= 0 && x <= width && y >= 0 && y <= height;
    }

    Layout.fillWidth: true
    implicitHeight: contentColumn.implicitHeight

    Behavior on implicitHeight {
        enabled: M3Motion.activeFor(root)
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Column {
        id: contentColumn

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: root.panelPadding
        }
        spacing: root.tileSpacing

        Column {
            id: usedRows
            width: parent.width
            spacing: root.tileSpacing

            Repeater {
                model: ScriptModel {
                    values: root.toggleRowKeys
                }

                QuickToggleGroup {
                    id: toggleRow
                    width: parent.width

                    required property int modelData
                    readonly property var rowData: root.toggleRows[modelData] || []
                    readonly property real unitWidth: root.rowCellWidth(rowData)

                    spacing: root.tileSpacing

                    Repeater {
                        model: ScriptModel {
                            values: toggleRow.rowData
                            objectProp: "type"
                        }

                        QuickToggleButton {
                            required property var modelData
                            required property int index

                            readonly property string toggleType: modelData.type
                            readonly property int toggleSize: root.sizeForToggle(modelData)

                            title: root.titleForType(toggleType)
                            subtitle: root.subtitleForType(toggleType)
                            iconName: root.iconForType(toggleType)
                            toggled: root.toggledForType(toggleType)
                            available: root.availableForType(toggleType)
                            expanded: toggleSize === 2
                            editMode: root.editMode
                            isUnused: false
                            hasAltAction: root.hasAltActionForType(toggleType)
                            baseCellWidth: toggleRow.unitWidth
                            baseCellHeight: root.baseCellHeight
                            cellSpacing: root.tileSpacing
                            cellSize: toggleSize
                            tooltipText: root.tooltipForType(toggleType, false)

                            onTriggered: {
                                if (!root.editMode)
                                    root.triggerType(toggleType);
                            }

                            onAltTriggered: {
                                if (root.editMode)
                                    QuickToggleConfig.toggleSize(toggleType);
                                else
                                    root.altType(toggleType);
                            }

                            onToggleEnabledRequested: QuickToggleConfig.toggleEnabled(toggleType)

                            onWheelMoved: delta => {
                                if (root.editMode)
                                    QuickToggleConfig.move(toggleType, delta < 0 ? 1 : -1);
                            }
                        }
                    }
                }
            }
        }

        // Edit mode drawer: reset + unused quick toggles tray (from iNiR AndroidQuickPanel)
        Column {
            width: parent.width
            visible: root.editMode
            spacing: M3Tokens.spacing.small

            Rectangle {
                width: parent.width
                height: 1
                color: M3Tokens.color.m3outlineVariant
                opacity: 0.5
            }

            RowLayout {
                width: parent.width
                spacing: M3Tokens.spacing.small

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodySmall"
                    text: I18n.tr("Tap to add/hide · Right-click to resize · Scroll to reorder")
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideRight
                }

                M3.Button {
                    size: "s"
                    variant: "tonal"
                    text: I18n.tr("Reset")
                    onClicked: QuickToggleConfig.resetDefaults()
                }
            }

            Column {
                id: unusedRows
                width: parent.width
                visible: root.unusedToggles.length > 0
                spacing: root.tileSpacing

                Repeater {
                    model: ScriptModel {
                        values: root.unusedRowKeys
                    }

                    QuickToggleGroup {
                        id: unusedRow
                        width: parent.width

                        required property int modelData
                        readonly property var rowData: root.unusedToggleRows[modelData] || []

                        spacing: root.tileSpacing

                        Repeater {
                            model: ScriptModel {
                                values: unusedRow.rowData
                                objectProp: "type"
                            }

                            QuickToggleButton {
                                required property var modelData

                                readonly property string toggleType: modelData.type

                                title: root.titleForType(toggleType)
                                iconName: root.iconForType(toggleType)
                                toggled: false
                                expanded: false
                                editMode: true
                                isUnused: true
                                hasAltAction: false
                                baseCellWidth: root.baseCellWidth
                                baseCellHeight: root.baseCellHeight
                                cellSpacing: root.tileSpacing
                                cellSize: 1
                                tooltipText: root.tooltipForType(toggleType, true)

                                onToggleEnabledRequested: QuickToggleConfig.toggleEnabled(toggleType)
                            }
                        }
                    }
                }
            }
        }
    }
}
