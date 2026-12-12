import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "../../services/BarDefaults.js" as BarDefaults
import "BarStyle.js" as BarStyle
import "BarColorHelper.js" as BarColorHelper

// Per-instance widget editor (D4b, dux BarWidgetTab pattern): resolves one
// lane entry by uid, exposes the value()/set() facade every options page
// consumes, and loads the widget's options file from plugins/bar/options/
// (catalog registration point 4). The generic card carries the instance
// facts (visibility, placement); everything widget-specific rides the
// loaded page. Not a manifest route on purpose: the page is meaningless
// without a uid, so it stays off the nav pane and search index.
Item {
    id: root

    signal backRequested
    signal routeRequested(string section)
    signal groupEditRequested(string groupUid)

    function openRoute(section) {
        root.routeRequested(section);
    }

    property bool embeddedHeader: true
    // Session identity of the edited entry (chip gear → GeneralBarPage).
    property string widgetUid: ""

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.widgetUid)
    readonly property string parentGroupUid: PersonalizationConfig.barEntryParentGroupUid(root.widgetUid)
    readonly property string widgetId: root.entry ? root.entry.widgetId : ""
    readonly property bool entryAlive: root.entry !== null
    // D4g batch two: the editor edits the selected bar; on a rail, widgets
    // without a catalog rail face get the capability note.
    readonly property bool editingOnRail: root.entryAlive && (PersonalizationConfig.barAxes.position === "left" || PersonalizationConfig.barAxes.position === "right")
    readonly property bool hasOverrides: !!(root.entry && root.entry.overrides && Object.keys(root.entry.overrides).length > 0)
    readonly property bool hasStyleOverrides: {
        const o = root.entry && root.entry.overrides ? root.entry.overrides : null;
        if (!o)
            return false;
        const keys = ["color", "textColor", "iconColor", "opacity", "radius", "fontScale", "iconScale", "padding", "verticalInset", "borderWidth", "borderColor"];
        return keys.some(k => o[k] !== undefined);
    }
    // dux OverflowLayout.pinned: spacer/separator/island never leave the
    // bar, so their editor pages carry no overflow group.
    readonly property bool showOverflowGroup: root.entryAlive && ["spacer", "separator", "island"].indexOf(root.widgetId) === -1

    BarWidgetCatalog {
        id: widgetCatalog
    }

    // The facade the options pages consume (dux `page` precedent): pages
    // never touch storage — they read and write through these helpers.
    function value(key) {
        return BarWidgetDefaults.option(root.widgetId, root.entry, key);
    }

    function defaultValue(key) {
        return BarWidgetDefaults.option(root.widgetId, null, key);
    }

    function isModified(key): bool {
        const cur = root.value(key);
        const def = root.defaultValue(key);
        if (Array.isArray(cur) || Array.isArray(def))
            return JSON.stringify(cur || []) !== JSON.stringify(def || []);
        if (typeof cur === "number" && typeof def === "number")
            return Math.abs(cur - def) > 0.001;
        return cur !== def;
    }

    function set(key, value) {
        PersonalizationConfig.setBarEntryOverride(root.widgetUid, key, value);
    }

    function reset(key): void {
        root.set(key, undefined);
    }

    readonly property var clickActionOptions: BarWidgetActions.ids.map(id => ({
                value: id,
                label: BarWidgetActions.label(id)
            }))

    readonly property string zoneLabel: {
        const uid = root.widgetUid;
        const matchZone = entries => entries.some(entry => entry.uid === uid || (entry.widgetId === "capsuleGroup" && PersonalizationConfig.capsuleMembers(entry).some(m => m.uid === uid)));
        if (matchZone(PersonalizationConfig.barLayoutEntriesLeft))
            return I18n.tr("Left");
        if (matchZone(PersonalizationConfig.barLayoutEntriesMiddle))
            return I18n.tr("Center");
        if (matchZone(PersonalizationConfig.barLayoutEntriesRight))
            return I18n.tr("Right");
        return "";
    }

    // Dead-entry guard: a drag/remove can drop the edited entry while the
    // page is open (the page outlives its target for one interaction).
    onEntryAliveChanged: {
        if (root.widgetUid !== "" && !root.entryAlive)
            root.backRequested();
    }

    implicitHeight: root.embeddedHeader ? 0 : embeddedHost.implicitHeight

    Item {
        id: embeddedHost
        visible: !root.embeddedHeader
        width: parent.width
        implicitHeight: visible ? embeddedColumn.implicitHeight : 0

        ColumnLayout {
            id: embeddedColumn
            width: parent.width
            spacing: NexusStyle.padding.extraSmall / 2
        }
    }

    NexusPageBase {
        id: pageBase

        anchors.fill: parent
        visible: root.embeddedHeader
        isSubPage: true
        title: widgetCatalog.displayName(widgetCatalog.byId(root.widgetId))
        onBackRequested: root.backRequested()

        Item {
            id: content

            width: parent.width
            implicitHeight: contentColumn.implicitHeight

            ColumnLayout {
                id: contentColumn

                parent: root.embeddedHeader ? content : embeddedColumn
                x: root.embeddedHeader ? Math.round((content.width - width) / 2) : 0
                y: 0
                width: root.embeddedHeader ? pageBase.cappedWidth : embeddedColumn.width
                spacing: NexusStyle.padding.extraSmall / 2

                PreferenceHeader {
                    first: true
                    text: I18n.tr("Widget")
                    showReset: root.hasOverrides
                    resetText: I18n.tr("Reset widget options")
                    onResetRequested: PersonalizationConfig.resetBarWidgetOverrides(root.widgetUid)
                }

                PreferenceGroup {
                    PreferenceToggle {
                        text: I18n.tr("Show in bar")
                        checked: root.entryAlive && root.entry.enabled !== false
                        onToggled: checked => PersonalizationConfig.setBarEntryEnabled(root.widgetUid, checked)
                    }

                    PreferenceInfo {
                        label: I18n.tr("Lane")
                        value: root.zoneLabel
                        icon: "view_agenda"
                    }

                    // D4g batch two: capability note — factual today-state,
                    // not a promise (see the catalog header for the audit).
                    PreferenceInfo {
                        visible: root.editingOnRail && !widgetCatalog.supportsVertical(root.widgetId)
                        label: I18n.tr("Vertical bar")
                        value: I18n.tr("This widget has no vertical face yet")
                        icon: "info"
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid !== ""
                        icon: "workspaces"
                        text: I18n.tr("Edit parent capsule group")
                        subtext: I18n.tr("Adjust shared capsule colors, spacing, accordion, or ungroup")
                        onClicked: root.groupEditRequested(root.parentGroupUid)
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid !== ""
                        icon: "open_in_full"
                        text: I18n.tr("Move out of capsule group")
                        subtext: I18n.tr("Place back as a standalone capsule keeping your overrides")
                        onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(root.widgetUid)
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid === ""
                        icon: "merge_type"
                        text: I18n.tr("Group with adjacent widget")
                        subtext: I18n.tr("Share one capsule container with a neighboring widget")
                        onClicked: PersonalizationConfig.groupEntryWithAdjacent(root.widgetUid)
                    }
                }

                Loader {
                    id: optionsLoader

                    Layout.fillWidth: true
                    active: root.entryAlive && widgetCatalog.hasOptions(root.widgetId)
                    source: active ? Qt.resolvedUrl("options/") + widgetCatalog.optionsFile(root.widgetId) : ""
                    onLoaded: {
                        if (item)
                            item.page = root;
                    }
                }

                // D4d shared overflow group (bar-config.md D4d): entry axes
                // every widget owns — the resolver's placement vocabulary and
                // yield order. Pinned widgets (spacer/separator/island) never
                // overflow, so the group hides for them.
                PreferenceHeader {
                    visible: root.showOverflowGroup
                    text: I18n.tr("Overflow")
                }

                PreferenceGroup {
                    visible: root.showOverflowGroup

                    PreferenceSelect {
                        label: I18n.tr("When the bar is full")
                        model: [
                            {
                                "value": "section",
                                "label": I18n.tr("Follow lane")
                            },
                            {
                                "value": "auto",
                                "label": I18n.tr("May collapse into the overflow menu")
                            },
                            {
                                "value": "bar",
                                "label": I18n.tr("Always stay in the bar")
                            },
                            {
                                "value": "always",
                                "label": I18n.tr("Always in the overflow menu")
                            }
                        ]
                        currentValue: root.entry && root.entry.overrides && root.entry.overrides.overflowMode !== undefined ? root.entry.overrides.overflowMode : "section"
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry && root.entry.overrides && root.entry.overrides.overflowMode !== undefined)
                        onSelected: value => root.set("overflowMode", String(value) === "section" ? undefined : String(value))
                        onResetRequested: root.set("overflowMode", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Overflow priority")
                        value: root.entry && root.entry.overrides && root.entry.overrides.overflowPriority !== undefined ? root.entry.overrides.overflowPriority : 0
                        valueLabel: Math.round(root.entry && root.entry.overrides && root.entry.overrides.overflowPriority !== undefined ? root.entry.overrides.overflowPriority : 0)
                        from: -10
                        to: 10
                        stepSize: 1
                        modified: !!(root.entry && root.entry.overrides && root.entry.overrides.overflowPriority !== undefined)
                        onMoved: value => root.set("overflowPriority", Math.round(value) === 0 ? undefined : Math.round(value))
                        onResetRequested: root.set("overflowPriority", undefined)
                    }
                }

                // Per-widget capsule style overrides (shared with BarLiveEditorWindow).
                PreferenceCollapsibleGroup {
                    id: appearanceGroup
                    visible: root.entryAlive && root.widgetId !== "island" && root.widgetId !== "spacer" && root.widgetId !== "separator"
                    title: I18n.tr("Style & Appearance")
                    subtitle: root.hasStyleOverrides ? I18n.tr("Custom style overrides active") : I18n.tr("Using bar defaults")
                    icon: "palette"
                    expanded: false

                    readonly property var styleColors: [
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
                            value: "primary",
                            label: I18n.tr("Primary")
                        },
                        {
                            value: "errorContainer",
                            label: I18n.tr("Error container")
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

                    PreferenceSelect {
                        label: I18n.tr("Background color")
                        model: appearanceGroup.styleColors
                        currentValue: {
                            const c = root.entry?.overrides?.color ?? "";
                            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
                        }
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry?.overrides?.color !== undefined)
                        onSelected: value => {
                            const v = String(value);
                            if (v === "")
                                root.set("color", undefined);
                            else if (v === "custom")
                                root.set("color", BarDefaults.isCustomColor(String(root.entry?.overrides?.color ?? "")) ? root.entry.overrides.color : "#252b2d");
                            else
                                root.set("color", v);
                        }
                        onResetRequested: root.set("color", undefined)
                    }

                    PreferenceInput {
                        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.color ?? ""))
                        label: I18n.tr("Custom background color")
                        placeholderText: "#252b2d"
                        value: String(root.entry?.overrides?.color ?? "")
                        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
                        errorText: I18n.tr("Hex color, e.g. #252b2d")
                        onEditingFinished: value => root.set("color", String(value || "").trim() || undefined)
                    }

                    PreferenceSelect {
                        label: I18n.tr("Text color")
                        model: appearanceGroup.inkColors
                        currentValue: {
                            const c = root.entry?.overrides?.textColor ?? "";
                            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
                        }
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry?.overrides?.textColor !== undefined)
                        onSelected: value => {
                            const v = String(value);
                            if (v === "")
                                root.set("textColor", undefined);
                            else if (v === "custom")
                                root.set("textColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.textColor ?? "")) ? root.entry.overrides.textColor : "#ffffff");
                            else
                                root.set("textColor", v);
                        }
                        onResetRequested: root.set("textColor", undefined)
                    }

                    PreferenceInput {
                        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.textColor ?? ""))
                        label: I18n.tr("Custom text color")
                        placeholderText: "#ffffff"
                        value: String(root.entry?.overrides?.textColor ?? "")
                        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
                        errorText: I18n.tr("Hex color, e.g. #ffffff")
                        onEditingFinished: value => root.set("textColor", String(value || "").trim() || undefined)
                    }

                    PreferenceSelect {
                        label: I18n.tr("Icon color")
                        model: appearanceGroup.inkColors
                        currentValue: {
                            const c = root.entry?.overrides?.iconColor ?? "";
                            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
                        }
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry?.overrides?.iconColor !== undefined)
                        onSelected: value => {
                            const v = String(value);
                            if (v === "")
                                root.set("iconColor", undefined);
                            else if (v === "custom")
                                root.set("iconColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.iconColor ?? "")) ? root.entry.overrides.iconColor : "#ffffff");
                            else
                                root.set("iconColor", v);
                        }
                        onResetRequested: root.set("iconColor", undefined)
                    }

                    PreferenceInput {
                        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.iconColor ?? ""))
                        label: I18n.tr("Custom icon color")
                        placeholderText: "#ffffff"
                        value: String(root.entry?.overrides?.iconColor ?? "")
                        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
                        errorText: I18n.tr("Hex color, e.g. #ffffff")
                        onEditingFinished: value => root.set("iconColor", String(value || "").trim() || undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Background opacity")
                        value: Math.round((root.entry?.overrides?.opacity ?? PersonalizationConfig.barAxes.widgetTransparency ?? 1) * 100)
                        valueLabel: root.entry?.overrides?.opacity === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.opacity * 100) + " %"
                        from: 0
                        to: 100
                        stepSize: 1
                        modified: root.entry?.overrides?.opacity !== undefined
                        onMoved: value => root.set("opacity", Math.round(value) / 100)
                        onResetRequested: root.set("opacity", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Corner radius")
                        value: root.entry?.overrides?.radius ?? -1
                        valueLabel: (root.entry?.overrides?.radius ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.radius) + " px"
                        from: -1
                        to: 32
                        stepSize: 1
                        modified: root.entry?.overrides?.radius !== undefined
                        onMoved: value => root.set("radius", Math.round(value) < 0 ? undefined : Math.round(value))
                        onResetRequested: root.set("radius", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Font size scale")
                        value: root.entry?.overrides?.fontScale ?? 1.0
                        valueLabel: root.entry?.overrides?.fontScale === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.fontScale * 100) + " %"
                        from: 0.5
                        to: 2.0
                        stepSize: 0.05
                        modified: root.entry?.overrides?.fontScale !== undefined
                        onMoved: value => {
                            const snapped = Math.round(value * 20) / 20;
                            root.set("fontScale", Math.abs(snapped - 1.0) < 0.01 ? undefined : snapped);
                        }
                        onResetRequested: root.set("fontScale", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Icon size scale")
                        value: root.entry?.overrides?.iconScale ?? 1.0
                        valueLabel: root.entry?.overrides?.iconScale === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.iconScale * 100) + " %"
                        from: 0.5
                        to: 2.0
                        stepSize: 0.05
                        modified: root.entry?.overrides?.iconScale !== undefined
                        onMoved: value => {
                            const snapped = Math.round(value * 20) / 20;
                            root.set("iconScale", Math.abs(snapped - 1.0) < 0.01 ? undefined : snapped);
                        }
                        onResetRequested: root.set("iconScale", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Padding")
                        value: root.entry?.overrides?.padding ?? -1
                        valueLabel: (root.entry?.overrides?.padding ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.padding) + " px"
                        from: -1
                        to: 24
                        stepSize: 1
                        modified: root.entry?.overrides?.padding !== undefined
                        onMoved: value => root.set("padding", Math.round(value) < 0 ? undefined : Math.round(value))
                        onResetRequested: root.set("padding", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Vertical inset")
                        value: root.entry?.overrides?.verticalInset ?? -1
                        valueLabel: (root.entry?.overrides?.verticalInset ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.verticalInset) + " px"
                        from: -1
                        to: 12
                        stepSize: 1
                        modified: root.entry?.overrides?.verticalInset !== undefined
                        onMoved: value => root.set("verticalInset", Math.round(value) < 0 ? undefined : Math.round(value))
                        onResetRequested: root.set("verticalInset", undefined)
                    }

                    PreferenceSlider {
                        label: I18n.tr("Border width")
                        value: root.entry?.overrides?.borderWidth ?? -1
                        valueLabel: (root.entry?.overrides?.borderWidth ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.borderWidth) + " px"
                        from: -1
                        to: 6
                        stepSize: 1
                        modified: root.entry?.overrides?.borderWidth !== undefined
                        onMoved: value => root.set("borderWidth", Math.round(value) < 0 ? undefined : Math.round(value))
                        onResetRequested: root.set("borderWidth", undefined)
                    }

                    PreferenceSelect {
                        visible: (root.entry?.overrides?.borderWidth ?? -1) > 0 || ((root.entry?.overrides?.borderWidth ?? -1) < 0 && PersonalizationConfig.barAxes.widgetOutlineEnabled)
                        label: I18n.tr("Border color")
                        model: appearanceGroup.styleColors
                        currentValue: {
                            const c = root.entry?.overrides?.borderColor ?? "";
                            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
                        }
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry?.overrides?.borderColor !== undefined)
                        onSelected: value => {
                            const v = String(value);
                            if (v === "")
                                root.set("borderColor", undefined);
                            else if (v === "custom")
                                root.set("borderColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.borderColor ?? "")) ? root.entry.overrides.borderColor : "#6750A4");
                            else
                                root.set("borderColor", v);
                        }
                        onResetRequested: root.set("borderColor", undefined)
                    }

                    PreferenceInput {
                        visible: ((root.entry?.overrides?.borderWidth ?? -1) > 0 || ((root.entry?.overrides?.borderWidth ?? -1) < 0 && PersonalizationConfig.barAxes.widgetOutlineEnabled)) && BarDefaults.isCustomColor(String(root.entry?.overrides?.borderColor ?? ""))
                        label: I18n.tr("Custom border color")
                        placeholderText: "#6750A4"
                        value: String(root.entry?.overrides?.borderColor ?? "")
                        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
                        errorText: I18n.tr("Hex color, e.g. #6750A4")
                        onEditingFinished: value => root.set("borderColor", String(value || "").trim() || undefined)
                    }
                }
            }
        }
    }
}
