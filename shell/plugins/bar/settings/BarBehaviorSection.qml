pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "../common"
import qs.services.bar

// Behavior tab for Bar settings (pure M3 Expressive):
// - Autohide mode uses an inline connected M3.ButtonGroup (Off | Autohide | Smart)
// - Secondary wheel options, 1px bleed inset, and empty-bar click actions fold
//   cleanly into a standard PreferenceCollapsibleGroup
ColumnLayout {
    id: root

    readonly property var detectedScreens: Quickshell.screens
    readonly property var axes: PersonalizationConfig.barAxes

    readonly property var autoHideOptions: [
        {
            "value": "off",
            "label": I18n.tr("Off")
        },
        {
            "value": "on",
            "label": I18n.tr("Autohide")
        },
        {
            "value": "smart",
            "label": I18n.tr("Smart")
        }
    ]

    readonly property string autoHideModeValue: root.axes.autoHideSmart ? "smart" : (root.axes.autoHide ? "on" : "off")

    readonly property var scrollActionOptions: [
        {
            "value": "brightness",
            "label": I18n.tr("Adjust brightness")
        },
        {
            "value": "volume",
            "label": I18n.tr("Adjust volume")
        },
        {
            "value": "workspace",
            "label": I18n.tr("Switch workspace")
        },
        {
            "value": "content",
            "label": I18n.tr("Scroll overview content")
        },
        {
            "value": "none",
            "label": I18n.tr("Do nothing")
        }
    ]

    readonly property var emptyClickActionOptions: BarWidgetActions.ids.filter(id => id !== "default").map(id => ({
                "value": id,
                "label": BarWidgetActions.label(id)
            }))

    function indexIn(list, value): int {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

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

    readonly property bool modAutoHideMode: root.axes.autoHide !== BarDefaults.defaults.autoHide || root.axes.autoHideSmart !== BarDefaults.defaults.autoHideSmart
    readonly property bool modAutoHideDelay: root.axes.autoHideDelay !== BarDefaults.defaults.autoHideDelay
    readonly property bool modAutoShowDelay: root.axes.autoShowDelay !== BarDefaults.defaults.autoShowDelay
    readonly property bool modAutoHideStrict: root.axes.autoHideStrict !== BarDefaults.defaults.autoHideStrict
    readonly property bool modPushWindows: root.axes.pushWindows !== BarDefaults.defaults.pushWindows
    readonly property bool modSuperReveal: root.axes.superReveal !== BarDefaults.defaults.superReveal
    readonly property bool modPeekWorkspace: root.axes.peekOnWorkspaceSwitch !== BarDefaults.defaults.peekOnWorkspaceSwitch
    readonly property bool autohideModified: root.modAutoHideMode
        || (root.axes.autoHide && (root.modAutoHideDelay || root.modAutoShowDelay || root.modAutoHideStrict || root.modPushWindows || root.modSuperReveal || root.modPeekWorkspace))

    readonly property bool modNonExclusive: root.axes.nonExclusive !== BarDefaults.defaults.nonExclusive
    readonly property bool modHideOverview: root.axes.hideOnOverview !== BarDefaults.defaults.hideOnOverview
    readonly property bool modHideFullscreen: root.axes.hideOnFullscreen !== BarDefaults.defaults.hideOnFullscreen
    readonly property bool modClickThrough: root.axes.clickThrough !== BarDefaults.defaults.clickThrough
    readonly property bool modBleedInset: root.axes.bleedInset !== BarDefaults.defaults.bleedInset
    readonly property bool visibilityModified: (!root.axes.autoHide && root.modNonExclusive)
        || root.modHideOverview
        || root.modHideFullscreen
        || root.modClickThrough

    readonly property bool modHoverPopouts: root.axes.hoverPopouts !== BarDefaults.defaults.hoverPopouts
    readonly property bool modHoverPopoutDelay: root.axes.hoverPopoutDelay !== BarDefaults.defaults.hoverPopoutDelay
    readonly property bool modLeftScroll: root.axes.leftScrollAction !== BarDefaults.defaults.leftScrollAction
    readonly property bool modRightScroll: root.axes.rightScrollAction !== BarDefaults.defaults.rightScrollAction
    readonly property bool modShowScrollHints: root.axes.showScrollHints !== BarDefaults.defaults.showScrollHints
    readonly property bool modReverseScroll: root.axes.reverseScroll !== BarDefaults.defaults.reverseScroll
    readonly property bool modScrollWrap: root.axes.scrollWrap !== BarDefaults.defaults.scrollWrap
    readonly property bool modMiddleClick: root.axes.middleClickAction !== BarDefaults.defaults.middleClickAction
    readonly property bool modMiddleCmd: (root.axes.middleClickCommand || []).length > 0
    readonly property bool modRightClick: root.axes.rightClickAction !== BarDefaults.defaults.rightClickAction
    readonly property bool modRightCmd: (root.axes.rightClickCommand || []).length > 0
    readonly property bool interactionsModified: root.modHoverPopouts
        || (root.axes.hoverPopouts && root.modHoverPopoutDelay)
        || root.modLeftScroll
        || root.modRightScroll
        || root.modShowScrollHints

    readonly property int extraBehaviorOverrideCount: (root.modBleedInset ? 1 : 0)
        + (root.modReverseScroll ? 1 : 0)
        + (root.modScrollWrap ? 1 : 0)
        + (root.modMiddleClick || root.modMiddleCmd ? 1 : 0)
        + (root.modRightClick || root.modRightCmd ? 1 : 0)

    readonly property bool screensModified: PersonalizationConfig.barScreenList.length > 0

    spacing: M3Tokens.dp(2)

    // ---- 1. Autohide ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Autohide")
        showReset: root.autohideModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarAutoHideMode("off");
            PersonalizationConfig.setBarAutoHideDelay(BarDefaults.defaults.autoHideDelay);
            PersonalizationConfig.setBarAutoShowDelay(BarDefaults.defaults.autoShowDelay);
            PersonalizationConfig.setBarAutoHideStrict(BarDefaults.defaults.autoHideStrict);
            PersonalizationConfig.setBarPushWindows(BarDefaults.defaults.pushWindows);
            PersonalizationConfig.setBarSuperReveal(BarDefaults.defaults.superReveal);
            PersonalizationConfig.setBarPeekOnWorkspaceSwitch(BarDefaults.defaults.peekOnWorkspaceSwitch);
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            id: autoHideModePicker
            icon: "visibility_off"
            label: I18n.tr("Auto hide")
            subtext: I18n.tr("Off stays pinned; Autohide reveals on edge hover; Smart hides only when overlapped")
            model: root.autoHideOptions
            selectedIndex: root.indexIn(root.autoHideOptions, root.autoHideModeValue)
            modified: root.modAutoHideMode
            onItemClicked: idx => PersonalizationConfig.setBarAutoHideMode(String(root.autoHideOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarAutoHideMode("off")

            SettingsSearchAnchor {
                target: autoHideModePicker
                anchorId: "bar.behavior.autohide"
            }
        }

        PreferenceSlider {
            visible: root.axes.autoHide
            icon: "timer"
            label: I18n.tr("Hide delay")
            from: 0
            to: 2000
            stepSize: 50
            value: root.axes.autoHideDelay
            valueLabel: root.axes.autoHideDelay + " ms"
            modified: root.modAutoHideDelay
            onMoved: value => PersonalizationConfig.setBarAutoHideDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarAutoHideDelay(BarDefaults.defaults.autoHideDelay)
        }

        PreferenceSlider {
            visible: root.axes.autoHide
            icon: "schedule"
            label: I18n.tr("Reveal delay")
            from: 0
            to: 1000
            stepSize: 50
            value: root.axes.autoShowDelay
            valueLabel: root.axes.autoShowDelay + " ms"
            modified: root.modAutoShowDelay
            onMoved: value => PersonalizationConfig.setBarAutoShowDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarAutoShowDelay(BarDefaults.defaults.autoShowDelay)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            icon: "straighten"
            text: I18n.tr("Strict hover zone")
            subtext: I18n.tr("Keep reveal strip strictly to bar edge thickness")
            checked: root.axes.autoHideStrict
            modified: root.modAutoHideStrict
            onToggled: checked => PersonalizationConfig.setBarAutoHideStrict(checked)
            onResetRequested: PersonalizationConfig.setBarAutoHideStrict(BarDefaults.defaults.autoHideStrict)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            icon: "open_in_full"
            text: I18n.tr("Push windows while visible")
            subtext: I18n.tr("Shift tiled windows when the hidden bar slides open")
            checked: root.axes.pushWindows
            modified: root.modPushWindows
            onToggled: checked => PersonalizationConfig.setBarPushWindows(checked)
            onResetRequested: PersonalizationConfig.setBarPushWindows(BarDefaults.defaults.pushWindows)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            icon: "keyboard_command_key"
            text: I18n.tr("Reveal on Super key")
            checked: root.axes.superReveal
            modified: root.modSuperReveal
            onToggled: checked => PersonalizationConfig.setBarSuperReveal(checked)
            onResetRequested: PersonalizationConfig.setBarSuperReveal(BarDefaults.defaults.superReveal)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            icon: "view_carousel"
            text: I18n.tr("Peek on workspace switch")
            checked: root.axes.peekOnWorkspaceSwitch
            modified: root.modPeekWorkspace
            onToggled: checked => PersonalizationConfig.setBarPeekOnWorkspaceSwitch(checked)
            onResetRequested: PersonalizationConfig.setBarPeekOnWorkspaceSwitch(BarDefaults.defaults.peekOnWorkspaceSwitch)
        }
    }

    // ---- 2. Window & visibility ----
    PreferenceHeader {
        text: I18n.tr("Window & visibility")
        showReset: root.visibilityModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarNonExclusive(BarDefaults.defaults.nonExclusive);
            PersonalizationConfig.setBarHideOnOverview(BarDefaults.defaults.hideOnOverview);
            PersonalizationConfig.setBarHideOnFullscreen(BarDefaults.defaults.hideOnFullscreen);
            PersonalizationConfig.setBarClickThrough(BarDefaults.defaults.clickThrough);
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            visible: !root.axes.autoHide
            icon: "layers"
            text: I18n.tr("Overlap windows (non-exclusive)")
            subtext: I18n.tr("Let maximized and tiled windows sit behind the bar")
            checked: root.axes.nonExclusive
            modified: root.modNonExclusive
            onToggled: checked => PersonalizationConfig.setBarNonExclusive(checked)
            onResetRequested: PersonalizationConfig.setBarNonExclusive(BarDefaults.defaults.nonExclusive)
        }

        PreferenceToggle {
            icon: "dashboard"
            text: I18n.tr("Hide in overview")
            checked: root.axes.hideOnOverview
            modified: root.modHideOverview
            onToggled: checked => PersonalizationConfig.setBarHideOnOverview(checked)
            onResetRequested: PersonalizationConfig.setBarHideOnOverview(BarDefaults.defaults.hideOnOverview)
        }

        PreferenceToggle {
            icon: "fullscreen"
            text: I18n.tr("Hide over fullscreen")
            checked: root.axes.hideOnFullscreen
            modified: root.modHideFullscreen
            onToggled: checked => PersonalizationConfig.setBarHideOnFullscreen(checked)
            onResetRequested: PersonalizationConfig.setBarHideOnFullscreen(BarDefaults.defaults.hideOnFullscreen)
        }

        PreferenceToggle {
            icon: "ads_click"
            text: I18n.tr("Click-through empty bar")
            subtext: I18n.tr("Forward pointer clicks in blank space to windows behind")
            checked: root.axes.clickThrough
            modified: root.modClickThrough
            onToggled: checked => PersonalizationConfig.setBarClickThrough(checked)
            onResetRequested: PersonalizationConfig.setBarClickThrough(BarDefaults.defaults.clickThrough)
        }
    }

    // ---- 3. Interactions ----
    PreferenceHeader {
        text: I18n.tr("Interactions")
        showReset: root.interactionsModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarHoverPopouts(BarDefaults.defaults.hoverPopouts);
            PersonalizationConfig.setBarHoverPopoutDelay(BarDefaults.defaults.hoverPopoutDelay);
            PersonalizationConfig.setBarLeftScrollAction(BarDefaults.defaults.leftScrollAction);
            PersonalizationConfig.setBarRightScrollAction(BarDefaults.defaults.rightScrollAction);
            PersonalizationConfig.setBarShowScrollHints(BarDefaults.defaults.showScrollHints);
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "tooltip"
            text: I18n.tr("Hover popouts")
            subtext: I18n.tr("Open widget popups when hovering instead of clicking")
            checked: root.axes.hoverPopouts
            modified: root.modHoverPopouts
            onToggled: checked => PersonalizationConfig.setBarHoverPopouts(checked)
            onResetRequested: PersonalizationConfig.setBarHoverPopouts(BarDefaults.defaults.hoverPopouts)
        }

        PreferenceSlider {
            visible: root.axes.hoverPopouts
            icon: "timer"
            label: I18n.tr("Popout intent delay")
            from: 0
            to: 1000
            stepSize: 25
            value: root.axes.hoverPopoutDelay
            valueLabel: root.axes.hoverPopoutDelay + " ms"
            modified: root.modHoverPopoutDelay
            onMoved: value => PersonalizationConfig.setBarHoverPopoutDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarHoverPopoutDelay(BarDefaults.defaults.hoverPopoutDelay)
        }

        PreferenceSelect {
            icon: "swipe_left"
            label: I18n.tr("Leading edge wheel")
            model: root.scrollActionOptions
            currentValue: root.axes.leftScrollAction
            inputRegionService: PopupInputRegionService
            modified: root.modLeftScroll
            onSelected: value => PersonalizationConfig.setBarLeftScrollAction(String(value))
            onResetRequested: PersonalizationConfig.setBarLeftScrollAction(BarDefaults.defaults.leftScrollAction)
        }

        PreferenceSelect {
            icon: "swipe_right"
            label: I18n.tr("Trailing edge wheel")
            model: root.scrollActionOptions
            currentValue: root.axes.rightScrollAction
            inputRegionService: PopupInputRegionService
            modified: root.modRightScroll
            onSelected: value => PersonalizationConfig.setBarRightScrollAction(String(value))
            onResetRequested: PersonalizationConfig.setBarRightScrollAction(BarDefaults.defaults.rightScrollAction)
        }

        PreferenceToggle {
            icon: "swap_vert"
            text: I18n.tr("Show scroll hints")
            checked: root.axes.showScrollHints
            modified: root.modShowScrollHints
            onToggled: checked => PersonalizationConfig.setBarShowScrollHints(checked)
            onResetRequested: PersonalizationConfig.setBarShowScrollHints(BarDefaults.defaults.showScrollHints)
        }
    }

    PreferenceCollapsibleGroup {
        title: I18n.tr("More wheel & empty-bar actions")
        subtitle: root.extraBehaviorOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.extraBehaviorOverrideCount) : I18n.tr("Using bar defaults")
        icon: "mouse"
        expanded: false

        PreferenceToggle {
            icon: "sync_alt"
            text: I18n.tr("Reverse wheel direction")
            checked: root.axes.reverseScroll
            modified: root.modReverseScroll
            onToggled: checked => PersonalizationConfig.setBarReverseScroll(checked)
            onResetRequested: PersonalizationConfig.setBarReverseScroll(BarDefaults.defaults.reverseScroll)
        }

        PreferenceToggle {
            icon: "loop"
            text: I18n.tr("Wrap workspace scroll")
            subtext: I18n.tr("Loop around when wheeling past first or last workspace")
            checked: root.axes.scrollWrap
            modified: root.modScrollWrap
            onToggled: checked => PersonalizationConfig.setBarScrollWrap(checked)
            onResetRequested: PersonalizationConfig.setBarScrollWrap(BarDefaults.defaults.scrollWrap)
        }

        PreferenceSelect {
            icon: "mouse"
            label: I18n.tr("Empty bar middle click")
            model: root.emptyClickActionOptions
            currentValue: root.axes.middleClickAction
            inputRegionService: PopupInputRegionService
            modified: root.modMiddleClick
            onSelected: value => PersonalizationConfig.setBarMiddleClickAction(String(value))
            onResetRequested: PersonalizationConfig.setBarMiddleClickAction(BarDefaults.defaults.middleClickAction)
        }

        PreferenceInput {
            visible: root.axes.middleClickAction === "command"
            label: I18n.tr("Middle click command")
            placeholderText: "alacritty"
            value: (root.axes.middleClickCommand || []).join(" ")
            emptyIsValid: true
            modified: root.modMiddleCmd
            onEditingFinished: value => PersonalizationConfig.setBarMiddleClickCommand(String(value || "").trim().split(/\s+/).filter(Boolean))
            onResetRequested: PersonalizationConfig.setBarMiddleClickCommand([])
        }

        PreferenceSelect {
            icon: "mouse"
            label: I18n.tr("Empty bar right click")
            model: root.emptyClickActionOptions
            currentValue: root.axes.rightClickAction
            inputRegionService: PopupInputRegionService
            modified: root.modRightClick
            onSelected: value => PersonalizationConfig.setBarRightClickAction(String(value))
            onResetRequested: PersonalizationConfig.setBarRightClickAction(BarDefaults.defaults.rightClickAction)
        }

        PreferenceInput {
            visible: root.axes.rightClickAction === "command"
            label: I18n.tr("Right click command")
            placeholderText: "alacritty"
            value: (root.axes.rightClickCommand || []).join(" ")
            emptyIsValid: true
            modified: root.modRightCmd
            onEditingFinished: value => PersonalizationConfig.setBarRightClickCommand(String(value || "").trim().split(/\s+/).filter(Boolean))
            onResetRequested: PersonalizationConfig.setBarRightClickCommand([])
        }

        PreferenceToggle {
            icon: "border_outer"
            text: I18n.tr("1px bleed inset")
            subtext: I18n.tr("Work around sub-pixel compositor gap on edge-flush bars")
            checked: root.axes.bleedInset
            modified: root.modBleedInset
            onToggled: checked => PersonalizationConfig.setBarBleedInset(checked)
            onResetRequested: PersonalizationConfig.setBarBleedInset(BarDefaults.defaults.bleedInset)
        }
    }

    // ---- 4. Displays ----
    PreferenceHeader {
        text: I18n.tr("Displays")
        showReset: root.screensModified
        resetText: I18n.tr("Show on all displays")
        onResetRequested: PersonalizationConfig.setBarScreenList([])
    }

    PreferenceGroup {
        id: screensGroup

        SettingsSearchAnchor {
            target: screensGroup
            anchorId: "bar.behavior.screens"
        }

        PreferenceInfo {
            visible: root.detectedScreens.length <= 1
            icon: "monitor"
            label: I18n.tr("Single display active — bar follows primary monitor")
            subtext: root.detectedScreens.length === 1 ? String(root.detectedScreens[0].name || "") : ""
        }

        Repeater {
            model: root.detectedScreens.length > 1 ? root.detectedScreens : []

            delegate: PreferenceToggle {
                required property var modelData
                required property int index

                readonly property string screenName: String(modelData?.name ?? "")
                readonly property bool selected: PersonalizationConfig.barScreenList.length === 0 || PersonalizationConfig.barScreenList.indexOf(screenName) !== -1

                icon: "monitor"
                text: screenName
                subtext: (modelData?.width ?? 0) + " × " + (modelData?.height ?? 0)
                checked: selected
                onToggled: checked => root.toggleBarScreen(screenName, checked)
            }
        }
    }
}
