import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../common"
import "../../../services/BarDefaults.js" as BarDefaults
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property var detectedScreens: Quickshell.screens
    readonly property var axes: PersonalizationConfig.barAxes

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

    PreferenceHeader {
        first: true
        text: I18n.tr("Autohide")
    }

    PreferenceGroup {
        PreferenceSelect {
            id: autoHideModePicker
            label: I18n.tr("Auto hide")
            subtext: I18n.tr("Off keeps bar pinned; Autohide reveals on edge hover; Smart reveals when no window overlaps")
            currentValue: root.axes.autoHideSmart ? "smart" : (root.axes.autoHide ? "on" : "off")
            model: [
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
            inputRegionService: PopupInputRegionService
            modified: root.axes.autoHide !== BarDefaults.DEFAULTS.autoHide || root.axes.autoHideSmart !== BarDefaults.DEFAULTS.autoHideSmart
            onSelected: value => PersonalizationConfig.setBarAutoHideMode(String(value))
            onResetRequested: PersonalizationConfig.setBarAutoHideMode("off")

            SettingsSearchAnchor {
                target: autoHideModePicker
                anchorId: "bar.behavior.autohide"
            }
        }

        PreferenceSlider {
            visible: root.axes.autoHide
            label: I18n.tr("Hide delay")
            from: 0
            to: 2000
            stepSize: 50
            value: root.axes.autoHideDelay
            valueLabel: root.axes.autoHideDelay + " ms"
            modified: root.axes.autoHideDelay !== BarDefaults.DEFAULTS.autoHideDelay
            onMoved: value => PersonalizationConfig.setBarAutoHideDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarAutoHideDelay(BarDefaults.DEFAULTS.autoHideDelay)
        }

        PreferenceSlider {
            visible: root.axes.autoHide
            label: I18n.tr("Reveal delay")
            from: 0
            to: 1000
            stepSize: 50
            value: root.axes.autoShowDelay
            valueLabel: root.axes.autoShowDelay + " ms"
            modified: root.axes.autoShowDelay !== BarDefaults.DEFAULTS.autoShowDelay
            onMoved: value => PersonalizationConfig.setBarAutoShowDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarAutoShowDelay(BarDefaults.DEFAULTS.autoShowDelay)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            text: I18n.tr("Strict hover zone")
            subtext: I18n.tr("Keep reveal strip strictly to bar edge thickness")
            checked: root.axes.autoHideStrict
            modified: root.axes.autoHideStrict !== BarDefaults.DEFAULTS.autoHideStrict
            onToggled: checked => PersonalizationConfig.setBarAutoHideStrict(checked)
            onResetRequested: PersonalizationConfig.setBarAutoHideStrict(BarDefaults.DEFAULTS.autoHideStrict)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            text: I18n.tr("Push windows while visible")
            subtext: I18n.tr("Shift tiled windows when the hidden bar slides open")
            checked: root.axes.pushWindows
            modified: root.axes.pushWindows !== BarDefaults.DEFAULTS.pushWindows
            onToggled: checked => PersonalizationConfig.setBarPushWindows(checked)
            onResetRequested: PersonalizationConfig.setBarPushWindows(BarDefaults.DEFAULTS.pushWindows)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            text: I18n.tr("Reveal on Super key")
            checked: root.axes.superReveal
            modified: root.axes.superReveal !== BarDefaults.DEFAULTS.superReveal
            onToggled: checked => PersonalizationConfig.setBarSuperReveal(checked)
            onResetRequested: PersonalizationConfig.setBarSuperReveal(BarDefaults.DEFAULTS.superReveal)
        }

        PreferenceToggle {
            visible: root.axes.autoHide
            text: I18n.tr("Peek on workspace switch")
            checked: root.axes.peekOnWorkspaceSwitch
            modified: root.axes.peekOnWorkspaceSwitch !== BarDefaults.DEFAULTS.peekOnWorkspaceSwitch
            onToggled: checked => PersonalizationConfig.setBarPeekOnWorkspaceSwitch(checked)
            onResetRequested: PersonalizationConfig.setBarPeekOnWorkspaceSwitch(BarDefaults.DEFAULTS.peekOnWorkspaceSwitch)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Window & visibility")
    }

    PreferenceGroup {
        PreferenceToggle {
            visible: !root.axes.autoHide
            text: I18n.tr("Overlap windows (non-exclusive)")
            subtext: I18n.tr("Let maximized and tiled windows sit behind the bar")
            checked: root.axes.nonExclusive
            modified: root.axes.nonExclusive !== BarDefaults.DEFAULTS.nonExclusive
            onToggled: checked => PersonalizationConfig.setBarNonExclusive(checked)
            onResetRequested: PersonalizationConfig.setBarNonExclusive(BarDefaults.DEFAULTS.nonExclusive)
        }

        PreferenceToggle {
            text: I18n.tr("Hide in overview")
            checked: root.axes.hideOnOverview
            modified: root.axes.hideOnOverview !== BarDefaults.DEFAULTS.hideOnOverview
            onToggled: checked => PersonalizationConfig.setBarHideOnOverview(checked)
            onResetRequested: PersonalizationConfig.setBarHideOnOverview(BarDefaults.DEFAULTS.hideOnOverview)
        }

        PreferenceToggle {
            text: I18n.tr("Hide over fullscreen")
            checked: root.axes.hideOnFullscreen
            modified: root.axes.hideOnFullscreen !== BarDefaults.DEFAULTS.hideOnFullscreen
            onToggled: checked => PersonalizationConfig.setBarHideOnFullscreen(checked)
            onResetRequested: PersonalizationConfig.setBarHideOnFullscreen(BarDefaults.DEFAULTS.hideOnFullscreen)
        }

        PreferenceToggle {
            text: I18n.tr("Click-through empty bar")
            subtext: I18n.tr("Forward pointer clicks in blank space to windows behind")
            checked: root.axes.clickThrough
            modified: root.axes.clickThrough !== BarDefaults.DEFAULTS.clickThrough
            onToggled: checked => PersonalizationConfig.setBarClickThrough(checked)
            onResetRequested: PersonalizationConfig.setBarClickThrough(BarDefaults.DEFAULTS.clickThrough)
        }

        PreferenceToggle {
            text: I18n.tr("1px bleed inset")
            subtext: I18n.tr("Work around sub-pixel compositor gap on edge-flush bars")
            checked: root.axes.bleedInset
            modified: root.axes.bleedInset !== BarDefaults.DEFAULTS.bleedInset
            onToggled: checked => PersonalizationConfig.setBarBleedInset(checked)
            onResetRequested: PersonalizationConfig.setBarBleedInset(BarDefaults.DEFAULTS.bleedInset)
        }
    }

    PreferenceHeader {
        text: I18n.tr("Interactions")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Hover popouts")
            subtext: I18n.tr("Open widget popups when hovering instead of clicking")
            checked: root.axes.hoverPopouts
            modified: root.axes.hoverPopouts !== BarDefaults.DEFAULTS.hoverPopouts
            onToggled: checked => PersonalizationConfig.setBarHoverPopouts(checked)
            onResetRequested: PersonalizationConfig.setBarHoverPopouts(BarDefaults.DEFAULTS.hoverPopouts)
        }

        PreferenceSlider {
            visible: root.axes.hoverPopouts
            label: I18n.tr("Popout intent delay")
            from: 0
            to: 1000
            stepSize: 25
            value: root.axes.hoverPopoutDelay
            valueLabel: root.axes.hoverPopoutDelay + " ms"
            modified: root.axes.hoverPopoutDelay !== BarDefaults.DEFAULTS.hoverPopoutDelay
            onMoved: value => PersonalizationConfig.setBarHoverPopoutDelay(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarHoverPopoutDelay(BarDefaults.DEFAULTS.hoverPopoutDelay)
        }

        PreferenceSelect {
            label: I18n.tr("Leading edge wheel")
            model: root.scrollActionOptions
            currentValue: root.axes.leftScrollAction
            inputRegionService: PopupInputRegionService
            modified: root.axes.leftScrollAction !== BarDefaults.DEFAULTS.leftScrollAction
            onSelected: value => PersonalizationConfig.setBarLeftScrollAction(String(value))
            onResetRequested: PersonalizationConfig.setBarLeftScrollAction(BarDefaults.DEFAULTS.leftScrollAction)
        }

        PreferenceSelect {
            label: I18n.tr("Trailing edge wheel")
            model: root.scrollActionOptions
            currentValue: root.axes.rightScrollAction
            inputRegionService: PopupInputRegionService
            modified: root.axes.rightScrollAction !== BarDefaults.DEFAULTS.rightScrollAction
            onSelected: value => PersonalizationConfig.setBarRightScrollAction(String(value))
            onResetRequested: PersonalizationConfig.setBarRightScrollAction(BarDefaults.DEFAULTS.rightScrollAction)
        }

        PreferenceToggle {
            text: I18n.tr("Show scroll hints")
            checked: root.axes.showScrollHints
            modified: root.axes.showScrollHints !== BarDefaults.DEFAULTS.showScrollHints
            onToggled: checked => PersonalizationConfig.setBarShowScrollHints(checked)
            onResetRequested: PersonalizationConfig.setBarShowScrollHints(BarDefaults.DEFAULTS.showScrollHints)
        }

        PreferenceToggle {
            text: I18n.tr("Reverse wheel direction")
            checked: root.axes.reverseScroll
            modified: root.axes.reverseScroll !== BarDefaults.DEFAULTS.reverseScroll
            onToggled: checked => PersonalizationConfig.setBarReverseScroll(checked)
            onResetRequested: PersonalizationConfig.setBarReverseScroll(BarDefaults.DEFAULTS.reverseScroll)
        }

        PreferenceToggle {
            text: I18n.tr("Wrap workspace scroll")
            subtext: I18n.tr("Loop around when wheeling past first or last workspace")
            checked: root.axes.scrollWrap
            modified: root.axes.scrollWrap !== BarDefaults.DEFAULTS.scrollWrap
            onToggled: checked => PersonalizationConfig.setBarScrollWrap(checked)
            onResetRequested: PersonalizationConfig.setBarScrollWrap(BarDefaults.DEFAULTS.scrollWrap)
        }

        PreferenceSelect {
            label: I18n.tr("Empty bar middle click")
            model: root.emptyClickActionOptions
            currentValue: root.axes.middleClickAction
            inputRegionService: PopupInputRegionService
            modified: root.axes.middleClickAction !== BarDefaults.DEFAULTS.middleClickAction
            onSelected: value => PersonalizationConfig.setBarMiddleClickAction(String(value))
            onResetRequested: PersonalizationConfig.setBarMiddleClickAction(BarDefaults.DEFAULTS.middleClickAction)
        }

        PreferenceInput {
            visible: root.axes.middleClickAction === "command"
            label: I18n.tr("Middle click command")
            placeholderText: "alacritty"
            value: (root.axes.middleClickCommand || []).join(" ")
            emptyIsValid: true
            modified: (root.axes.middleClickCommand || []).length > 0
            onEditingFinished: value => PersonalizationConfig.setBarMiddleClickCommand(String(value || "").trim().split(/\s+/).filter(Boolean))
            onResetRequested: PersonalizationConfig.setBarMiddleClickCommand([])
        }

        PreferenceSelect {
            label: I18n.tr("Empty bar right click")
            model: root.emptyClickActionOptions
            currentValue: root.axes.rightClickAction
            inputRegionService: PopupInputRegionService
            modified: root.axes.rightClickAction !== BarDefaults.DEFAULTS.rightClickAction
            onSelected: value => PersonalizationConfig.setBarRightClickAction(String(value))
            onResetRequested: PersonalizationConfig.setBarRightClickAction(BarDefaults.DEFAULTS.rightClickAction)
        }

        PreferenceInput {
            visible: root.axes.rightClickAction === "command"
            label: I18n.tr("Right click command")
            placeholderText: "alacritty"
            value: (root.axes.rightClickCommand || []).join(" ")
            emptyIsValid: true
            modified: (root.axes.rightClickCommand || []).length > 0
            onEditingFinished: value => PersonalizationConfig.setBarRightClickCommand(String(value || "").trim().split(/\s+/).filter(Boolean))
            onResetRequested: PersonalizationConfig.setBarRightClickCommand([])
        }
    }

    PreferenceHeader {
        text: I18n.tr("Displays")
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
