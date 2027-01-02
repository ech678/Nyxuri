pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property bool compositorAvailable: CompositorDriver.available
    readonly property bool supportsRegions: CompositorDriver.supportsBlurRegions
    property bool compositorSupported: false
    readonly property bool available: root.compositorAvailable && (!root.supportsRegions || root.compositorSupported)
    readonly property bool enabled: root.available && root.supportsRegions && PersonalizationConfig.shellBlurEnabled
    readonly property bool xray: PersonalizationConfig.shellBlurXray
    readonly property bool integrationBusy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "effects"

    readonly property bool effectsIntegrationReady: CompositorDriver.effectsIntegrationReady
    property string versionErrorText: ""
    readonly property string lastError: versionErrorText || CompositorDriver.configFeatureError
    readonly property string compositorVersion: CompositorDriver.compositorVersion

    signal integrationConfigured
    signal integrationFailed(string message)

    // Publish region-blur capability into the shared layer, which cannot read
    // config or probe the compositor itself.
    Binding {
        target: Appearance
        property: "compositorBlurEnabled"
        value: root.enabled
    }

    function resolvedOpacity(opacityOverride) {
        const num = (opacityOverride === undefined || opacityOverride === null) ? -1 : Number(opacityOverride);
        if (isFinite(num) && num >= 0)
            return Appearance.clamp01(num);
        return Appearance.clamp01(PersonalizationConfig.shellBackgroundOpacity);
    }

    function backgroundColor(baseColor) {
        return Appearance.applyAlpha(baseColor, PersonalizationConfig.shellBackgroundOpacity);
    }

    function surfaceColor(baseColor, opacityOverride) {
        return Appearance.applyAlpha(baseColor, root.resolvedOpacity(opacityOverride));
    }

    function opaqueBackgroundColor(baseColor) {
        return backgroundColor(Appearance.applyAlpha(baseColor, 1));
    }

    function solidBackgroundColor(baseColor) {
        return Appearance.applyAlpha(baseColor, 1);
    }

    function supportsVersion(versionText) {
        const match = String(versionText || "").match(/(?:^|\s)(\d+)\.(\d+)(?:\D|$)/);
        if (!match)
            return false;
        const major = Number(match[1]);
        const minor = Number(match[2]);
        return major > 26 || (major === 26 && minor >= 4);
    }

    function refreshIntegrationState() {
        CompositorDriver.refreshConfig();
    }

    function writeEffectsConfig() {
        if (root.available && CompositorDriver.supportsEffectsConfig)
            CompositorDriver.updateConfig("effects");
    }

    function configureIntegration() {
        if (CompositorDriver.supportsEffectsConfig)
            CompositorDriver.setupConfig("effects");
    }

    function _evaluateCompositorVersion() {
        if (!root.supportsRegions) {
            root.compositorSupported = true;
            root.versionErrorText = "";
            return;
        }
        if (!CompositorDriver.compositorVersionReady)
            return;
        const version = CompositorDriver.compositorVersion;
        // Drivers that support ext-background-effect-v1 unconditionally across all
        // releases leave compositorVersion empty with compositorVersionReady = true.
        if (version.length === 0 && CompositorDriver.compositorVersionError === "") {
            root.compositorSupported = true;
            root.versionErrorText = "";
            return;
        }
        root.compositorSupported = version.length > 0 && root.supportsVersion(version);
        if (!root.compositorSupported) {
            root.versionErrorText = version.length > 0
                ? I18n.tr("The current %1 version does not support background blur").arg(CompositorDriver.compositorLabel)
                : (CompositorDriver.compositorVersionError || I18n.tr("Unable to detect the %1 version").arg(CompositorDriver.compositorLabel));
            return;
        }

        root.versionErrorText = "";
        root.refreshIntegrationState();
    }

    Component.onCompleted: root._evaluateCompositorVersion()

    Connections {
        target: CompositorDriver

        function onDriverChanged() {
            root._evaluateCompositorVersion();
        }

        function onCompositorVersionReadyChanged() {
            root._evaluateCompositorVersion();
        }

        function onSupportsBlurRegionsChanged() {
            root._evaluateCompositorVersion();
        }
    }

    Connections {
        target: PersonalizationConfig

        function onShellBlurXrayChanged() {
            root.writeEffectsConfig();
        }

        function onShellBlurEnabledChanged() {
            root.writeEffectsConfig();
        }
    }
}
