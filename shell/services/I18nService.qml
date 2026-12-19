pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons.i18n
import "../commons/Toml.js" as Toml

Singleton {
    id: root

    readonly property var supportedLanguages: [
        {
            code: "en_US",
            label: "English"
        },
        {
            code: "zh_CN",
            label: "简体中文"
        }
    ]
    readonly property string language: UiPreferences.language || "en_US"
    property bool ready: true
    property string lastError: ""
    property var _baseDict: null
    property string _baseLang: ""

    readonly property string systemLanguage: {
        const l = (Quickshell.env("LANG") || Quickshell.env("LC_ALL") || "").toLowerCase();
        return l.startsWith("zh") ? "zh_CN" : "en_US";
    }

    function _applyBaseAndPlugins(lang, parsed) {
        root._baseLang = lang;
        root._baseDict = parsed || {};
        I18n.loadTranslations(lang, root._baseDict);
        root._mergePluginTranslations(lang);
    }

    function _mergePluginTranslations(lang) {
        if (!lang || lang === "en_US")
            return;
        const rawList = (PluginRegistry.pluginI18n || {})[lang];
        if (!Array.isArray(rawList) || rawList.length === 0)
            return;
        for (let i = 0; i < rawList.length; i++) {
            try {
                const parsed = Toml.parse(rawList[i]);
                I18n.mergeTranslations(lang, parsed);
            } catch (e) {
                console.warn("[I18nService] Failed to parse plugin TOML translations for", lang, e);
            }
        }
    }

    function _replayTranslations(lang) {
        if (!lang || lang === "en_US")
            return;
        if (root._baseLang === lang && root._baseDict !== null)
            I18n.loadTranslations(lang, root._baseDict);
        root._mergePluginTranslations(lang);
    }

    FileView {
        id: tomlFileView
        path: root.language === "en_US" ? "" : (Paths.i18nDir + "/" + root.language + ".toml")

        onLoaded: {
            if (root.language === "en_US")
                return;
            try {
                const text = tomlFileView.text();
                if (text && text.length > 0) {
                    const parsed = Toml.parse(text);
                    root._applyBaseAndPlugins(root.language, parsed);
                }
            } catch (e) {
                root.lastError = String(e);
                console.warn("[I18nService] Failed to parse TOML translations for", root.language, e);
            }
        }
        onLoadFailed: error => {
            root.lastError = "cannot read " + tomlFileView.path + ": " + error;
            console.warn("[I18nService] " + root.lastError);
        }
    }

    function normalizeLanguage(lang) {
        return I18n.normalizeLanguage(lang);
    }

    function preferredLanguage(languages) {
        return I18n.preferredLanguage(languages);
    }

    function setLanguage(lang) {
        const normalized = root.normalizeLanguage(lang);
        if (typeof UiPreferences.setLanguage === "function")
            UiPreferences.setLanguage(normalized);
        else
            UiPreferences.language = normalized;
        I18n.setLanguage(normalized);
        return root.initialize();
    }

    function initialize() {
        const lang = root.language || "en_US";
        // Keep locale initialization visible in startup logs so unexpected
        // re-entry is diagnosable without adding a test-only control surface.
        console.log("[I18nService] initialize language=" + lang);
        root.ready = true;
        root.lastError = "";
        I18n.setLanguage(lang);
        if (lang !== "en_US") {
            const targetPath = Paths.i18nDir + "/" + lang + ".toml";
            if (tomlFileView.path !== targetPath) {
                tomlFileView.path = targetPath;
            } else if (tomlFileView.text().length > 0) {
                try {
                    const parsed = Toml.parse(tomlFileView.text());
                    root._applyBaseAndPlugins(lang, parsed);
                } catch (e) {
                    root.lastError = String(e);
                }
            }
        }
        if (Qt.uiLanguage === lang)
            Qt.uiLanguage = lang + "_refresh";
        Qt.uiLanguage = lang;
        return true;
    }

    function tr(text, ctx, count) {
        return I18n.tr(text, ctx, count);
    }

    function t(text, ctx, count) {
        return I18n.t(text, ctx, count);
    }

    Component.onCompleted: initialize()

    Connections {
        target: UiPreferences

        function onLanguageChanged() {
            root.initialize();
        }
    }

    Connections {
        target: PluginRegistry

        function onPluginsChanged() {
            if (root.language !== "en_US")
                root._replayTranslations(root.language);
        }
    }
}
