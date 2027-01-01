pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.preferences

// Compact multi-bar switcher, per-monitor override strip, and one-click style
// preset selector (Noctalia v5 settings_bar_management pattern on pure M3E).
ColumnLayout {
    id: root

    property string editingBarId: ""
    property string renameDraft: ""
    property string confirmDeleteBarId: ""
    property bool showAddMonitor: false

    readonly property var configs: Array.isArray(PersonalizationConfig.barConfigs) ? PersonalizationConfig.barConfigs : []
    readonly property var baseConfig: PersonalizationConfig.selectedBaseBarConfig ? PersonalizationConfig.selectedBaseBarConfig() : PersonalizationConfig.activeBarConfig()
    readonly property var activeConfig: PersonalizationConfig.activeBarConfig()
    readonly property string selectedId: String(root.baseConfig?.id ?? "")
    readonly property string selectedMonitor: String(PersonalizationConfig.selectedMonitorMatch || "")
    readonly property bool editingMonitor: root.selectedMonitor !== ""
    readonly property var monitorOverrides: Array.isArray(root.baseConfig?.monitorOverrides) ? root.baseConfig.monitorOverrides : []
    readonly property bool selectedEnabled: root.activeConfig ? root.activeConfig.enabled !== false : true
    readonly property bool selectedCanDelete: !root.editingMonitor && root.selectedId !== "" && root.selectedId !== "default" && root.configs.length > 1
    readonly property bool isRenaming: root.editingBarId !== "" && root.editingBarId === root.selectedId
    readonly property bool isConfirmingDelete: root.confirmDeleteBarId !== "" && root.confirmDeleteBarId === root.selectedId
    readonly property bool allBarsDisabled: root.configs.length > 0 && !root.configs.some(cfg => cfg.enabled !== false)

    readonly property int selectedIndex: {
        for (let i = 0; i < root.configs.length; ++i) {
            if (String(root.configs[i]?.id ?? "") === root.selectedId)
                return i;
        }
        return 0;
    }

    readonly property var switcherModel: root.configs.map(cfg => ({
        "label": String(cfg?.name || "Bar"),
        "value": String(cfg?.id ?? ""),
        "icon": cfg?.enabled === false ? "visibility_off" : ""
    }))

    readonly property var availableScreensToAdd: {
        const used = root.monitorOverrides.map(o => o.match);
        const list = [];
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; ++i) {
            const name = String(screens[i]?.name || "");
            if (name && used.indexOf(name) === -1)
                list.push(name);
        }
        return list;
    }

    function edgeLabel(position): string {
        switch (position) {
        case "bottom": return I18n.tr("Bottom");
        case "left": return I18n.tr("Left");
        case "right": return I18n.tr("Right");
        default: return I18n.tr("Top");
        }
    }

    function edgeIcon(position): string {
        switch (position) {
        case "bottom": return "bottom_panel_open";
        case "left": return "left_panel_open";
        case "right": return "right_panel_open";
        default: return "top_panel_open";
        }
    }

    function barSummary(cfg): string {
        if (!cfg)
            return "";
        const axes = cfg.axes || {};
        const pos = String(axes.position || "top");
        const parts = [];
        if (cfg.enabled === false)
            parts.push(I18n.tr("Hidden"));
        parts.push(root.edgeLabel(pos));
        parts.push(Math.round(Number(axes.thickness ?? 36)) + " px");
        parts.push(axes.splitSections ? I18n.tr("Split sections") : I18n.tr("Continuous"));
        if (root.editingMonitor)
            parts.push(I18n.tr("Monitor override: %1").arg(root.selectedMonitor));
        else {
            const screens = axes.screenList ?? [];
            parts.push(screens.length === 0 ? I18n.tr("All screens") : (screens.length === 1 ? I18n.tr("1 screen") : I18n.tr("%1 screens").arg(screens.length)));
        }
        return parts.join(" · ");
    }

    function beginRename(): void {
        if (!root.baseConfig)
            return;
        root.confirmDeleteBarId = "";
        root.renameDraft = String(root.baseConfig.name || "Bar");
        root.editingBarId = root.selectedId;
    }

    function commitRename(): void {
        const id = root.editingBarId;
        const name = root.renameDraft.trim();
        root.editingBarId = "";
        if (id && name.length > 0)
            PersonalizationConfig.renameBarConfig(id, name);
    }

    function createBar(): void {
        if (root.configs.length >= 4)
            return;
        const newId = PersonalizationConfig.addBarConfig();
        if (newId)
            PersonalizationConfig.selectBar(newId);
    }

    Layout.fillWidth: true
    spacing: M3Tokens.spacing.small

    // Multi-bar switcher row (2+ bars)
    RowLayout {
        visible: root.configs.length > 1
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        Flickable {
            Layout.fillWidth: true
            implicitHeight: barSwitcher.implicitHeight
            contentWidth: barSwitcher.implicitWidth
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick

            M3.ButtonGroup {
                id: barSwitcher
                variant: "connected"
                size: "xs"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.switcherModel
                selectedIndex: root.selectedIndex
                onItemClicked: idx => {
                    const id = String(root.configs[idx]?.id ?? "");
                    if (id)
                        PersonalizationConfig.selectBar(id);
                }
            }
        }

        M3.Button {
            visible: root.configs.length < 4
            size: "xs"
            variant: "tonal"
            icon: "add"
            text: I18n.tr("Add")
            onClicked: root.createBar()
        }
    }

    // Active bar summary + actions card
    ConnectedRect {
        Layout.fillWidth: true
        first: true
        last: true
        tonalElevation: 2
        implicitHeight: cardCol.implicitHeight + M3Tokens.padding.medium * 2
        opacity: root.selectedEnabled ? 1 : M3Tokens.stateOpacity.disabledContent

        ColumnLayout {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: root.edgeIcon(String(root.activeConfig?.axes?.position || "top"))
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: root.selectedEnabled ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    M3.Label {
                        Layout.fillWidth: true
                        role: "titleSmall"
                        emphasized: true
                        color: M3Tokens.color.m3onSurface
                        text: root.editingMonitor
                            ? (String(root.baseConfig?.name || "Bar") + " / " + root.selectedMonitor)
                            : String(root.baseConfig?.name || "Bar")
                        elide: Text.ElideRight
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "labelSmall"
                        color: M3Tokens.color.m3onSurfaceVariant
                        text: root.barSummary(root.activeConfig)
                        elide: Text.ElideRight
                    }
                }

                M3.IconButton {
                    visible: !root.editingMonitor && root.configs.length === 1
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "standard"
                    icon: "add"
                    accessibleName: I18n.tr("Add bar")
                    onClicked: root.createBar()
                }

                M3.IconButton {
                    id: monitorToggleBtn
                    size: "xs"
                    widthVariant: "narrow"
                    variant: root.showAddMonitor ? "tonal" : "standard"
                    icon: "monitor"
                    accessibleName: I18n.tr("Per-monitor override")
                    onClicked: root.showAddMonitor = !root.showAddMonitor

                    PopupToolTip {
                        extraVisibleCondition: monitorToggleBtn.hovered
                        text: monitorToggleBtn.accessibleName
                    }
                }

                M3.IconButton {
                    visible: !root.editingMonitor
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "standard"
                    icon: "edit"
                    accessibleName: I18n.tr("Rename bar")
                    onClicked: root.beginRename()
                }

                M3.IconButton {
                    visible: root.selectedCanDelete
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "standard"
                    tone: "error"
                    icon: "delete"
                    accessibleName: I18n.tr("Delete bar")
                    onClicked: root.confirmDeleteBarId = root.selectedId
                }

                M3.Switch {
                    checked: root.selectedEnabled
                    onToggled: {
                        if (root.editingMonitor)
                            PersonalizationConfig.setBarMonitorEnabled(!root.selectedEnabled);
                        else
                            PersonalizationConfig.setBarEnabled(root.selectedId, !root.selectedEnabled);
                    }
                }
            }

            // Inline rename row
            RowLayout {
                visible: root.isRenaming
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                M3.TextField {
                    Layout.fillWidth: true
                    text: root.renameDraft
                    onTextChanged: root.renameDraft = text
                    onAccepted: root.commitRename()
                }
                M3.Button {
                    size: "xs"
                    variant: "filled"
                    text: I18n.tr("Save")
                    onClicked: root.commitRename()
                }
                M3.Button {
                    size: "xs"
                    variant: "text"
                    text: I18n.tr("Cancel")
                    onClicked: root.editingBarId = ""
                }
            }

            // Inline delete confirmation
            RowLayout {
                visible: root.isConfirmingDelete
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                M3.Label {
                    Layout.fillWidth: true
                    role: "bodySmall"
                    color: M3Tokens.color.m3error
                    text: I18n.tr("Delete this bar configuration?")
                }
                M3.Button {
                    size: "xs"
                    variant: "text"
                    text: I18n.tr("Cancel")
                    onClicked: root.confirmDeleteBarId = ""
                }
                M3.Button {
                    size: "xs"
                    variant: "filled"
                    text: I18n.tr("Delete")
                    onClicked: {
                        const id = root.confirmDeleteBarId;
                        root.confirmDeleteBarId = "";
                        PersonalizationConfig.deleteBarConfig(id);
                    }
                }
            }

            // Per-Monitor override strip (shown when overrides exist or user toggles Add)
            Flow {
                visible: root.monitorOverrides.length > 0 || root.showAddMonitor
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                M3.Button {
                    size: "xs"
                    variant: !root.editingMonitor ? "filled" : "tonal"
                    icon: "devices"
                    text: I18n.tr("Base")
                    onClicked: PersonalizationConfig.selectBarMonitor("")
                }

                Repeater {
                    model: root.monitorOverrides
                    delegate: Row {
                        required property var modelData
                        spacing: 2

                        M3.Button {
                            size: "xs"
                            variant: root.selectedMonitor === modelData.match ? "filled" : "tonal"
                            icon: "monitor"
                            text: modelData.match
                            onClicked: PersonalizationConfig.selectBarMonitor(modelData.match)
                        }
                        M3.IconButton {
                            visible: root.selectedMonitor === modelData.match
                            size: "xs"
                            widthVariant: "narrow"
                            variant: "standard"
                            tone: "error"
                            icon: "close"
                            accessibleName: I18n.tr("Delete monitor override")
                            onClicked: PersonalizationConfig.deleteBarMonitorOverride(root.selectedId, modelData.match)
                        }
                    }
                }

                M3.Button {
                    size: "xs"
                    variant: "text"
                    icon: "add"
                    text: I18n.tr("Monitor")
                    onClicked: root.showAddMonitor = !root.showAddMonitor
                }
            }

            // Quick monitor selector strip
            Flow {
                visible: root.showAddMonitor
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                Repeater {
                    model: root.availableScreensToAdd
                    delegate: M3.Button {
                        required property string modelData
                        size: "xs"
                        variant: "tonal"
                        icon: "monitor"
                        text: modelData
                        onClicked: {
                            PersonalizationConfig.addBarMonitorOverride(root.selectedId, modelData);
                            PersonalizationConfig.selectBarMonitor(modelData);
                            root.showAddMonitor = false;
                        }
                    }
                }

                M3.TextField {
                    id: customMonitorField
                    implicitWidth: M3Tokens.dp(150)
                    placeholderText: I18n.tr("e.g. DP-1")
                    onAccepted: {
                        const m = String(customMonitorField.text || "").trim();
                        if (m) {
                            PersonalizationConfig.addBarMonitorOverride(root.selectedId, m);
                            PersonalizationConfig.selectBarMonitor(m);
                            customMonitorField.text = "";
                            root.showAddMonitor = false;
                        }
                    }
                }
            }

            M3.Label {
                visible: root.allBarsDisabled
                Layout.fillWidth: true
                role: "bodySmall"
                color: M3Tokens.color.m3error
                text: I18n.tr("All bars are currently hidden.")
            }
        }
    }
}
