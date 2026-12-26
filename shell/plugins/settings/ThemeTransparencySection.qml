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

    readonly property bool effectsSetupNeeded: CompositorDriver.hasConfigFeature("effects") && CompositorDriver.configState("effects") !== "ready" && (CompositorDriver.configState("effects") !== "loading" || CompositorDriver.configFeatureError.length > 0)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // Transparency and blur
    PreferenceHeader {
        text: I18n.tr("Transparency and blur")
    }

    Loader {
        Layout.fillWidth: true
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

    PreferenceSlider {
        id: opacitySlider

        first: true
        last: !CompositorDriver.supportsBlurRegions
        label: I18n.tr("Background opacity")
        valueLabel: Math.round(PersonalizationConfig.shellBackgroundOpacity * 100) + " %"
        value: PersonalizationConfig.shellBackgroundOpacity * 100
        from: 0
        to: 100
        stepSize: 1
        onMoved: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, false)
        onCommitted: value => PersonalizationConfig.setShellBackgroundOpacity(value / 100, true)

        SettingsSearchAnchor {
            target: opacitySlider
            anchorId: "theme.section.transparency-and-blur"
        }
    }

    PreferenceToggle {
        visible: CompositorDriver.supportsBlurRegions
        text: I18n.tr("Background blur")
        enabled: BlurService.available
        checked: PersonalizationConfig.shellBlurEnabled
        onToggled: PersonalizationConfig.setShellBlurEnabled(checked)
    }

    PreferenceToggle {
        last: true
        visible: CompositorDriver.supportsBlurRegions
        text: I18n.tr("Blur wallpaper only")
        subtext: BlurService.effectsIntegrationReady ? I18n.tr("Turning this off also blurs windows and uses more resources") : I18n.tr("Configure %1 blur integration first").arg(CompositorDriver.compositorLabel)
        enabled: BlurService.available && BlurService.effectsIntegrationReady
        checked: PersonalizationConfig.shellBlurXray
        onToggled: PersonalizationConfig.setShellBlurXray(checked)
    }

    InlineStatusBanner {
        Layout.fillWidth: true
        visible: BlurService.lastError !== ""
        tone: "error"
        message: BlurService.lastError
    }
}
