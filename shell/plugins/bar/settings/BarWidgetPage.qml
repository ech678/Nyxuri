import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.bar
import qs.services.shell
import qs.ui
import qs.commons.i18n
import "../common"
import "../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults
import qs.ui.preferences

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
    property var barAxes: PersonalizationConfig.barAxes

    readonly property var entry: PersonalizationConfig.barEntryByUid(root.widgetUid)
    readonly property string parentGroupUid: PersonalizationConfig.barEntryParentGroupUid(root.widgetUid)
    readonly property string widgetId: root.entry ? root.entry.widgetId : ""
    readonly property bool entryAlive: root.entry !== null
    // D4g batch two: the editor edits the selected bar; on a rail, widgets
    // without a catalog rail face get the capability note.
    readonly property bool editingOnRail: root.entryAlive && (root.barAxes.position === "left" || root.barAxes.position === "right")
    readonly property bool hasOverrides: !!(root.entry && root.entry.overrides && Object.keys(root.entry.overrides).length > 0)
    readonly property int styleOverrideCount: {
        const o = root.entry && root.entry.overrides ? root.entry.overrides : null;
        if (!o)
            return 0;
        const keys = ["color", "textColor", "iconColor", "opacity", "radius", "fontScale", "iconScale", "padding", "verticalInset", "borderWidth", "borderColor"];
        let n = 0;
        for (let i = 0; i < keys.length; ++i) {
            if (o[keys[i]] !== undefined)
                n += 1;
        }
        return n;
    }
    readonly property bool hasStyleOverrides: root.styleOverrideCount > 0
    // dux OverflowLayout.pinned: spacer/separator/island never leave the
    // bar, so their editor pages carry no overflow group.
    readonly property bool showOverflowGroup: root.entryAlive && ["spacer", "separator", "island"].indexOf(root.widgetId) === -1

    // The facade the options pages consume (dux `page` precedent): pages
    // never touch storage — they read and write through these helpers.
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
        const zone = PersonalizationConfig.barEntryZone(root.widgetUid);
        if (zone === "left")
            return I18n.tr("Left");
        if (zone === "middle")
            return I18n.tr("Center");
        if (zone === "right")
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

                    // D4g batch two: capability note — factual today-state,
                    // not a promise (see the catalog header for the audit).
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
                    readonly property string pluginOptionsUrl: BarWidgetRegistry.optionsUrl(root.widgetId)
                    active: root.entryAlive && BarWidgetRegistry.hasOptions(root.widgetId)
                    source: active ? (pluginOptionsUrl !== "" ? pluginOptionsUrl : Qt.resolvedUrl("../options/") + BarWidgetRegistry.optionsFile(root.widgetId)) : ""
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
                        icon: "more_horiz"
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

                BarWidgetStyleSection {
                    id: appearanceGroup
                    visible: root.entryAlive && root.widgetId !== "island" && root.widgetId !== "spacer" && root.widgetId !== "separator"
                    entry: root.entry
                    barAxes: root.barAxes
                    hasStyleOverrides: root.hasStyleOverrides
                    overrideCount: root.styleOverrideCount
                    onOverrideRequested: (key, value) => root.set(key, value)
                }
            }
        }
    }
}
