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

// Compact multi-bar switcher & active-bar management strip (Noctalia
// settings_bar_management pattern on pure M3 Expressive tokens):
// - 2–4 bars show a single connected ButtonGroup switcher + Add button
// - Active bar card summarizes edge, thickness, screens, and Island status in
//   one compact row with inline Add (when single bar), Rename, guarded Delete
//   confirmation strip, and enable Switch.
ColumnLayout {
    id: root

    property string editingBarId: ""
    property string renameDraft: ""
    property string confirmDeleteBarId: ""

    readonly property var configs: Array.isArray(PersonalizationConfig.barConfigs) ? PersonalizationConfig.barConfigs : []
    readonly property var selectedConfig: PersonalizationConfig.activeBarConfig()
    readonly property string selectedId: String(root.selectedConfig?.id ?? "")
    readonly property bool selectedEnabled: root.selectedConfig ? root.selectedConfig.enabled !== false : true
    readonly property bool selectedCanDelete: root.selectedId !== "" && root.selectedId !== "default" && root.configs.length > 1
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

    function edgeLabel(position): string {
        switch (position) {
        case "bottom":
            return I18n.tr("Bottom");
        case "left":
            return I18n.tr("Left");
        case "right":
            return I18n.tr("Right");
        default:
            return I18n.tr("Top");
        }
    }

    function edgeIcon(position): string {
        switch (position) {
        case "bottom":
            return "bottom_panel_open";
        case "left":
            return "left_panel_open";
        case "right":
            return "right_panel_open";
        default:
            return "top_panel_open";
        }
    }

    function barSummary(cfg): string {
        if (!cfg)
            return "";
        const axes = cfg.axes || {};
        const pos = String(axes.position || "top");
        const isHoriz = pos === "top" || pos === "bottom";
        const thickness = isHoriz ? (axes.barThickness ?? 36) : (axes.verticalThickness ?? 36);
        const parts = [];
        if (cfg.enabled === false)
            parts.push(I18n.tr("Hidden"));
        parts.push(root.edgeLabel(pos));
        parts.push(Math.round(Number(thickness)) + " px");
        const screens = axes.screenList ?? [];
        if (screens.length === 0)
            parts.push(I18n.tr("All screens"));
        else
            parts.push(screens.length === 1 ? I18n.tr("1 screen") : I18n.tr("%1 screens").arg(screens.length));
        const hasIsland = ["left", "middle", "right"].some(zone => (cfg?.lanes?.[zone] ?? []).some(entry => entry.widgetId === "island"));
        if (hasIsland)
            parts.push(I18n.tr("Island"));
        return parts.join(" · ");
    }

    function beginRename(): void {
        if (!root.selectedConfig)
            return;
        root.confirmDeleteBarId = "";
        root.renameDraft = String(root.selectedConfig.name || "Bar");
        root.editingBarId = root.selectedId;
        Qt.callLater(() => {
            if (renameField && renameField.visible) {
                renameField.focusInput();
                if (renameField.inputItem && typeof renameField.inputItem.selectAll === "function")
                    renameField.inputItem.selectAll();
            }
        });
    }

    function commitRename(): void {
        const id = root.editingBarId;
        const name = root.renameDraft.trim();
        root.editingBarId = "";
        if (id && name.length > 0)
            PersonalizationConfig.renameBarConfig(id, name);
    }

    function requestDelete(): void {
        if (!root.selectedCanDelete)
            return;
        root.editingBarId = "";
        root.confirmDeleteBarId = root.selectedId;
    }

    function confirmDelete(): void {
        const id = root.confirmDeleteBarId;
        root.confirmDeleteBarId = "";
        if (id)
            PersonalizationConfig.deleteBarConfig(id);
    }

    function createBar(): void {
        if (root.configs.length >= 4)
            return;
        root.editingBarId = "";
        root.confirmDeleteBarId = "";
        const newId = PersonalizationConfig.addBarConfig();
        if (newId)
            PersonalizationConfig.selectBar(newId);
    }

    onSelectedIdChanged: {
        if (root.editingBarId && root.editingBarId !== root.selectedId)
            root.editingBarId = "";
        if (root.confirmDeleteBarId && root.confirmDeleteBarId !== root.selectedId)
            root.confirmDeleteBarId = "";
    }

    Layout.fillWidth: true
    spacing: M3Tokens.spacing.small

    // Multi-bar switcher row (only rendered when 2+ bars exist).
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
            accessibleName: I18n.tr("Add bar")
            onClicked: root.createBar()
        }
    }

    // Active bar summary & inline management card.
    ConnectedRect {
        Layout.fillWidth: true
        first: true
        last: true
        tonalElevation: 2
        implicitHeight: cardCol.implicitHeight + M3Tokens.padding.medium * 2
        opacity: root.selectedEnabled ? 1 : M3Tokens.stateOpacity.disabledContent

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.fast
            }
        }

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
                    text: root.edgeIcon(String(root.selectedConfig?.axes?.position || "top"))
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
                        text: String(root.selectedConfig?.name || "Bar")
                        elide: Text.ElideRight
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "labelSmall"
                        color: M3Tokens.color.m3onSurfaceVariant
                        text: root.barSummary(root.selectedConfig)
                        elide: Text.ElideRight
                    }
                }

                M3.Button {
                    visible: root.configs.length === 1 && !root.isRenaming && !root.isConfirmingDelete
                    size: "xs"
                    variant: "tonal"
                    icon: "add"
                    text: I18n.tr("Add")
                    accessibleName: I18n.tr("Add bar")
                    onClicked: root.createBar()
                }

                M3.IconButton {
                    id: renameBtn

                    visible: !root.isConfirmingDelete
                    size: "xs"
                    variant: root.isRenaming ? "tonal" : "standard"
                    icon: root.isRenaming ? "check" : "edit"
                    accessibleName: root.isRenaming ? I18n.tr("Save") : I18n.tr("Rename")
                    onClicked: {
                        if (root.isRenaming)
                            root.commitRename();
                        else
                            root.beginRename();
                    }

                    PopupToolTip {
                        extraVisibleCondition: renameBtn.hovered
                        text: renameBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: cancelRenameBtn

                    visible: root.isRenaming
                    size: "xs"
                    variant: "standard"
                    icon: "close"
                    accessibleName: I18n.tr("Cancel")
                    onClicked: root.editingBarId = ""

                    PopupToolTip {
                        extraVisibleCondition: cancelRenameBtn.hovered
                        text: cancelRenameBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: deleteBtn

                    visible: root.selectedCanDelete && !root.isRenaming && !root.isConfirmingDelete
                    size: "xs"
                    variant: "standard"
                    tone: "error"
                    icon: "delete"
                    accessibleName: I18n.tr("Delete bar")
                    onClicked: root.requestDelete()

                    PopupToolTip {
                        extraVisibleCondition: deleteBtn.hovered
                        text: deleteBtn.accessibleName
                    }
                }

                M3.Switch {
                    id: barEnableSwitch

                    Layout.alignment: Qt.AlignVCenter
                    checkedIcon: "check"
                    checked: root.selectedEnabled
                    accessibleName: I18n.tr("Enable bar")
                    onToggled: checked => {
                        if (root.selectedId)
                            PersonalizationConfig.setBarEnabled(root.selectedId, checked);
                    }
                }
            }

            // Inline rename editor.
            RowLayout {
                visible: root.isRenaming
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                M3.TextField {
                    id: renameField

                    Layout.fillWidth: true
                    variant: "outlined"
                    label: I18n.tr("Bar name")
                    placeholderText: I18n.tr("Bar name")
                    text: root.renameDraft
                    onTextEdited: edited => root.renameDraft = edited
                    onAccepted: root.commitRename()
                    Keys.onEscapePressed: root.editingBarId = ""
                }
            }

            // Guarded inline delete confirmation (Noctalia makeConfirmPanel pattern).
            M3.Surface {
                visible: root.isConfirmingDelete
                Layout.fillWidth: true
                implicitHeight: confirmRow.implicitHeight + M3Tokens.padding.small * 2
                radius: M3Tokens.innerRadius(M3Tokens.shape.extraLarge, M3Tokens.padding.medium)
                surfaceColor: M3Tokens.color.m3errorContainer
                animateRadius: false

                RowLayout {
                    id: confirmRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.medium
                    anchors.rightMargin: M3Tokens.padding.medium
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: "warning"
                        iconSize: M3Tokens.size.iconS
                        fill: 1
                        color: M3Tokens.color.m3onErrorContainer
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        emphasized: true
                        color: M3Tokens.color.m3onErrorContainer
                        text: I18n.tr("Delete “%1”?").arg(String(root.selectedConfig?.name || "Bar"))
                        elide: Text.ElideRight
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
                        tone: "error"
                        icon: "delete"
                        text: I18n.tr("Delete")
                        onClicked: root.confirmDelete()
                    }
                }
            }
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: root.allBarsDisabled
        tone: "warning"
        iconName: "visibility_off"
        message: I18n.tr("All bars are disabled. Use keybinds or the toggle above to show a bar again.")
    }
}
