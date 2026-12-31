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
import "../../../services/bar/BarDefaults.js" as BarDefaults
import "../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import "../common/lib/BarColorHelper.js" as BarColorHelper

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

    readonly property var fillColors: [
        {
            value: "",
            label: I18n.tr("Bar default")
        },
        {
            value: "transparent",
            label: I18n.tr("Transparent")
        },
        {
            value: "layer0",
            label: I18n.tr("Background")
        },
        {
            value: "layer1",
            label: I18n.tr("Surface layer")
        },
        {
            value: "surfaceContainer",
            label: I18n.tr("Surface container")
        },
        {
            value: "surfaceContainerHigh",
            label: I18n.tr("Surface container high")
        },
        {
            value: "primaryContainer",
            label: I18n.tr("Primary container")
        },
        {
            value: "secondaryContainer",
            label: I18n.tr("Secondary container")
        },
        {
            value: "tertiaryContainer",
            label: I18n.tr("Tertiary container")
        },
        {
            value: "outlineVariant",
            label: I18n.tr("Outline variant")
        },
        {
            value: "outline",
            label: I18n.tr("Outline")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    readonly property var inkColors: [
        {
            value: "",
            label: I18n.tr("Bar default")
        },
        {
            value: "onSurface",
            label: I18n.tr("On surface")
        },
        {
            value: "onSurfaceVariant",
            label: I18n.tr("Muted foreground")
        },
        {
            value: "primary",
            label: I18n.tr("Primary")
        },
        {
            value: "secondary",
            label: I18n.tr("Secondary")
        },
        {
            value: "tertiary",
            label: I18n.tr("Tertiary")
        },
        {
            value: "error",
            label: I18n.tr("Error")
        },
        {
            value: "onPrimaryContainer",
            label: I18n.tr("On primary container")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    function selectColorValue(key): string {
        return BarColorHelper.selectValue(root.val(key), "");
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
            value: Number(root.val("padding"))
            valueLabel: root.val("padding") < 0 ? I18n.tr("Auto") : root.val("padding") + " px"
            modified: root.val("padding") >= 0
            onMoved: value => root.set("padding", Math.round(value))
            onResetRequested: root.set("padding", -1)
        }

        PreferenceSlider {
            icon: "vertical_align_center"
            label: I18n.tr("Vertical inset")
            from: -1
            to: 12
            stepSize: 1
            value: Number(root.val("verticalInset"))
            valueLabel: root.val("verticalInset") < 0 ? I18n.tr("Auto") : root.val("verticalInset") + " px"
            modified: root.val("verticalInset") >= 0
            onMoved: value => root.set("verticalInset", Math.round(value))
            onResetRequested: root.set("verticalInset", -1)
        }

        PreferenceSlider {
            icon: "rounded_corner"
            label: I18n.tr("Corner radius")
            from: -1
            to: 32
            stepSize: 1
            value: Number(root.val("radius"))
            valueLabel: root.val("radius") < 0 ? I18n.tr("Auto") : root.val("radius") + " px"
            modified: root.val("radius") >= 0
            onMoved: value => root.set("radius", Math.round(value))
            onResetRequested: root.set("radius", -1)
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
                {
                    value: "end",
                    label: I18n.tr("Trailing widget")
                },
                {
                    value: "start",
                    label: I18n.tr("Leading widget")
                }
            ]
            modified: String(root.val("accordionDirection") || "end") !== "end"
            onSelected: value => root.set("accordionDirection", String(value))
            onResetRequested: root.set("accordionDirection", "end")
        }
    }

    PreferenceHeader {
        text: I18n.tr("Colors & Outline")
    }

    PreferenceGroup {
        PreferenceSelect {
            icon: "format_color_fill"
            label: I18n.tr("Background color")
            model: root.fillColors
            currentValue: root.selectColorValue("color")
            inputRegionService: PopupInputRegionService
            modified: String(root.val("color") || "") !== ""
            onSelected: value => root.set("color", BarColorHelper.resolvePick(value, root.val("color"), "#252b2d"))
            onResetRequested: root.set("color", "")
        }

        PreferenceInput {
            visible: BarColorHelper.isCustomColor(String(root.val("color") || ""))
            label: I18n.tr("Custom background color")
            placeholderText: "#252b2d"
            value: String(root.val("color") || "")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #252b2d")
            onEditingFinished: value => root.set("color", String(value || "").trim())
        }

        PreferenceSlider {
            icon: "tonality"
            label: I18n.tr("Background opacity")
            from: -0.01
            to: 1.0
            stepSize: 0.01
            value: Number(root.val("opacity"))
            valueLabel: root.val("opacity") < 0 ? I18n.tr("Auto") : Math.round(Number(root.val("opacity")) * 100) + "%"
            modified: root.val("opacity") >= 0
            onMoved: value => root.set("opacity", value < 0 ? -1 : Math.round(value * 100) / 100)
            onResetRequested: root.set("opacity", -1)
        }

        PreferenceSelect {
            icon: "format_color_text"
            label: I18n.tr("Text color")
            model: root.inkColors
            currentValue: root.selectColorValue("textColor")
            inputRegionService: PopupInputRegionService
            modified: String(root.val("textColor") || "") !== ""
            onSelected: value => root.set("textColor", BarColorHelper.resolvePick(value, root.val("textColor"), "#ffffff"))
            onResetRequested: root.set("textColor", "")
        }

        PreferenceInput {
            visible: BarColorHelper.isCustomColor(String(root.val("textColor") || ""))
            label: I18n.tr("Custom text color")
            placeholderText: "#ffffff"
            value: String(root.val("textColor") || "")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #ffffff")
            onEditingFinished: value => root.set("textColor", String(value || "").trim())
        }

        PreferenceSelect {
            icon: "palette"
            label: I18n.tr("Icon color")
            model: root.inkColors
            currentValue: root.selectColorValue("iconColor")
            inputRegionService: PopupInputRegionService
            modified: String(root.val("iconColor") || "") !== ""
            onSelected: value => root.set("iconColor", BarColorHelper.resolvePick(value, root.val("iconColor"), "#ffffff"))
            onResetRequested: root.set("iconColor", "")
        }

        PreferenceInput {
            visible: BarColorHelper.isCustomColor(String(root.val("iconColor") || ""))
            label: I18n.tr("Custom icon color")
            placeholderText: "#ffffff"
            value: String(root.val("iconColor") || "")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #ffffff")
            onEditingFinished: value => root.set("iconColor", String(value || "").trim())
        }

        PreferenceSlider {
            icon: "line_weight"
            label: I18n.tr("Outline width")
            from: -1
            to: 4
            stepSize: 1
            value: Number(root.val("borderWidth"))
            valueLabel: root.val("borderWidth") < 0 ? I18n.tr("Auto") : root.val("borderWidth") + " px"
            modified: root.val("borderWidth") >= 0
            onMoved: value => root.set("borderWidth", Math.round(value))
            onResetRequested: root.set("borderWidth", -1)
        }

        PreferenceSelect {
            visible: Number(root.val("borderWidth")) > 0 || (Number(root.val("borderWidth")) < 0 && root.barAxes.widgetOutlineEnabled)
            icon: "border_color"
            label: I18n.tr("Outline color")
            model: root.fillColors
            currentValue: root.selectColorValue("borderColor")
            inputRegionService: PopupInputRegionService
            modified: String(root.val("borderColor") || "") !== ""
            onSelected: value => root.set("borderColor", BarColorHelper.resolvePick(value, root.val("borderColor"), "#40484c"))
            onResetRequested: root.set("borderColor", "")
        }

        PreferenceInput {
            visible: (Number(root.val("borderWidth")) > 0 || (Number(root.val("borderWidth")) < 0 && root.barAxes.widgetOutlineEnabled)) && BarColorHelper.isCustomColor(String(root.val("borderColor") || ""))
            label: I18n.tr("Custom border color")
            placeholderText: "#40484c"
            value: String(root.val("borderColor") || "")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #40484c")
            onEditingFinished: value => root.set("borderColor", String(value || "").trim())
        }
    }
}
