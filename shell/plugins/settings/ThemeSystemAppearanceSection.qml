pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // Lock screen
    PreferenceHeader {
        text: I18n.tr("Lock screen")
    }

    PreferenceSelect {
        id: lockStyleSelect

        first: true
        last: true
        label: I18n.tr("Lock screen style")
        model: PersonalizationConfig.lockScreenStyles
        currentValue: PersonalizationConfig.lockScreenStyle
        inputRegionService: PopupInputRegionService
        onSelected: value => PersonalizationConfig.setLockScreenStyle(value)

        SettingsSearchAnchor {
            target: lockStyleSelect
            anchorId: "theme.section.lock-screen"
        }
    }

    // Cursor
    PreferenceHeader {
        text: I18n.tr("Cursor theme")
    }

    CursorThemeSelect {
        id: cursorThemeRow

        first: true
        enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
        cursorThemes: IconThemeService.availableCursorThemes
        currentCursorTheme: PersonalizationConfig.cursorTheme
        inputRegionService: PopupInputRegionService
        onAccepted: value => IconThemeService.setCursorTheme(value)

        SettingsSearchAnchor {
            target: cursorThemeRow
            anchorId: "theme.section.cursor-theme"
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: IconThemeService.cursorLastError !== ""
        tone: "error"
        message: IconThemeService.cursorLastError
    }

    PreferenceSlider {
        enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
        label: I18n.tr("Cursor size")
        valueLabel: Math.round(PersonalizationConfig.cursorSize) + " " + I18n.tr("pixels")
        value: PersonalizationConfig.cursorSize
        from: 12
        to: 128
        stepSize: 1
        onMoved: value => IconThemeService.setCursorSize(Math.round(value), false)
        onCommitted: value => IconThemeService.setCursorSize(Math.round(value), true)
    }

    PreferenceToggle {
        enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
        text: I18n.tr("Hide while typing")
        checked: PersonalizationConfig.cursorHideWhenTyping
        onToggled: IconThemeService.setCursorHideWhenTyping(checked)
    }

    PreferenceSlider {
        last: true
        enabled: !CompositorDriver.hasConfigFeature("cursor") || CompositorDriver.configReady("cursor")
        label: I18n.tr("Hide after timeout")
        valueLabel: PersonalizationConfig.cursorHideAfterInactiveMs === 0 ? I18n.tr("Off") : Math.round(PersonalizationConfig.cursorHideAfterInactiveMs) + " " + I18n.tr("milliseconds")
        value: PersonalizationConfig.cursorHideAfterInactiveMs
        from: 0
        to: 5000
        stepSize: 100
        onMoved: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), false)
        onCommitted: value => IconThemeService.setCursorHideAfterInactiveMs(Math.round(value), true)
    }

    // Icon theme
    PreferenceHeader {
        text: I18n.tr("Icon theme")
    }

    PreferenceSelect {
        id: iconThemeSelect

        first: true
        last: true
        label: I18n.tr("Icon theme")
        model: IconThemeService.availableIconThemes
        currentValue: PersonalizationConfig.iconTheme
        inputRegionService: PopupInputRegionService
        onSelected: value => IconThemeService.setIconTheme(value)

        SettingsSearchAnchor {
            target: iconThemeSelect
            anchorId: "theme.section.icon-theme"
        }
    }
}
