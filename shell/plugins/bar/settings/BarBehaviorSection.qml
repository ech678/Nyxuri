pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Behavior tab for Bar settings (original 873da75e layout on Noctalia v5
// axes — zero Advanced toggle, secondary tuning tucked into collapsible drawers).
ColumnLayout {
    id: root

    readonly property var detectedScreens: Quickshell.screens
    readonly property var axes: PersonalizationConfig.barAxes
    readonly property var deadZone: root.axes && root.axes.deadZone ? root.axes.deadZone : BarDefaults.defaultDeadZone
    readonly property bool editingMonitor: PersonalizationConfig.selectedMonitorMatch !== ""
    readonly property bool anyAutoHide: root.axes.autoHide === true || root.axes.autoHideSmart === true

    readonly property var layerOptions: [
        { "value": "top", "label": I18n.tr("Top") },
        { "value": "overlay", "label": I18n.tr("Overlay") },
        { "value": "auto", "label": I18n.tr("Auto") }
    ]

    readonly property var autoHideOptions: [
        { "value": "off", "label": I18n.tr("Off") },
        { "value": "on", "label": I18n.tr("Autohide") },
        { "value": "smart", "label": I18n.tr("Smart") }
    ]

    readonly property string autoHideModeValue: root.axes.autoHideSmart ? "smart" : (root.axes.autoHide ? "on" : "off")

    readonly property var scrollModeOptions: [
        { "value": "split", "label": I18n.tr("Split (L/R)") },
        { "value": "unified", "label": I18n.tr("Unified actions") }
    ]

    readonly property var scrollActionOptions: [
        { "value": "brightness", "label": I18n.tr("Adjust brightness") },
        { "value": "volume", "label": I18n.tr("Adjust volume") },
        { "value": "workspace", "label": I18n.tr("Switch workspace") },
        { "value": "content", "label": I18n.tr("Scroll overview content") },
        { "value": "none", "label": I18n.tr("Do nothing") }
    ]

    function indexIn(list, value): int {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    function isMod(key): bool {
        if (root.editingMonitor)
            return PersonalizationConfig.isAxisOverriddenOnSelectedMonitor(key);
        return JSON.stringify(root.axes[key]) !== JSON.stringify(BarDefaults.defaults[key]);
    }

    function isDeadZoneMod(field): bool {
        return JSON.stringify(root.deadZone[field]) !== JSON.stringify(BarDefaults.defaultDeadZone[field]);
    }

    readonly property int extraBehaviorOverrideCount: (root.isMod("autoHideStrict") ? 1 : 0)
        + (root.isMod("hoverPopoutDelay") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("clickThrough") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("scrollMode") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("leftScrollAction") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("rightScrollAction") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("showScrollHints") ? 1 : 0)
        + (!root.anyAutoHide && root.isDeadZoneMod("reverseScroll") ? 1 : 0)
        + Object.keys(root.deadZone.actions || {}).length

    readonly property int globalGestureOverrideCount: Object.keys(root.axes.actions || {}).length

    function toggleBarScreen(screenName, on) {
        const screens = (root.detectedScreens || []).map(screen => screen.name);
        const current = PersonalizationConfig.barScreenList;
        let resolved;
        if (current.length === 0)
            resolved = on ? screens.slice() : screens.filter(name => name !== screenName);
        else
            resolved = on ? current.concat(current.indexOf(screenName) === -1 ? [screenName] : []) : current.filter(name => name !== screenName);
        const allCovered = screens.length > 0 && screens.every(name => resolved.indexOf(name) !== -1);
        PersonalizationConfig.setBarScreenList(allCovered ? [] : resolved);
    }

    spacing: M3Tokens.dp(2)

    // ---- 1. Layer & Space ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Layer & space")
    }

    PreferenceGroup {
        BarSegmentedRow {
            icon: "layers"
            label: I18n.tr("Wayland layer")
            subtext: I18n.tr("Auto promotes above panels while a drawer or menu is open")
            model: root.layerOptions
            selectedIndex: root.indexIn(root.layerOptions, root.axes.layer)
            modified: root.isMod("layer")
            onItemClicked: idx => PersonalizationConfig.setBarLayer(String(root.layerOptions[idx].value))
            onResetRequested: PersonalizationConfig.resetBarAxis("layer")
        }

        PreferenceToggle {
            icon: "vertical_align_top"
            text: I18n.tr("Reserve screen space")
            subtext: I18n.tr("Prevent tiled and maximized windows from overlapping the bar")
            checked: root.axes.reserveSpace !== false
            modified: root.isMod("reserveSpace")
            onToggled: checked => PersonalizationConfig.setBarReserveSpace(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("reserveSpace")
        }

        PreferenceToggle {
            visible: root.anyAutoHide && root.axes.reserveSpace !== false
            icon: "open_in_full"
            text: I18n.tr("Reserve space while revealed")
            checked: root.axes.autoHideReserveSpace === true
            modified: root.isMod("autoHideReserveSpace")
            onToggled: checked => PersonalizationConfig.setBarAutoHideReserveSpace(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("autoHideReserveSpace")
        }
    }

    // ---- 2. Autohide & visibility ----
    PreferenceHeader {
        text: I18n.tr("Autohide & visibility")
    }

    PreferenceGroup {
        BarSegmentedRow {
            id: autoHideModePicker
            icon: "visibility_off"
            label: I18n.tr("Auto hide")
            model: root.autoHideOptions
            selectedIndex: root.indexIn(root.autoHideOptions, root.autoHideModeValue)
            modified: root.isMod("autoHide") || root.isMod("autoHideSmart")
            onItemClicked: idx => PersonalizationConfig.setBarAutoHideMode(String(root.autoHideOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarAutoHideMode("off")

            SettingsSearchAnchor {
                target: autoHideModePicker
                anchorId: "bar.behavior.autohide"
            }
        }

        PreferenceSlider {
            visible: root.axes.autoHide && !root.axes.autoHideSmart
            icon: "timer"
            label: I18n.tr("Hide delay")
            from: 0
            to: 2000
            stepSize: 50
            value: root.axes.autoHideDelay
            valueLabel: root.axes.autoHideDelay + " ms"
            modified: root.isMod("autoHideDelay")
            onMoved: value => PersonalizationConfig.setBarAutoHideDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.resetBarAxis("autoHideDelay")
        }

        PreferenceSlider {
            visible: root.anyAutoHide
            icon: "schedule"
            label: I18n.tr("Reveal delay")
            from: 0
            to: 1000
            stepSize: 50
            value: root.axes.autoShowDelay
            valueLabel: root.axes.autoShowDelay + " ms"
            modified: root.isMod("autoShowDelay")
            onMoved: value => PersonalizationConfig.setBarAutoShowDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.resetBarAxis("autoShowDelay")
        }

        PreferenceToggle {
            visible: root.anyAutoHide
            icon: "keyboard_command_key"
            text: I18n.tr("Reveal on Super key")
            checked: root.axes.superReveal === true
            modified: root.isMod("superReveal")
            onToggled: checked => PersonalizationConfig.setBarSuperReveal(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("superReveal")
        }

        PreferenceToggle {
            visible: root.anyAutoHide
            icon: "view_carousel"
            text: I18n.tr("Peek on workspace switch")
            checked: root.axes.peekOnWorkspaceSwitch === true
            modified: root.isMod("peekOnWorkspaceSwitch")
            onToggled: checked => PersonalizationConfig.setBarPeekOnWorkspaceSwitch(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("peekOnWorkspaceSwitch")
        }

        PreferenceToggle {
            icon: "dashboard"
            text: I18n.tr("Hide in overview")
            checked: root.axes.hideOnOverview === true
            modified: root.isMod("hideOnOverview")
            onToggled: checked => PersonalizationConfig.setBarHideOnOverview(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("hideOnOverview")
        }

        PreferenceToggle {
            icon: "fullscreen"
            text: I18n.tr("Auto-hide over fullscreen")
            checked: root.axes.hideOnFullscreen === true
            modified: root.isMod("hideOnFullscreen")
            onToggled: checked => PersonalizationConfig.setBarHideOnFullscreen(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("hideOnFullscreen")
        }

        PreferenceToggle {
            icon: "tooltip"
            text: I18n.tr("Hover popouts")
            checked: root.axes.hoverPopouts !== false
            modified: root.isMod("hoverPopouts")
            onToggled: checked => PersonalizationConfig.setBarHoverPopouts(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("hoverPopouts")
        }
    }

    // ---- 3. Extra behavior & dead zone (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Extra behavior & dead zone")
        subtitle: root.extraBehaviorOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.extraBehaviorOverrideCount) : I18n.tr("Using bar defaults")
        icon: "tune"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceToggle {
                    visible: root.anyAutoHide
                    icon: "straighten"
                    text: I18n.tr("Strict hide (popups don't pin)")
                    checked: root.axes.autoHideStrict === true
                    modified: root.isMod("autoHideStrict")
                    onToggled: checked => PersonalizationConfig.setBarAutoHideStrict(checked)
                    onResetRequested: PersonalizationConfig.resetBarAxis("autoHideStrict")
                }

                PreferenceSlider {
                    visible: root.axes.hoverPopouts !== false
                    icon: "timer"
                    label: I18n.tr("Popout delay")
                    from: 0
                    to: 1000
                    stepSize: 25
                    value: root.axes.hoverPopoutDelay
                    valueLabel: root.axes.hoverPopoutDelay + " ms"
                    modified: root.isMod("hoverPopoutDelay")
                    onMoved: value => PersonalizationConfig.setBarHoverPopoutDelay(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("hoverPopoutDelay")
                }

                PreferenceToggle {
                    visible: !root.anyAutoHide
                    icon: "ads_click"
                    text: I18n.tr("Click-through empty bar")
                    subtext: I18n.tr("Pass pointer events in blank bar areas to windows behind")
                    checked: root.deadZone.clickThrough === true
                    modified: root.isDeadZoneMod("clickThrough")
                    onToggled: checked => PersonalizationConfig.setBarDeadZoneField("clickThrough", checked)
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("clickThrough", BarDefaults.defaultDeadZone.clickThrough)
                }

                BarSegmentedRow {
                    visible: !root.anyAutoHide && !root.deadZone.clickThrough
                    icon: "swap_vert"
                    label: I18n.tr("Wheel scroll mode")
                    model: root.scrollModeOptions
                    selectedIndex: root.deadZone.scrollMode === "unified" ? 1 : 0
                    modified: root.isDeadZoneMod("scrollMode")
                    onItemClicked: idx => PersonalizationConfig.setBarDeadZoneField("scrollMode", String(root.scrollModeOptions[idx].value))
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("scrollMode", BarDefaults.defaultDeadZone.scrollMode)
                }

                PreferenceSelect {
                    visible: !root.anyAutoHide && !root.deadZone.clickThrough && root.deadZone.scrollMode !== "unified"
                    icon: "swipe_left"
                    label: I18n.tr("Leading edge wheel")
                    model: root.scrollActionOptions
                    currentValue: root.deadZone.leftScrollAction
                    inputRegionService: PopupInputRegionService
                    modified: root.isDeadZoneMod("leftScrollAction")
                    onSelected: val => PersonalizationConfig.setBarDeadZoneField("leftScrollAction", String(val))
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("leftScrollAction", BarDefaults.defaultDeadZone.leftScrollAction)
                }

                PreferenceSelect {
                    visible: !root.anyAutoHide && !root.deadZone.clickThrough && root.deadZone.scrollMode !== "unified"
                    icon: "swipe_right"
                    label: I18n.tr("Trailing edge wheel")
                    model: root.scrollActionOptions
                    currentValue: root.deadZone.rightScrollAction
                    inputRegionService: PopupInputRegionService
                    modified: root.isDeadZoneMod("rightScrollAction")
                    onSelected: val => PersonalizationConfig.setBarDeadZoneField("rightScrollAction", String(val))
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("rightScrollAction", BarDefaults.defaultDeadZone.rightScrollAction)
                }

                PreferenceToggle {
                    visible: !root.anyAutoHide && !root.deadZone.clickThrough && root.deadZone.scrollMode !== "unified"
                    icon: "info"
                    text: I18n.tr("Show scroll hints")
                    checked: root.deadZone.showScrollHints !== false
                    modified: root.isDeadZoneMod("showScrollHints")
                    onToggled: checked => PersonalizationConfig.setBarDeadZoneField("showScrollHints", checked)
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("showScrollHints", BarDefaults.defaultDeadZone.showScrollHints)
                }

                PreferenceToggle {
                    visible: !root.anyAutoHide && !root.deadZone.clickThrough
                    icon: "sync_alt"
                    text: I18n.tr("Reverse wheel direction")
                    checked: root.deadZone.reverseScroll === true
                    modified: root.isDeadZoneMod("reverseScroll")
                    onToggled: checked => PersonalizationConfig.setBarDeadZoneField("reverseScroll", checked)
                    onResetRequested: PersonalizationConfig.setBarDeadZoneField("reverseScroll", BarDefaults.defaultDeadZone.reverseScroll)
                }

                Repeater {
                    model: (!root.anyAutoHide && !root.deadZone.clickThrough) ? BarClickActions.gestures : []
                    delegate: BarGestureActionRow {
                        required property string modelData
                        gesture: modelData
                        configuredSpec: root.deadZone.actions ? root.deadZone.actions[modelData] : undefined
                        defaultSpec: BarClickActions.deadZoneDefaults[modelData] || "none"
                        onChanged: spec => PersonalizationConfig.setBarDeadZoneAction(modelData, spec)
                    }
                }
            }
        }
    }

    // ---- 4. Bar-wide widget gestures (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Bar-wide widget gesture overrides")
        subtitle: root.globalGestureOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.globalGestureOverrideCount) : I18n.tr("Using bar defaults")
        icon: "touch_app"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                Repeater {
                    model: BarClickActions.gestures
                    delegate: BarGestureActionRow {
                        required property string modelData
                        gesture: modelData
                        configuredSpec: root.axes.actions ? root.axes.actions[modelData] : undefined
                        defaultSpec: BarClickActions.builtinDefaults[modelData] || "none"
                        onChanged: spec => PersonalizationConfig.setBarGlobalAction(modelData, spec)
                    }
                }
            }
        }
    }

    // ---- 5. Screens (base bar only) ----
    PreferenceHeader {
        visible: !root.editingMonitor
        text: I18n.tr("Screens")
    }

    PreferenceGroup {
        id: screensGroup
        visible: !root.editingMonitor

        SettingsSearchAnchor {
            target: screensGroup
            anchorId: "bar.behavior.screens"
        }

        Repeater {
            model: root.detectedScreens
            delegate: PreferenceToggle {
                required property var modelData
                icon: "monitor"
                text: String(modelData?.name || "")
                checked: {
                    const list = PersonalizationConfig.barScreenList;
                    return list.length === 0 || list.indexOf(String(modelData?.name || "")) !== -1;
                }
                onToggled: checked => root.toggleBarScreen(String(modelData?.name || ""), checked)
            }
        }
    }
}
