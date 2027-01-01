pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.preferences

// Unified gesture -> action row (Noctalia v5 GestureActionRow):
// shows the inherited default action as a muted placeholder when unset,
// supports Inherit / Disabled / categorized actions / pure argv exec command.
ConnectedRect {
    id: root

    required property string gesture
    property var configuredSpec: undefined
    property var defaultSpec: "none"
    property bool showInheritOption: true

    signal changed(var spec)

    readonly property var isPreferenceRow: true
    readonly property bool isOverridden: root.configuredSpec !== undefined
    readonly property bool isCustomExec: root.configuredSpec !== undefined && typeof root.configuredSpec === "object" && root.configuredSpec !== null && Array.isArray(root.configuredSpec.exec)
    readonly property string selectedValue: {
        if (!root.isOverridden)
            return "__inherit__";
        if (root.isCustomExec)
            return "__exec__";
        return String(root.configuredSpec);
    }

    readonly property string defaultLabel: BarClickActions.label(root.defaultSpec)
    readonly property var actionOptions: {
        const list = [];
        if (root.showInheritOption)
            list.push({ value: "__inherit__", label: I18n.tr("Default (%1)").arg(root.defaultLabel) });
        const ids = BarClickActions.actionIds || [];
        for (let i = 0; i < ids.length; ++i)
            list.push({ value: ids[i], label: BarClickActions.label(ids[i]) });
        list.push({ value: "__exec__", label: I18n.tr("Custom command (argv)") });
        return list;
    }

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + M3Tokens.padding.small * 2

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            M3.Label {
                Layout.preferredWidth: M3Tokens.dp(120)
                role: "bodyMedium"
                color: root.isOverridden ? M3Tokens.color.m3onSurface : M3Tokens.color.m3onSurfaceVariant
                text: BarClickActions.gestureLabel(root.gesture)
                elide: Text.ElideRight
            }

            M3.IconButton {
                visible: root.isOverridden
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                icon: "restart_alt"
                accessibleName: I18n.tr("Reset to default")
                onClicked: root.changed(undefined)
            }

            PreferenceSelect {
                Layout.fillWidth: true
                label: ""
                model: root.actionOptions
                currentValue: root.selectedValue
                inputRegionService: PopupInputRegionService
                onSelected: val => {
                    const s = String(val);
                    if (s === "__inherit__")
                        root.changed(undefined);
                    else if (s === "__exec__")
                        root.changed({ exec: root.isCustomExec ? root.configuredSpec.exec : ["notify-send", "Bar"] });
                    else
                        root.changed(s);
                }
            }
        }

        RowLayout {
            visible: root.isCustomExec
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            M3.TextField {
                id: argvField
                Layout.fillWidth: true
                placeholderText: I18n.tr("Program and arguments (space separated)")
                text: root.isCustomExec ? root.configuredSpec.exec.join(" ") : ""
                onAccepted: {
                    const parts = String(argvField.text || "").trim().split(/\s+/).filter(Boolean);
                    if (parts.length > 0)
                        root.changed({ exec: parts });
                }
            }

            M3.Button {
                size: "xs"
                variant: "tonal"
                text: I18n.tr("Apply")
                onClicked: {
                    const parts = String(argvField.text || "").trim().split(/\s+/).filter(Boolean);
                    if (parts.length > 0)
                        root.changed({ exec: parts });
                }
            }
        }
    }
}
