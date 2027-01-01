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
import qs.ui.preferences

// Per-instance drawer-free widget editor (Noctalia v5 CommonWidgetOptions):
// exposes every universal option (content, anchor, colors, 2-scale sizing,
// typography, per-widget capsule, interactive/tooltip/scrollRepeat, 9-gesture
// action matrix with inherited defaults, and overflow).
Item {
    id: root

    signal backRequested
    signal routeRequested(string section)
    signal groupEditRequested(string groupUid)

    function openRoute(section) {
        root.routeRequested(section);
    }

    property bool embeddedHeader: true
    property string widgetUid: ""
    property var barAxes: PersonalizationConfig.barAxes

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.widgetUid)
    readonly property string parentGroupUid: PersonalizationConfig.barEntryParentGroupUid(root.widgetUid)
    readonly property string widgetId: root.entry ? root.entry.widgetId : ""
    readonly property string entryZone: PersonalizationConfig.barEntryZone(root.widgetUid)
    readonly property bool entryAlive: root.entry !== null
    readonly property bool editingOnRail: root.entryAlive && (root.barAxes.position === "left" || root.barAxes.position === "right")
    readonly property bool hasOverrides: !!(root.entry && root.entry.overrides && Object.keys(root.entry.overrides).length > 0)
    readonly property bool showOverflowGroup: root.entryAlive && ["spacer", "separator", "island"].indexOf(root.widgetId) === -1
    readonly property bool showStyleGroups: root.entryAlive && root.widgetId !== "island" && root.widgetId !== "spacer" && root.widgetId !== "separator"

    function value(key) {
        if (BarWidgetRegistry.isPluginWidget(root.widgetId))
            return BarWidgetRegistry.option(root.widgetId, root.entry, key);
        return BarWidgetDefaults.option(root.widgetId, root.entry, key);
    }

    function defaultValue(key) {
        if (BarWidgetRegistry.isPluginWidget(root.widgetId))
            return BarWidgetRegistry.option(root.widgetId, null, key);
        return BarWidgetDefaults.option(root.widgetId, null, key);
    }

    function isModified(key): bool {
        const cur = root.value(key);
        const def = root.defaultValue(key);
        if (Array.isArray(cur) || Array.isArray(def) || (cur && typeof cur === "object") || (def && typeof def === "object"))
            return JSON.stringify(cur ?? null) !== JSON.stringify(def ?? null);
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

    function setGestureAction(gesture, spec): void {
        const cur = Object.assign({}, (root.entry && root.entry.overrides && root.entry.overrides.actions) ? root.entry.overrides.actions : {});
        if (spec === undefined || spec === null || spec === "")
            delete cur[gesture];
        else
            cur[gesture] = spec;
        root.set("actions", Object.keys(cur).length > 0 ? cur : undefined);
    }

    readonly property string zoneLabel: {
        if (root.entryZone === "left") return I18n.tr("Left");
        if (root.entryZone === "middle") return I18n.tr("Center");
        if (root.entryZone === "right") return I18n.tr("Right");
        return "";
    }

    readonly property int styleOverrideCount: {
        const o = root.entry && root.entry.overrides ? root.entry.overrides : null;
        if (!o) return 0;
        const keys = ["color", "iconColor", "scale", "fontScale", "fontFamily", "fontWeight", "capsule", "capsuleFill", "capsuleForeground", "capsuleBorder", "capsuleBorderWidth", "capsulePadding", "capsuleRadius", "capsuleOpacity", "capsuleThickness"];
        let n = 0;
        for (let i = 0; i < keys.length; ++i) {
            if (o[keys[i]] !== undefined)
                n += 1;
        }
        return n;
    }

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
            spacing: M3Tokens.dp(2)
        }
    }

    NexusPageBase {
        id: pageBase

        anchors.fill: parent
        visible: root.embeddedHeader
        isSubPage: true
        title: BarWidgetRegistry.displayName(BarWidgetRegistry.byId(root.widgetId))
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
                spacing: M3Tokens.dp(2)

                // ---- 1. Widget & Content ----
                PreferenceHeader {
                    first: true
                    text: I18n.tr("Widget")
                    showReset: root.hasOverrides
                    resetText: I18n.tr("Reset widget options")
                    onResetRequested: PersonalizationConfig.resetBarWidgetOverrides(root.widgetUid)
                }

                PreferenceGroup {
                    PreferenceToggle {
                        icon: "visibility"
                        text: I18n.tr("Show in bar")
                        checked: root.entryAlive && root.entry.enabled !== false
                        onToggled: checked => PersonalizationConfig.setBarEntryEnabled(root.widgetUid, checked)
                    }

                    PreferenceInfo {
                        label: I18n.tr("Lane")
                        value: root.zoneLabel
                        icon: "view_agenda"
                    }

                    PreferenceToggle {
                        visible: root.entryAlive && root.entryZone === "middle" && root.parentGroupUid === ""
                        icon: "vertical_align_center"
                        text: I18n.tr("Pin to bar center (anchor)")
                        subtext: I18n.tr("Keep this widget centered on the screen midline regardless of sibling widths")
                        checked: root.value("anchor") === true
                        modified: root.isModified("anchor")
                        onToggled: checked => root.set("anchor", checked ? true : undefined)
                        onResetRequested: root.reset("anchor")
                    }

                    PreferenceInfo {
                        visible: root.editingOnRail && !BarWidgetRegistry.supportsVertical(root.widgetId)
                        label: I18n.tr("Vertical bar")
                        value: I18n.tr("This widget has no vertical face yet")
                        icon: "info"
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid !== ""
                        icon: "workspaces"
                        text: I18n.tr("Edit parent capsule group")
                        onClicked: root.groupEditRequested(root.parentGroupUid)
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid !== ""
                        icon: "open_in_full"
                        text: I18n.tr("Move out of capsule group")
                        onClicked: PersonalizationConfig.ejectFromBarCapsuleGroup(root.widgetUid)
                    }

                    PreferenceAction {
                        visible: root.entryAlive && root.widgetId !== "island" && root.parentGroupUid === ""
                        icon: "merge_type"
                        text: I18n.tr("Group with adjacent widget")
                        onClicked: PersonalizationConfig.groupEntryWithAdjacent(root.widgetUid)
                    }
                }

                // ---- 2. Widget-Specific Options ----
                Loader {
                    id: optionsLoader
                    Layout.fillWidth: true
                    readonly property string pluginOptionsUrl: BarWidgetRegistry.optionsUrl(root.widgetId)
                    active: root.entryAlive && BarWidgetRegistry.hasOptions(root.widgetId)
                    source: active ? (pluginOptionsUrl !== "" ? pluginOptionsUrl : Qt.resolvedUrl("../options") + BarWidgetRegistry.optionsFile(root.widgetId)) : ""
                    onLoaded: {
                        if (item)
                            item.page = root;
                    }
                }

                // ---- 3. Style & Appearance (collapsed by default) ----
                BarWidgetStyleSection {
                    visible: root.showStyleGroups
                    entry: root.entry
                    barAxes: root.barAxes
                    hasStyleOverrides: root.styleOverrideCount > 0
                    overrideCount: root.styleOverrideCount
                    onOverrideRequested: (key, value) => root.set(key, value)
                }

                // ---- 4. Custom content (collapsed by default) ----
                PreferenceCollapsibleGroup {
                    visible: root.showStyleGroups
                    title: I18n.tr("Custom content")
                    subtitle: (root.isModified("customLabel") || root.isModified("showGlyph") || root.isModified("customImage") || root.isModified("customImageColorize")) ? I18n.tr("Custom style overrides active") : I18n.tr("Using bar defaults")
                    icon: "label"
                    expanded: false

                    bodyComponent: Component {
                        PreferenceGroup {
                            connectTop: false

                            PreferenceInput {
                                label: I18n.tr("Custom label")
                                placeholderText: I18n.tr("Widget default")
                                value: String(root.value("customLabel") || "")
                                modified: root.isModified("customLabel")
                                onEditingFinished: val => root.set("customLabel", String(val || "").trim() || undefined)
                                onResetRequested: root.reset("customLabel")
                            }

                            PreferenceToggle {
                                icon: "emoji_symbols"
                                text: I18n.tr("Show icon / glyph")
                                checked: root.value("showGlyph") !== false
                                modified: root.isModified("showGlyph")
                                onToggled: checked => root.set("showGlyph", checked ? undefined : false)
                                onResetRequested: root.reset("showGlyph")
                            }

                            PreferenceInput {
                                visible: ["launcherButton", "powerButton", "customButton"].indexOf(root.widgetId) !== -1
                                label: I18n.tr("Custom image path")
                                placeholderText: "~/.config/nyxuri/logo.svg"
                                value: String(root.value("customImage") || "")
                                modified: root.isModified("customImage")
                                onEditingFinished: val => root.set("customImage", String(val || "").trim() || undefined)
                                onResetRequested: root.reset("customImage")
                            }

                            PreferenceToggle {
                                visible: ["launcherButton", "powerButton", "customButton"].indexOf(root.widgetId) !== -1 && String(root.value("customImage") || "") !== ""
                                icon: "invert_colors"
                                text: I18n.tr("Tint custom image")
                                checked: root.value("customImageColorize") === true
                                modified: root.isModified("customImageColorize")
                                onToggled: checked => root.set("customImageColorize", checked ? true : undefined)
                                onResetRequested: root.reset("customImageColorize")
                            }
                        }
                    }
                }

                // ---- 5. Behavior & 9-Gesture Actions (collapsed by default) ----
                PreferenceCollapsibleGroup {
                    visible: root.showStyleGroups
                    title: I18n.tr("Gestures & actions")
                    subtitle: (root.entry && root.entry.overrides && root.entry.overrides.actions && Object.keys(root.entry.overrides.actions).length > 0) ? I18n.tr("%1 custom overrides active").arg(Object.keys(root.entry.overrides.actions).length) : I18n.tr("Using bar defaults")
                    icon: "touch_app"
                    expanded: false

                    bodyComponent: Component {
                        PreferenceGroup {
                            connectTop: false

                            PreferenceToggle {
                                icon: "touch_app"
                                text: I18n.tr("Interactive")
                                subtext: I18n.tr("Off lets clicks pass straight through to the bar dead zone")
                                checked: root.value("interactive") !== false
                                modified: root.isModified("interactive")
                                onToggled: checked => root.set("interactive", checked ? undefined : false)
                                onResetRequested: root.reset("interactive")
                            }

                            PreferenceSelect {
                                icon: "tooltip"
                                label: I18n.tr("Show tooltip")
                                model: [
                                    { value: "inherit", label: I18n.tr("Inherit bar default") },
                                    { value: "on", label: I18n.tr("Always on") },
                                    { value: "off", label: I18n.tr("Off") }
                                ]
                                currentValue: {
                                    const v = root.entry?.overrides?.showTooltip;
                                    if (v === true) return "on";
                                    if (v === false) return "off";
                                    return "inherit";
                                }
                                inputRegionService: PopupInputRegionService
                                modified: root.entry?.overrides?.showTooltip !== undefined
                                onSelected: val => {
                                    const s = String(val);
                                    root.set("showTooltip", s === "inherit" ? undefined : (s === "on"));
                                }
                                onResetRequested: root.reset("showTooltip")
                            }

                            PreferenceSelect {
                                icon: "repeat"
                                label: I18n.tr("Scroll repeat mode")
                                model: [
                                    { value: "auto", label: I18n.tr("Auto") },
                                    { value: "gesture", label: I18n.tr("Once per gesture") },
                                    { value: "steps", label: I18n.tr("Every wheel step") }
                                ]
                                currentValue: String(root.value("scrollRepeat") || "auto")
                                inputRegionService: PopupInputRegionService
                                modified: root.isModified("scrollRepeat")
                                onSelected: val => root.set("scrollRepeat", String(val) === "auto" ? undefined : String(val))
                                onResetRequested: root.reset("scrollRepeat")
                            }

                            Repeater {
                                model: root.value("interactive") !== false ? BarClickActions.gestures : []
                                delegate: BarGestureActionRow {
                                    required property string modelData
                                    gesture: modelData
                                    configuredSpec: root.entry && root.entry.overrides && root.entry.overrides.actions ? root.entry.overrides.actions[modelData] : undefined
                                    defaultSpec: BarClickActions.inheritedActionFor(root.widgetId, modelData, root.barAxes ? root.barAxes.actions : null)
                                    onChanged: spec => root.setGestureAction(modelData, spec)
                                }
                            }
                        }
                    }
                }

                // ---- 6. Overflow ----
                PreferenceHeader {
                    visible: root.showOverflowGroup
                    text: I18n.tr("Overflow")
                }

                PreferenceGroup {
                    visible: root.showOverflowGroup

                    PreferenceSelect {
                        icon: "more_horiz"
                        label: I18n.tr("When the bar is full")
                        model: [
                            { "value": "section", "label": I18n.tr("Follow lane") },
                            { "value": "auto", "label": I18n.tr("May collapse into the overflow menu") },
                            { "value": "bar", "label": I18n.tr("Always stay in the bar") },
                            { "value": "always", "label": I18n.tr("Always in the overflow menu") }
                        ]
                        currentValue: root.entry && root.entry.overrides && root.entry.overrides.overflowMode !== undefined ? root.entry.overrides.overflowMode : "section"
                        inputRegionService: PopupInputRegionService
                        modified: !!(root.entry && root.entry.overrides && root.entry.overrides.overflowMode !== undefined)
                        onSelected: value => root.set("overflowMode", String(value) === "section" ? undefined : String(value))
                        onResetRequested: root.set("overflowMode", undefined)
                    }

                    PreferenceSlider {
                        icon: "low_priority"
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
            }
        }
    }
}
