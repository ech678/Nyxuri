pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Shared editor for capsuleGroup containers, hosted both in the settings
// BarCapsuleGroupDialog and in the desktop right-click BarLiveEditorWindow.
ColumnLayout {
    id: root

    property string groupUid: ""
    property var widgetCatalog: null
    signal memberEditRequested(string uid)
    signal ungrouped
    signal addMemberRequested

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.groupUid)
    readonly property var members: root.entry && Array.isArray(root.entry.members) ? root.entry.members : []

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

    spacing: NexusStyle.padding.large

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
        Repeater {
            model: root.members

            delegate: ConnectedRect {
                required property var modelData
                required property int index

                Layout.fillWidth: true
                implicitHeight: Math.max(48, rowLayout.implicitHeight + NexusStyle.padding.small * 2)

                RowLayout {
                    id: rowLayout
                    anchors.fill: parent
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.medium
                    spacing: NexusStyle.padding.small

                    StyledText {
                        Layout.fillWidth: true
                        text: root.widgetLabel(modelData.widgetId)
                        color: Appearance.m3colors.m3onSurface
                        opacity: modelData.enabled === false ? 0.5 : 1.0
                        elide: Text.ElideRight
                    }

                    IconButton {
                        iconName: "arrow_upward"
                        enabled: index > 0
                        onClicked: PersonalizationConfig.moveBarEntry(modelData.uid, "left", index - 1, root.groupUid)
                    }

                    IconButton {
                        iconName: "arrow_downward"
                        enabled: index + 1 < root.members.length
                        onClicked: PersonalizationConfig.moveBarEntry(modelData.uid, "left", index + 1, root.groupUid)
                    }

                    IconButton {
                        iconName: "open_in_full"
                        onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(modelData.uid)
                    }

                    IconButton {
                        iconName: "tune"
                        onClicked: root.memberEditRequested(modelData.uid)
                    }

                    IconButton {
                        iconName: "delete"
                        onClicked: PersonalizationConfig.removeBarEntry(modelData.uid)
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
            text: I18n.tr("Collapse into accordion")
            subtext: I18n.tr("Show only the anchor widget until hovered")
            checked: root.val("accordion") === true
            modified: checked
            onToggled: checked => root.set("accordion", checked)
            onResetRequested: root.set("accordion", false)
        }

        PreferenceSelect {
            visible: root.val("accordion") === true
            label: I18n.tr("Anchor edge")
            currentValue: String(root.val("accordionDirection") || "end")
            model: [
                { value: "end", label: I18n.tr("Trailing widget") },
                { value: "start", label: I18n.tr("Leading widget") }
            ]
            onSelected: value => root.set("accordionDirection", String(value))
        }
    }

    PreferenceHeader {
        text: I18n.tr("Colors & Outline")
    }

    PreferenceGroup {
        PreferenceInput {
            label: I18n.tr("Background color")
            subtext: I18n.tr("Empty = bar default, 'transparent', M3 token, or #rrggbb")
            value: String(root.val("color") || "")
            placeholderText: "surfaceContainer / #rrggbb"
            onEditingFinished: value => root.set("color", String(value || "").trim())
        }

        PreferenceSlider {
            label: I18n.tr("Background opacity")
            from: -0.05
            to: 1.0
            stepSize: 0.05
            value: Number(root.val("opacity"))
            valueLabel: root.val("opacity") < 0 ? I18n.tr("Auto") : Math.round(Number(root.val("opacity")) * 100) + "%"
            modified: root.val("opacity") >= 0
            onMoved: value => root.set("opacity", value < 0 ? -1 : Math.round(value * 100) / 100)
            onResetRequested: root.set("opacity", -1)
        }

        PreferenceInput {
            label: I18n.tr("Text color")
            subtext: I18n.tr("Empty = automatic contrast")
            value: String(root.val("textColor") || "")
            placeholderText: "#rrggbb"
            onEditingFinished: value => root.set("textColor", String(value || "").trim())
        }

        PreferenceInput {
            label: I18n.tr("Icon color")
            subtext: I18n.tr("Empty = inherit text color")
            value: String(root.val("iconColor") || "")
            placeholderText: "#rrggbb"
            onEditingFinished: value => root.set("iconColor", String(value || "").trim())
        }

        PreferenceSlider {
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

        PreferenceInput {
            label: I18n.tr("Outline color")
            value: String(root.val("borderColor") || "")
            placeholderText: "outlineVariant / #rrggbb"
            onEditingFinished: value => root.set("borderColor", String(value || "").trim())
        }
    }
}
