pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property bool cursorSetupNeeded: CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)
    readonly property bool cursorReady: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // System appearance: Lock screen + Icon theme grouped together.
    PreferenceHeader {
        text: I18n.tr("System appearance")
    }

    PreferenceGroup {
        PreferenceSelect {
            id: lockStyleSelect

            icon: "lock"
            label: I18n.tr("Lock screen style")
            model: PersonalizationConfig.lockScreenStyles
            currentValue: PersonalizationConfig.lockScreenStyle
            modified: PersonalizationConfig.lockScreenStyle !== "default"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setLockScreenStyle(value)
            onResetRequested: PersonalizationConfig.setLockScreenStyle("default")

            SettingsSearchAnchor {
                target: lockStyleSelect
                anchorId: "theme.section.lock-screen"
            }
        }

        PreferenceSelect {
            id: iconThemeSelect

            icon: "apps"
            label: I18n.tr("Icon theme")
            model: IconThemeService.availableIconThemes
            currentValue: PersonalizationConfig.iconTheme
            modified: PersonalizationConfig.iconTheme !== ""
            inputRegionService: PopupInputRegionService
            onSelected: value => IconThemeService.setIconTheme(value)
            onResetRequested: IconThemeService.setIconTheme("")

            SettingsSearchAnchor {
                target: iconThemeSelect
                anchorId: "theme.section.icon-theme"
            }
        }
    }

    // Cursor theme: setup prompt & error banner placed right above its group.
    PreferenceHeader {
        text: I18n.tr("Cursor theme")
    }

    Loader {
        Layout.fillWidth: true
        Layout.bottomMargin: active ? M3Tokens.spacing.extraSmall : 0
        active: root.cursorSetupNeeded
        visible: active
        sourceComponent: CompositorSetupPrompt {
            title: I18n.tr("Cursor integration")
            description: I18n.tr("Create or connect the Nyxuri cursor configuration.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("cursor")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "cursor"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("cursor")
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
        visible: IconThemeService.cursorLastError !== ""
        tone: "error"
        message: IconThemeService.cursorLastError
    }

    PreferenceGroup {
        CursorThemeSelect {
            id: cursorThemeRow

            icon: "arrow_selector_tool"
            enabled: root.cursorReady
            cursorThemes: IconThemeService.availableCursorThemes
            currentCursorTheme: PersonalizationConfig.cursorTheme
            inputRegionService: PopupInputRegionService
            onAccepted: value => IconThemeService.setCursorTheme(value)

            SettingsSearchAnchor {
                target: cursorThemeRow
                anchorId: "theme.section.cursor-theme"
            }
        }

        PreferenceSlider {
            icon: "photo_size_select_large"
            enabled: root.cursorReady
            label: I18n.tr("Cursor size")
            valueLabel: Math.round(PersonalizationConfig.cursorSize) + " " + I18n.tr("pixels")
            value: PersonalizationConfig.cursorSize
            from: 12
            to: 128
            stepSize: 1
            modified: PersonalizationConfig.cursorSize !== 24
            onMoved: value => IconThemeService.setCursorSize(Math.round(value), false)
            onCommitted: value => IconThemeService.setCursorSize(Math.round(value), true)
            onResetRequested: IconThemeService.setCursorSize(24, true)
        }

        PreferenceToggle {
            icon: "keyboard_hide"
            enabled: root.cursorReady
            text: I18n.tr("Hide while typing")
            checked: PersonalizationConfig.cursorHideWhenTyping
            modified: PersonalizationConfig.cursorHideWhenTyping
            onToggled: IconThemeService.setCursorHideWhenTyping(checked)
            onResetRequested: IconThemeService.setCursorHideWhenTyping(false)
        }

        PreferenceSlider {
            icon: "timer"
            enabled: root.cursorReady
            label: I18n.tr("Hide after timeout")
            valueLabel: PersonalizationConfig.cursorHideAfterInactiveMs === 0 ? I18n.tr("Off") : Math.round(PersonalizationConfig.cursorHideAfterInactiveMs) + " " + I18n.tr("milliseconds")
            value: PersonalizationConfig.cursorHideAfterInactiveMs
            from: 0
            to: 5000
            stepSize: 100
            modified: PersonalizationConfig.cursorHideAfterInactiveMs !== 0
            onMoved: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), false)
            onCommitted: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), true)
            onResetRequested: IconThemeService.setCursorHideAfterInactiveMs(0, true)
        }
    }
}
