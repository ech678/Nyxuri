import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "./UmbrielConfigModel.js" as ConfigModel
import "./UmbrielToml.js" as UmbrielToml

Scope {
    id: root

    property bool supported: false
    property var effectiveConfig: ({})
    property bool effectiveReady: false
    property var runtimeOutputs: []
    property var displays: []
    property var overview: ConfigModel.overviewSettings({})
    property var integration: ({})
    property bool integrationLoaded: false
    property string error: ""
    property string readError: ""
    property string activeFeature: ""
    property string errorFeature: ""
    readonly property bool busy: false
    readonly property string integrationPath: Paths.xdgConfigHome + "/umbriel/nyxuri-integration.toml"

    signal refreshRequested

    function state(feature) {
        if (!root.supported)
            return "unsupported";
        if (["hot-corners", "overview", "cursor"].indexOf(feature) < 0)
            return "unsupported";
        if (!root.effectiveReady)
            return "loading";
        return ConfigModel.state(root.effectiveConfig, feature);
    }

    function ready(feature) {
        return root.state(feature) === "ready";
    }

    function options(feature) {
        if (feature === "cursor")
            return {
                theme: IconThemeService.effectiveCursorTheme(),
                size: PersonalizationConfig.cursorSize,
                hideTyping: PersonalizationConfig.cursorHideWhenTyping,
                hideAfter: PersonalizationConfig.cursorHideAfterInactiveMs
            };
        return {};
    }

    function setConfigTexts(mainText, includePaths, includeTexts) {
        if (!root.supported)
            return;
        try {
            let merged = UmbrielToml.parse(mainText || "");
            const paths = Array.isArray(includePaths) ? includePaths : [];
            for (let i = 0; i < paths.length; i++) {
                const text = includeTexts ? includeTexts[paths[i]] : "";
                if (typeof text !== "string" || text.length === 0)
                    continue;
                merged = UmbrielToml.merge(merged, UmbrielToml.parse(text));
            }
            root.effectiveConfig = merged;
            root.effectiveReady = true;
            root.readError = "";
            root._syncDisplay();
            root._syncOverview();
        } catch (e) {
            root.readError = String(e);
            root.effectiveReady = false;
        }
    }

    function refresh() {
        if (root.supported)
            root.refreshRequested();
    }

    function setup(feature) {
        root._writeIntegration(feature);
    }

    function update(feature) {
        if (!root.ready(feature))
            return;
        root._writeIntegration(feature);
    }

    function _syncDisplay() {
        root.displays = ConfigModel.outputSettings(root.effectiveConfig || ({}), root.runtimeOutputs);
    }

    function setOutputs(outputs) {
        root.runtimeOutputs = outputs || [];
        root._syncDisplay();
    }

    function _syncOverview() {
        root.overview = ConfigModel.overviewSettings(root.effectiveConfig || ({}));
    }

    function setDisplay(outputKey, key, value) {
        if (!root.supported)
            return;
        root.error = "";
        root.errorFeature = "";
        root.activeFeature = "display";
        try {
            const next = ConfigModel.setOutputOption(root.integration || ({}), outputKey, key, value);
            root.integration = next;
            root.integrationLoaded = true;
            integrationFile.setText(UmbrielToml.stringify(next));
            root.effectiveConfig = UmbrielToml.merge(root.effectiveConfig || ({}), next);
            root.effectiveReady = true;
            root._syncDisplay();
            root.refresh();
        } catch (e) {
            root.error = String(e);
            root.errorFeature = "display";
        }
        root.activeFeature = "";
    }

    function setOverview(path, value) {
        if (!root.supported)
            return;
        root.error = "";
        root.errorFeature = "";
        root.activeFeature = "overview";
        try {
            const next = ConfigModel.setOverviewOption(root.integration || ({}), path, value);
            root.integration = next;
            root.integrationLoaded = true;
            integrationFile.setText(UmbrielToml.stringify(next));
            root.effectiveConfig = UmbrielToml.merge(root.effectiveConfig || ({}), next);
            root.effectiveReady = true;
            root._syncOverview();
            root.refresh();
        } catch (e) {
            root.error = String(e);
            root.errorFeature = "overview";
        }
        root.activeFeature = "";
    }

    function _writeIntegration(feature) {
        if (!root.supported || ["hot-corners", "overview", "cursor"].indexOf(feature) < 0)
            return;
        root.error = "";
        root.errorFeature = "";
        root.activeFeature = feature;
        try {
            const next = ConfigModel.integrationSetup(root.integration || ({}), feature, root.options(feature));
            root.integration = next;
            root.integrationLoaded = true;
            integrationFile.setText(UmbrielToml.stringify(next));
            root.effectiveConfig = UmbrielToml.merge(root.effectiveConfig || ({}), next);
            root.effectiveReady = true;
            root._syncDisplay();
            root._syncOverview();
            root.refresh();
        } catch (e) {
            root.error = String(e);
            root.errorFeature = feature;
        }
        root.activeFeature = "";
    }

    FileView {
        id: integrationFile

        path: root.supported ? root.integrationPath : ""
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                root.integration = UmbrielToml.parse(text() || "");
                root.integrationLoaded = true;
                if (root.effectiveReady) {
                    root.effectiveConfig = UmbrielToml.merge(root.effectiveConfig, root.integration);
                    root._syncDisplay();
                    root._syncOverview();
                }
            } catch (e) {
                root.readError = String(e);
            }
        }
        onLoadFailed: {
            if (integrationFile.path.length > 0) {
                root.integration = ({});
                root.integrationLoaded = true;
            }
        }
    }
}
