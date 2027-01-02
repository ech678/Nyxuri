pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    readonly property bool effectsSetupNeeded: CompositorDriver.hasConfigFeature("effects") && CompositorDriver.configState("effects") !== "ready" && (CompositorDriver.configState("effects") !== "loading" || CompositorDriver.configFeatureError.length > 0)
    readonly property bool anyModified: Math.abs(PersonalizationConfig.shellBackgroundOpacity - 1.0) > 0.005
        || !PersonalizationConfig.shellBlurEnabled
        || !PersonalizationConfig.shellBlurXray

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        text: I18n.tr("Transparency and blur")
        showReset: root.anyModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setShellBackgroundOpacity(1.0, true);
            PersonalizationConfig.setShellBlurEnabled(true);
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
        PreferenceSlider {
            id: opacitySlider

            icon: "opacity"
            label: I18n.tr("Background opacity")
            valueLabel: Math.round(PersonalizationConfig.shellBackgroundOpacity * 100) + " %"
            value: PersonalizationConfig.shellBackgroundOpacity * 100
            from: 0
            to: 100
            stepSize: 1
            modified: Math.abs(PersonalizationConfig.shellBackgroundOpacity - 1.0) > 0.005
            onMoved: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, false)
            onCommitted: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, true)
            onResetRequested: PersonalizationConfig.setShellBackgroundOpacity(1.0, true)

            SettingsSearchAnchor {
                target: opacitySlider
                anchorId: "theme.section.transparency-and-blur"
            }
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions
            icon: "blur_on"
            text: I18n.tr("Background blur")
            subtext: BlurService.available ? "" : I18n.tr("Unavailable on the current compositor")
            enabled: BlurService.available
            checked: PersonalizationConfig.shellBlurEnabled
            modified: !PersonalizationConfig.shellBlurEnabled
            onToggled: PersonalizationConfig.setShellBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.setShellBlurEnabled(true)
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions && CompositorDriver.supportsEffectsConfig
            icon: "wallpaper"
            text: I18n.tr("Blur wallpaper only")
            subtext: BlurService.effectsIntegrationReady ? I18n.tr("Turning this off also blurs windows and uses more resources") : I18n.tr("Configure %1 blur integration first").arg(CompositorDriver.compositorLabel)
            enabled: BlurService.available && BlurService.effectsIntegrationReady
            checked: PersonalizationConfig.shellBlurXray
            modified: !PersonalizationConfig.shellBlurXray
            onToggled: PersonalizationConfig.setShellBlurXray(checked)
            onResetRequested: PersonalizationConfig.setShellBlurXray(true)
        }
    }
}
