pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.services.bar
import qs.ui.containers

// Shared editor for capsuleGroup containers, hosted both in the settings
// BarCapsuleGroupDialog and in the desktop right-click BarLiveEditorWindow.
ColumnLayout {
    id: root

    property string groupUid: ""
    property var widgetCatalog: null
    property var barAxes: PersonalizationConfig.barAxes

    signal memberEditRequested(string uid)
    signal ungrouped
    signal addMemberRequested

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.groupUid)
    readonly property var members: PersonalizationConfig.capsuleMembers(root.entry)

    function val(key) {
        return BarWidgetDefaults.option("capsuleGroup", root.entry, key);
    }

    function set(key, value) {
        if (!root.groupUid)
            return;
        PersonalizationConfig.setBarCapsuleGroupStyle(root.groupUid, key, value);
    }

    function widgetLabel(widgetId) {
        const meta = root.widgetCatalog ? root.widgetCatalog.byId(widgetId) : null;
        if (meta && root.widgetCatalog)
            return root.widgetCatalog.displayName(meta);
        return String(widgetId || "");
    }

    function widgetIcon(widgetId) {
        const meta = root.widgetCatalog ? root.widgetCatalog.byId(widgetId) : null;
        return meta ? String(meta.icon || "widgets") : "widgets";
    }

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Group actions")
    }

    PreferenceGroup {
        PreferenceInput {
            label: I18n.tr("Group name")
            subtext: I18n.tr("Optional label shown in bar layout manager")
            value: String(root.val("name") || "")
            placeholderText: I18n.tr("Capsule group")
            onEditingFinished: value => root.set("name", String(value || "").trim())
        }

        PreferenceAction {
            icon: "add_circle"
            text: I18n.tr("Add widget to capsule")
            subtext: I18n.tr("Append a widget inside this shared capsule")
            onClicked: root.addMemberRequested()
        }

        PreferenceAction {
            icon: "call_split"
            text: I18n.tr("Ungroup capsule")
            subtext: I18n.tr("Restore all member widgets back to the lane with styles intact")
            onClicked: {
                if (PersonalizationConfig.ungroupBarCapsuleGroup(root.groupUid))
                    root.ungrouped();
            }
        }

        PreferenceAction {
            icon: "restart_alt"
            text: I18n.tr("Reset capsule overrides")
            subtext: I18n.tr("Clear custom colors, radius, spacing, and accordion overrides")
            onClicked: PersonalizationConfig.resetBarCapsuleGroupStyle(root.groupUid)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Members (%1)").arg(root.members.length)
    }

    PreferenceGroup {
        PreferenceInfo {
            visible: root.members.length === 0
            icon: "widgets"
            label: I18n.tr("No widgets in this group yet")
            subtext: I18n.tr("Use “Add widget to capsule” above to add members")
        }

        Repeater {
            model: root.members

            delegate: ConnectedRect {
                id: memberRow

                required property var modelData
                required property int index

                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(48), rowLayout.implicitHeight + M3Tokens.padding.small * 2)

                RowLayout {
                    id: rowLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.small
                    spacing: M3Tokens.dp(2)

                    MaterialSymbol {
                        text: root.widgetIcon(memberRow.modelData.widgetId)
                        iconSize: M3Tokens.size.iconS
                        fill: 1
                        color: memberRow.modelData.enabled === false ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3primary
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        Layout.leftMargin: M3Tokens.spacing.extraSmall
                        role: "bodyMedium"
                        color: M3Tokens.color.m3onSurface
                        text: root.widgetLabel(memberRow.modelData.widgetId)
                        opacity: memberRow.modelData.enabled === false ? M3Tokens.stateOpacity.disabledContent : 1.0
                        elide: Text.ElideRight
                    }

                    M3.IconButton {
                        id: upBtn
                        size: "xs"
                        widthVariant: "narrow"
                        variant: "standard"
                        icon: "arrow_upward"
                        enabled: memberRow.index > 0
                        accessibleName: I18n.tr("Move up")
                        onClicked: PersonalizationConfig.moveBarEntry(memberRow.modelData.uid, "left", memberRow.index - 1, root.groupUid)
                    }

                    M3.IconButton {
                        id: downBtn
                        size: "xs"
                        widthVariant: "narrow"
                        variant: "standard"
                        icon: "arrow_downward"
                        enabled: memberRow.index + 1 < root.members.length
                        accessibleName: I18n.tr("Move down")
                        onClicked: PersonalizationConfig.moveBarEntry(memberRow.modelData.uid, "left", memberRow.index + 1, root.groupUid)
                    }

                    M3.IconButton {
                        id: ejectBtn
                        size: "xs"
                        widthVariant: "narrow"
                        variant: "standard"
                        icon: "open_in_full"
                        accessibleName: I18n.tr("Move out of capsule group")
                        onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(memberRow.modelData.uid)

                        PopupToolTip {
                            extraVisibleCondition: ejectBtn.hovered
                            text: ejectBtn.accessibleName
                        }
                    }

                    M3.IconButton {
                        id: editBtn
                        size: "xs"
                        widthVariant: "narrow"
                        variant: "standard"
                        icon: "tune"
                        accessibleName: I18n.tr("Edit widget")
                        onClicked: root.memberEditRequested(memberRow.modelData.uid)

                        PopupToolTip {
                            extraVisibleCondition: editBtn.hovered
                            text: editBtn.accessibleName
                        }
                    }

                    M3.IconButton {
                        id: delBtn
                        size: "xs"
                        widthVariant: "narrow"
                        variant: "standard"
                        tone: "error"
                        icon: "delete"
                        accessibleName: I18n.tr("Remove widget")
                        onClicked: PersonalizationConfig.removeBarEntry(memberRow.modelData.uid)

                        PopupToolTip {
                            extraVisibleCondition: delBtn.hovered
                            text: delBtn.accessibleName
                        }
                    }
                }
            }
        }
    }

    PreferenceHeader {
        text: I18n.tr("Layout & Accordion")
    }

    PreferenceGroup {
        PreferenceSlider {
            icon: "view_week"
            label: I18n.tr("Member spacing")
            from: -1
            to: 24
            stepSize: 1
            value: Number(root.val("widgetSpacing"))
            valueLabel: root.val("widgetSpacing") < 0 ? I18n.tr("Auto") : root.val("widgetSpacing") + " px"
            modified: root.val("widgetSpacing") >= 0
            onMoved: value => root.set("widgetSpacing", Math.round(value))
            onResetRequested: root.set("widgetSpacing", -1)
        }

        PreferenceSlider {
            icon: "padding"
            label: I18n.tr("Horizontal padding")
            from: -1
            to: 24
            stepSize: 1
            value: Number(root.val("capsulePadding"))
            valueLabel: root.val("capsulePadding") < 0 ? I18n.tr("Auto") : root.val("capsulePadding") + " px"
            modified: root.val("capsulePadding") >= 0
            onMoved: value => root.set("capsulePadding", Math.round(value))
            onResetRequested: root.set("capsulePadding", -1)
        }

        PreferenceSlider {
            icon: "rounded_corner"
            label: I18n.tr("Corner radius")
            from: -1
            to: 48
            stepSize: 1
            value: Number(root.val("capsuleRadius"))
            valueLabel: root.val("capsuleRadius") < 0 ? I18n.tr("Auto") : root.val("capsuleRadius") + " px"
            modified: root.val("capsuleRadius") >= 0
            onMoved: value => root.set("capsuleRadius", Math.round(value))
            onResetRequested: root.set("capsuleRadius", -1)
        }

        PreferenceToggle {
            icon: "unfold_less"
            text: I18n.tr("Collapse into accordion")
            subtext: I18n.tr("Show only the anchor widget until hovered")
            checked: root.val("accordion") === true
            modified: checked
            onToggled: checked => root.set("accordion", checked)
            onResetRequested: root.set("accordion", false)
        }

        PreferenceSelect {
            visible: root.val("accordion") === true
            icon: "compare_arrows"
            label: I18n.tr("Anchor edge")
            currentValue: String(root.val("accordionDirection") || "end")
            inputRegionService: PopupInputRegionService
            model: [
                { value: "end", label: I18n.tr("Trailing widget") },
                { value: "start", label: I18n.tr("Leading widget") }
            ]
            modified: String(root.val("accordionDirection") || "end") !== "end"
            onSelected: value => root.set("accordionDirection", String(value))
            onResetRequested: root.set("accordionDirection", "end")
        }

        PreferenceSlider {
            visible: root.val("accordion") === true
            icon: "speed"
            label: I18n.tr("Accordion duration")
            from: 0
            to: 800
            stepSize: 20
            value: Number(root.val("accordionDurationMs"))
            valueLabel: Math.round(Number(root.val("accordionDurationMs"))) + " ms"
            modified: Number(root.val("accordionDurationMs")) !== 220
            onMoved: value => root.set("accordionDurationMs", Math.round(value))
            onResetRequested: root.set("accordionDurationMs", 220)
        }

        PreferenceSlider {
            visible: root.val("accordion") === true
            icon: "timer"
            label: I18n.tr("Accordion hover delay")
            from: 0
            to: 1000
            stepSize: 25
            value: Number(root.val("accordionDelayMs"))
            valueLabel: Math.round(Number(root.val("accordionDelayMs"))) + " ms"
            modified: Number(root.val("accordionDelayMs")) !== 0
            onMoved: value => root.set("accordionDelayMs", Math.round(value))
            onResetRequested: root.set("accordionDelayMs", 0)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Colors & Outline")
    }

    PreferenceGroup {
        BarColorSpecRow {
            icon: "format_color_fill"
            label: I18n.tr("Capsule fill")
            colorRole: "surface"
            value: String(root.val("capsuleFill") || "")
            inheritLabel: I18n.tr("Bar default")
            modified: String(root.val("capsuleFill") || "") !== ""
            onSelected: value => root.set("capsuleFill", value)
            onResetRequested: root.set("capsuleFill", "")
        }

        PreferenceSlider {
            icon: "tonality"
            label: I18n.tr("Background opacity")
            from: -0.01
            to: 1.0
            stepSize: 0.01
            value: Number(root.val("capsuleOpacity"))
            valueLabel: root.val("capsuleOpacity") < 0 ? I18n.tr("Auto") : Math.round(Number(root.val("capsuleOpacity")) * 100) + "%"
            modified: root.val("capsuleOpacity") >= 0
            onMoved: value => root.set("capsuleOpacity", value < 0 ? -1 : Math.round(value * 100) / 100)
            onResetRequested: root.set("capsuleOpacity", -1)
        }

        BarColorSpecRow {
            icon: "format_color_text"
            label: I18n.tr("Foreground color")
            colorRole: "foreground"
            value: String(root.val("capsuleForeground") || "")
            inheritLabel: I18n.tr("Bar default")
            modified: String(root.val("capsuleForeground") || "") !== ""
            onSelected: value => root.set("capsuleForeground", value)
            onResetRequested: root.set("capsuleForeground", "")
        }

        BarColorSpecRow {
            icon: "border_color"
            label: I18n.tr("Outline color")
            colorRole: "border"
            value: String(root.val("capsuleBorder") || "")
            inheritLabel: I18n.tr("None")
            modified: String(root.val("capsuleBorder") || "") !== ""
            onSelected: value => root.set("capsuleBorder", value)
            onResetRequested: root.set("capsuleBorder", "")
        }

        PreferenceSlider {
            visible: String(root.val("capsuleBorder") || "") !== ""
            icon: "line_weight"
            label: I18n.tr("Outline width")
            from: -1
            to: 8
            stepSize: 0.5
            value: Number(root.val("capsuleBorderWidth"))
            valueLabel: root.val("capsuleBorderWidth") < 0 ? I18n.tr("Auto") : root.val("capsuleBorderWidth") + " px"
            modified: root.val("capsuleBorderWidth") >= 0
            onMoved: value => root.set("capsuleBorderWidth", value < 0 ? -1 : Math.round(value * 10) / 10)
            onResetRequested: root.set("capsuleBorderWidth", -1)
        }
    }
}
