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

    readonly property bool effectsSetupNeeded: CompositorDriver.hasConfigFeature("effects") && CompositorDriver.configState("effects") !== "ready" && (CompositorDriver.configState("effects") !== "loading" || CompositorDriver.configFeatureError.length > 0)
    readonly property bool anyModified: Math.abs(PersonalizationConfig.shellBackgroundOpacity - 0.82) > 0.005
        || (CompositorDriver.supportsBlurRegions && !PersonalizationConfig.shellBlurEnabled)
        || (CompositorDriver.supportsBlurRegions && CompositorDriver.supportsEffectsConfig && !PersonalizationConfig.shellBlurXray)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        text: I18n.tr("Transparency and blur")
        showReset: root.anyModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setShellBackgroundOpacity(0.82, true);
            if (CompositorDriver.supportsBlurRegions)
                PersonalizationConfig.setShellBlurEnabled(true);
            if (CompositorDriver.supportsBlurRegions && CompositorDriver.supportsEffectsConfig)
                PersonalizationConfig.setShellBlurXray(true);
        }
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: BlurService.lastError !== ""
        tone: "error"
        message: BlurService.lastError
    }

    Loader {
        Layout.fillWidth: true
        Layout.bottomMargin: active ? M3Tokens.spacing.extraSmall : 0
        active: root.effectsSetupNeeded
        visible: active
        sourceComponent: CompositorSetupPrompt {
            title: I18n.tr("Background effects")
            description: I18n.tr("Create or connect the Nyxuri X-Ray rules.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("effects")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "effects"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("effects")
        }
    }

    PreferenceGroup {
        PreferenceAction {
            visible: !CompositorDriver.supportsBlurRegions && CompositorDriver.sessionCompositor === "umbriel"
            icon: "blur_on"
            text: I18n.tr("Background blur is managed by %1").arg(CompositorDriver.compositorLabel)
            subtext: I18n.tr("Edit ~/.config/umbriel/appearance.toml and rules.toml to customize blur")
            trailingIcon: "open_in_new"
            onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.xdgConfigHome + "/umbriel/appearance.toml"))
        }

        PreferenceInfo {
            visible: !CompositorDriver.supportsBlurRegions && CompositorDriver.available && CompositorDriver.sessionCompositor !== "umbriel"
            icon: "blur_on"
            label: I18n.tr("Background blur is managed by %1").arg(CompositorDriver.compositorLabel)
            subtext: I18n.tr("Configure background blur in your compositor settings")
        }

        PreferenceToggle {
            id: blurToggle

            visible: CompositorDriver.supportsBlurRegions
            icon: "blur_on"
            text: I18n.tr("Background blur")
            subtext: BlurService.available
                ? I18n.tr("Applies to Shell panels and windows; blur strength is managed by the compositor")
                : I18n.tr("Unavailable on the current compositor")
            enabled: BlurService.available
            checked: PersonalizationConfig.shellBlurEnabled
            modified: !PersonalizationConfig.shellBlurEnabled
            onToggled: checked => PersonalizationConfig.setShellBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.setShellBlurEnabled(true)
        }

        PreferenceSlider {
            id: opacitySlider

            icon: "opacity"
            label: I18n.tr("Panel background opacity")
            subtext: I18n.tr("Applies to sidebars, launcher, dock, notifications, and popups; set to 100% for solid panels (floating windows follow compositor window rules)")
            valueLabel: Math.round(PersonalizationConfig.shellBackgroundOpacity * 100) + " %"
            value: Math.round(PersonalizationConfig.shellBackgroundOpacity * 100)
            from: 0
            to: 100
            stepSize: 1
            modified: Math.abs(PersonalizationConfig.shellBackgroundOpacity - 0.82) > 0.005
            onMoved: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, false)
            onCommitted: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, true)
            onResetRequested: PersonalizationConfig.setShellBackgroundOpacity(0.82, true)

            SettingsSearchAnchor {
                target: opacitySlider
                anchorId: "theme.section.transparency-and-blur"
            }
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions && CompositorDriver.supportsEffectsConfig
            icon: "wallpaper"
            text: I18n.tr("Blur wallpaper only")
            subtext: BlurService.effectsIntegrationReady ? I18n.tr("Turning this off also blurs windows and uses more resources") : I18n.tr("Configure %1 blur integration first").arg(CompositorDriver.compositorLabel)
            enabled: BlurService.available && BlurService.effectsIntegrationReady
            checked: PersonalizationConfig.shellBlurXray
            modified: !PersonalizationConfig.shellBlurXray
            onToggled: checked => PersonalizationConfig.setShellBlurXray(checked)
            onResetRequested: PersonalizationConfig.setShellBlurXray(true)
        }
    }
}
